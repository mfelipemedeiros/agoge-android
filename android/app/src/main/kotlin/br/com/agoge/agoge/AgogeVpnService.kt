package br.com.agoge.agoge

import android.content.Intent
import android.net.VpnService
import android.os.ParcelFileDescriptor
import android.os.SystemClock
import android.util.Log
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.SocketTimeoutException
import java.util.Calendar
import java.util.concurrent.Executors

/**
 * VPN local usada só como filtro DNS (ADR-017). Apenas o tráfego para o DNS
 * virtual entra no túnel; o restante segue direto. As consultas são encaminhadas
 * ao AdGuard DNS Family (reserva: Cloudflare Family) ou respondidas com NXDOMAIN
 * quando o domínio está na lista local.
 *
 * Desempenho (ADR-023): os dois servidores do AdGuard são consultados ao mesmo
 * tempo e vale a primeira resposta; se nenhum responder em [FALLBACK_MS], entra
 * o Cloudflare Family. Respostas ficam em cache por [CACHE_MS]. Sem resposta em
 * [GIVE_UP_MS], devolve SERVFAIL para o app não ficar esperando.
 */
class AgogeVpnService : VpnService() {

    private var tun: ParcelFileDescriptor? = null
    private var reader: Thread? = null
    private val pool = Executors.newFixedThreadPool(32)
    private val primary by lazy { UPSTREAMS.take(2).map(InetAddress::getByName) }
    private val fallback by lazy { UPSTREAMS.drop(2).map(InetAddress::getByName) }

