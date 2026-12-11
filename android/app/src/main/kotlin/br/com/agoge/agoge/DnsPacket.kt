package br.com.agoge.agoge

/**
 * Utilidades puras (sem Android) para o filtro DNS da VPN local: lê consultas
 * UDP/53 vindas do TUN, extrai o nome consultado e monta respostas IPv4/UDP.
 */
object DnsPacket {

    class Query(
        val srcIp: ByteArray,
        val dstIp: ByteArray,
        val srcPort: Int,
        val dstPort: Int,
        val payload: ByteArray,
    )

    /** Retorna a consulta se [buf] for um datagrama IPv4/UDP destinado à porta 53; senão null. */
    fun parseUdpQuery(buf: ByteArray, len: Int): Query? {
        if (len < 28) return null
        val version = (buf[0].toInt() ushr 4) and 0xF
        if (version != 4) return null
        val ihl = (buf[0].toInt() and 0xF) * 4
        if (ihl < 20 || len < ihl + 8) return null
        if ((buf[9].toInt() and 0xFF) != 17) return null // só UDP
        val dstPort = u16(buf, ihl + 2)
        if (dstPort != 53) return null
        val udpLen = u16(buf, ihl + 4)
        val payloadLen = minOf(udpLen - 8, len - ihl - 8)
        if (payloadLen <= 0) return null
        return Query(
            srcIp = buf.copyOfRange(12, 16),
            dstIp = buf.copyOfRange(16, 20),
            srcPort = u16(buf, ihl),
            dstPort = dstPort,
            payload = buf.copyOfRange(ihl + 8, ihl + 8 + payloadLen),
        )
    }

    /** Monta o pacote IPv4/UDP de resposta (origem e destino trocados). */
    fun buildUdpResponse(q: Query, dnsPayload: ByteArray): ByteArray {
        val total = 20 + 8 + dnsPayload.size
        val out = ByteArray(total)
        out[0] = 0x45
        put16(out, 2, total)
        out[6] = 0x40 // DF
        out[8] = 64 // TTL
        out[9] = 17 // UDP
        System.arraycopy(q.dstIp, 0, out, 12, 4) // origem = antigo destino
        System.arraycopy(q.srcIp, 0, out, 16, 4) // destino = antigo origem
        put16(out, 10, ipChecksum(out, 20))
        put16(out, 20, q.dstPort)
        put16(out, 22, q.srcPort)
        put16(out, 24, 8 + dnsPayload.size)
        // checksum UDP 0 = "não calculado", válido em IPv4.
        System.arraycopy(dnsPayload, 0, out, 28, dnsPayload.size)
        return out
    }

    /** Nome consultado (minúsculo, sem ponto final) ou null se a mensagem for malformada. */
    fun qname(dns: ByteArray): String? {
        if (dns.size < 13) return null
        val sb = StringBuilder()
        var i = 12
        while (i < dns.size) {
            val l = dns[i].toInt() and 0xFF
            if (l == 0) return sb.toString().lowercase()
            if (l >= 0xC0 || i + 1 + l > dns.size) return null
            if (sb.isNotEmpty()) sb.append('.')
            for (j in 1..l) sb.append((dns[i + j].toInt() and 0xFF).toChar())
            i += l + 1
        }
        return null
    }

    /** Resposta NXDOMAIN para a consulta [dns] (preserva ID e a seção de pergunta). */
    fun nxdomain(dns: ByteArray): ByteArray? = errorReply(dns, 3)

    /**
     * Resposta SERVFAIL: usada quando nenhum resolvedor respondeu, para o app
     * desistir na hora em vez de esperar o próprio timeout.
     */
    fun servfail(dns: ByteArray): ByteArray? = errorReply(dns, 2)

    private fun errorReply(dns: ByteArray, rcode: Int): ByteArray? {
        val qEnd = questionEnd(dns) ?: return null
        val out = dns.copyOfRange(0, qEnd)
        out[2] = (0x80 or (dns[2].toInt() and 0x01)).toByte() // QR=1, preserva RD
        out[3] = (0x80 or rcode).toByte() // RA=1 + RCODE
        put16(out, 6, 0) // ANCOUNT
        put16(out, 8, 0) // NSCOUNT
        put16(out, 10, 0) // ARCOUNT
        return out
    }

    /** Fim da (única) pergunta: zero final + QTYPE + QCLASS; null se malformada. */
    private fun questionEnd(dns: ByteArray): Int? {
        if (dns.size < 13) return null
        var i = 12
        while (i < dns.size && dns[i].toInt() != 0) {
            val l = dns[i].toInt() and 0xFF
            if (l >= 0xC0) return null
            i += l + 1
        }
        val qEnd = i + 1 + 4
        return if (qEnd > dns.size) null else qEnd
    }

    /** Chave de cache: a pergunta (nome em minúsculas + tipo + classe), sem o ID. */
    fun cacheKey(dns: ByteArray): String? {
        val qEnd = questionEnd(dns) ?: return null
        val q = dns.copyOfRange(12, qEnd)
        for (k in q.indices) if (q[k] in 'A'.code.toByte()..'Z'.code.toByte()) q[k] = (q[k] + 32).toByte()
        return String(q, Charsets.ISO_8859_1)
    }

    /** ID da mensagem DNS. */
    fun id(dns: ByteArray): Int = if (dns.size < 2) -1 else u16(dns, 0)

    /** Cópia de [reply] com o ID trocado por [id] (resposta do cache para outra consulta). */
    fun withId(reply: ByteArray, id: Int): ByteArray = reply.copyOf().also { put16(it, 0, id) }

    /** true se [name] é igual a um domínio da lista ou subdomínio dele. */
    fun matches(name: String, blocked: Set<String>): Boolean {
        var n = name
        while (true) {
            if (n in blocked) return true
            val dot = n.indexOf('.')
            if (dot < 0) return false
            n = n.substring(dot + 1)
        }
    }

    fun ipChecksum(b: ByteArray, len: Int): Int {
        var sum = 0
        var i = 0
        while (i < len) {
            if (i != 10) sum += u16(b, i) // ignora o campo de checksum
            i += 2
        }
        while (sum ushr 16 != 0) sum = (sum and 0xFFFF) + (sum ushr 16)
        return sum.inv() and 0xFFFF
    }

    private fun u16(b: ByteArray, o: Int) = ((b[o].toInt() and 0xFF) shl 8) or (b[o + 1].toInt() and 0xFF)

    private fun put16(b: ByteArray, o: Int, v: Int) {
        b[o] = (v ushr 8).toByte()
        b[o + 1] = v.toByte()
    }
}