    private class Cached(val reply: ByteArray, val expiresAt: Long)
    private val cache = object : LinkedHashMap<String, Cached>(256, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Cached>?) = size > 1024
    }

    @Volatile private var active = false

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopFilter()
            stopSelf()
            return START_NOT_STICKY
        }
        startFilter()
        return START_STICKY
    }

    private fun startFilter() {
        if (active) return
        val fd = establishTun()
        if (fd == null) {
            Log.w(TAG, "VPN sem permissao (prepare() pendente)")
            stopSelf()
            return
        }
        tun = fd
        active = true
        running = true
        ProtectionStore.clearVpnLost(this)
        reader = Thread({ loop(fd) }, "agoge-dns-reader").also { it.start() }
        Log.i(TAG, "filtro DNS ativo")
    }

    /** VPN desligada porque um banco está na tela (ADR-033). */
    @Volatile var pausedForBank = false
        private set

    /** Até quando a tela do próprio Agoge não religa a VPN (banco abrindo). */
    @Volatile private var launchGraceUntil = 0L

    /** Banco aberto pela gaveta do Agoge: pausa já. true = pausou agora. */
    fun pauseBeforeLaunch(pkg: String): Boolean {
        val bypass = ProtectionStore.snapshot(this)?.vpnBypassApps.orEmpty()
        if (pkg !in bypass || !active) return false
        launchGraceUntil = android.os.SystemClock.uptimeMillis() + 4_000
        onForeground(pkg, true)
        return true
    }

    /** App em primeiro plano mudou: pausa a VPN num banco e retoma ao sair. */
    fun onForeground(pkg: String, launchable: Boolean) {
        // Eventos atrasados da gaveta, enquanto o banco abre, não religam a VPN.
        if (pkg == packageName && android.os.SystemClock.uptimeMillis() < launchGraceUntil) return
        val bypass = ProtectionStore.snapshot(this)?.vpnBypassApps.orEmpty()
        when (BankPause.next(pkg, bypass, launchable, pausedForBank)) {
            true -> if (active) {
                stopFilter()
                pausedForBank = true
                Log.i(TAG, "filtro DNS em pausa: banco na tela")
            }
            false -> {
                pausedForBank = false
                startFilter()
            }
            null -> {}
        }
    }

    /** Apps fora da VPN no túnel atual (ADR-033). */
    @Volatile private var appliedBypass: Set<String> = emptySet()

    private fun establishTun(): ParcelFileDescriptor? {
        val bypass = ProtectionStore.snapshot(this)?.vpnBypassApps.orEmpty()
        val builder = Builder()
            .setSession("Agoge")
            .addAddress(TUN_ADDRESS, 32)
            .addDnsServer(VIRTUAL_DNS)
            .addRoute(VIRTUAL_DNS, 32)
            .setMtu(1500)
            .setBlocking(true)
        // Bancos fora da VPN (ADR-033): para eles a VPN nem existe.
        for (pkg in bypass) {
            if (pkg == packageName) continue
            try {
                builder.addDisallowedApplication(pkg)
            } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
                // não instalado
            }
        }
        return builder.establish()?.also { appliedBypass = bypass }
    }

    /**
     * Snapshot novo mudou a lista de apps fora da VPN: refaz o túnel. O novo
     * substitui o antigo; o leitor antigo termina quando o descritor fecha.
     */
    fun refreshBypass() {
        if (!active) return
        if (ProtectionStore.snapshot(this)?.vpnBypassApps.orEmpty() == appliedBypass) return
        val fd = establishTun() ?: return
        val old = tun
        tun = fd
        reader = Thread({ loop(fd) }, "agoge-dns-reader").also { it.start() }
        try { old?.close() } catch (_: Exception) {}
        Log.i(TAG, "filtro DNS refeito: ${appliedBypass.size} apps fora da VPN")
    }

    private fun loop(fd: ParcelFileDescriptor) {
        val input = FileInputStream(fd.fileDescriptor)
        val output = FileOutputStream(fd.fileDescriptor)
        val buf = ByteArray(32767)
        while (active) {
            val n = try {
                input.read(buf)
            } catch (e: Exception) {
                if (active) Log.w(TAG, "leitura do tunel encerrada: ${e.message}")
                return
            }
            if (n <= 0) continue
            // Um pacote estranho não pode derrubar o leitor (o túnel ficaria mudo).
            val q = try { DnsPacket.parseUdpQuery(buf, n) } catch (_: Exception) { null } ?: continue
            try {
                pool.execute {
                    // Uma resposta pode chegar depois de o túnel fechar (VPN parada ou
                    // revogada): a escrita falha com EBADF e, sem o catch, derrubaria o
                    // processo inteiro (launcher e acessibilidade juntos).
                    try {
                        val answer = answer(q.payload) ?: return@execute
                        if (!active) return@execute
                        val packet = DnsPacket.buildUdpResponse(q, answer)
                        synchronized(output) { output.write(packet) }
                    } catch (e: Exception) {
                        if (active) Log.w(TAG, "falha ao responder consulta: ${e.message}")
                    }
                }
            } catch (_: Exception) {
                // pool encerrado (serviço saindo)
            }
        }
    }

    private fun answer(query: ByteArray): ByteArray? {
        val name = DnsPacket.qname(query)
        if (name != null && DnsPacket.matches(name, ProtectionStore.snapshot(this)?.domains ?: emptySet())) {
            Log.i(TAG, "dns bloqueado (lista local): $name")
            return DnsPacket.nxdomain(query)
        }
        if (name != null && distractionBlocked(name)) {
            Log.i(TAG, "dns bloqueado (distração bloqueada agora): $name")
            return DnsPacket.nxdomain(query)
        }
        val key = DnsPacket.cacheKey(query)
        val now = SystemClock.elapsedRealtime()
        if (key != null) {
            val hit = synchronized(cache) { cache[key] }
            if (hit != null && hit.expiresAt > now) return DnsPacket.withId(hit.reply, DnsPacket.id(query))
        }
        val reply = resolve(query)
        if (reply == null) {
            Log.w(TAG, "sem resposta dos resolvedores para ${name ?: "?"}")
            return DnsPacket.servfail(query)
        }
        // Só guarda respostas sem erro (RCODE 0 = ok, 3 = NXDOMAIN).
        val rcode = reply[3].toInt() and 0x0F
        if (key != null && (rcode == 0 || rcode == 3)) {
            synchronized(cache) { cache[key] = Cached(reply, now + CACHE_MS) }
        }
        return reply
    }

    /** Corrida entre resolvedores: primeira resposta válida vence. */
    @Volatile private var distractionFlagAt = 0L
    @Volatile private var distractionFlag = false

    /** Sites das distrações quando elas estão bloqueadas (ADR-030); estado em cache por 10 s. */
    private fun distractionBlocked(name: String): Boolean {
        val snap = ProtectionStore.snapshot(this) ?: return false
        if (snap.distractionDomains.isEmpty() || !DnsPacket.matches(name, snap.distractionDomains)) return false
        val now = SystemClock.elapsedRealtime()
        if (now - distractionFlagAt > 10_000) {
            val cal = Calendar.getInstance()
            val ctx = PolicyContext(
                weekday = (cal.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1,
                minuteOfDay = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE),
                vpnActive = true,
                usedMinutesToday = ProtectionStore.usageMinutes(this),
                grantedPackages = ProtectionStore.grantedPackages(this, snap.rules.map { it.pkg }),
            )
            distractionFlag = PolicyEvaluator.distractionsBlockedNow(snap, ctx)
            distractionFlagAt = now
        }
        return distractionFlag
    }

    private fun resolve(query: ByteArray): ByteArray? = try {
        DatagramSocket().use { s ->
            protect(s) // fora do túnel, para não entrar em loop
            val id = DnsPacket.id(query)
            fun send(to: InetAddress) = try {
                s.send(DatagramPacket(query, query.size, to, 53))
            } catch (e: Exception) {
                Log.w(TAG, "falha ao enviar para ${to.hostAddress}: ${e.message}")
            }
            primary.forEach(::send)
            val start = SystemClock.elapsedRealtime()
            var fallbackSent = false
            val rb = ByteArray(4096)
            while (true) {
                val elapsed = SystemClock.elapsedRealtime() - start
                if (elapsed >= GIVE_UP_MS) return@use null
                if (!fallbackSent && elapsed >= FALLBACK_MS) {
                    fallback.forEach(::send)
                    fallbackSent = true
                }
                val wait = if (fallbackSent) GIVE_UP_MS - elapsed else FALLBACK_MS - elapsed
                s.soTimeout = wait.coerceAtLeast(1).toInt()
                try {
                    val rp = DatagramPacket(rb, rb.size)
                    s.receive(rp)
                    val from = rp.address
                    if (rp.length >= 12 && DnsPacket.id(rb) == id &&
                        (from in primary || from in fallback)
                    ) return@use rb.copyOf(rp.length)
                } catch (_: SocketTimeoutException) {
                    // segue o laço: entra a reserva ou desiste
                }
            }
            @Suppress("UNREACHABLE_CODE") null
        }
    } catch (e: Exception) {
        Log.w(TAG, "falha no resolvedor: ${e.message}")
        null
    }

    private fun stopFilter() {
        active = false
        running = false
        try { tun?.close() } catch (_: Exception) {}
        tun = null
        reader?.interrupt()
        reader = null
        Log.i(TAG, "filtro DNS parado")
    }

    override fun onRevoke() {
        // O usuário desligou a VPN nos Ajustes; a Fase 3 transforma isto em aviso persistente.
        Log.w(TAG, "VPN revogada pelo sistema/usuario")
        if (ProtectionStore.enabled(this)) {
            ProtectionStore.markVpnLost(this)
            ProtectionAlerts.lost(this, "O filtro de sites")
        }
        stopFilter()
        super.onRevoke()
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        stopFilter()
        pool.shutdownNow()
        super.onDestroy()
    }

    companion object {
        const val TAG = "AgogeProtecao"
        const val ACTION_STOP = "br.com.agoge.agoge.VPN_STOP"

        /** VPN de filtro ativa neste processo (lida pelo serviço de acessibilidade). */
        @Volatile var running = false
        @Volatile var instance: AgogeVpnService? = null
        private const val TUN_ADDRESS = "10.111.222.1"
        private const val VIRTUAL_DNS = "10.111.222.2"

        /** AdGuard DNS Family (anúncios, rastreadores, adulto); reserva: Cloudflare Family. */
        private val UPSTREAMS = listOf("94.140.14.15", "94.140.15.16", "1.1.1.3", "1.0.0.3")
        private const val FALLBACK_MS = 700L
        private const val GIVE_UP_MS = 2500L
        private const val CACHE_MS = 120_000L
    }
}
