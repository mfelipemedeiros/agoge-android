package br.com.agoge.agoge

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DnsPacketTest {

    /** Consulta DNS A para [name] com ID 0x1234 e RD ligado. */
    private fun dnsQuery(name: String): ByteArray {
        val out = ArrayList<Byte>()
        listOf(0x12, 0x34, 0x01, 0x00, 0, 1, 0, 0, 0, 0, 0, 0).forEach { out.add(it.toByte()) }
        name.split('.').forEach { label ->
            out.add(label.length.toByte())
            label.forEach { out.add(it.code.toByte()) }
        }
        out.add(0)
        listOf(0, 1, 0, 1).forEach { out.add(it.toByte()) } // A / IN
        return out.toByteArray()
    }

    /** Datagrama IPv4/UDP 10.0.0.1:40000 -> 10.0.0.2:53 com checksum IP válido. */
    private fun udpDatagram(payload: ByteArray, dstPort: Int = 53): ByteArray {
        val total = 28 + payload.size
        val b = ByteArray(total)
        b[0] = 0x45
        b[2] = (total ushr 8).toByte(); b[3] = total.toByte()
        b[8] = 64; b[9] = 17
        byteArrayOf(10, 0, 0, 1).copyInto(b, 12)
        byteArrayOf(10, 0, 0, 2).copyInto(b, 16)
        b[20] = (40000 ushr 8).toByte(); b[21] = (40000 and 0xFF).toByte()
        b[22] = (dstPort ushr 8).toByte(); b[23] = dstPort.toByte()
        val ulen = 8 + payload.size
        b[24] = (ulen ushr 8).toByte(); b[25] = ulen.toByte()
        payload.copyInto(b, 28)
        return b
    }

    @Test fun parseExtraiConsultaUdp53() {
        val dns = dnsQuery("example.org")
        val d = udpDatagram(dns)
        val q = DnsPacket.parseUdpQuery(d, d.size)
        assertNotNull(q)
        assertEquals(40000, q!!.srcPort)
        assertEquals(53, q.dstPort)
        assertArrayEquals(dns, q.payload)
        assertArrayEquals(byteArrayOf(10, 0, 0, 1), q.srcIp)
    }

    @Test fun parseIgnoraOutrasPortasEPacotesCurtos() {
        val d = udpDatagram(dnsQuery("a.b"), dstPort = 443)
        assertNull(DnsPacket.parseUdpQuery(d, d.size))
        assertNull(DnsPacket.parseUdpQuery(ByteArray(10), 10))
    }

    @Test fun respostaTemEnderecosTrocadosEChecksumValido() {
        val d = udpDatagram(dnsQuery("example.org"))
        val q = DnsPacket.parseUdpQuery(d, d.size)!!
        val reply = byteArrayOf(1, 2, 3)
        val r = DnsPacket.buildUdpResponse(q, reply)
        assertEquals(28 + 3, r.size)
        assertArrayEquals(byteArrayOf(10, 0, 0, 2), r.copyOfRange(12, 16)) // origem = DNS virtual
        assertArrayEquals(byteArrayOf(10, 0, 0, 1), r.copyOfRange(16, 20))
        // soma com o campo de checksum incluído deve fechar em 0xFFFF
        var sum = 0
        for (i in 0 until 20 step 2) sum += ((r[i].toInt() and 0xFF) shl 8) or (r[i + 1].toInt() and 0xFF)
        while (sum ushr 16 != 0) sum = (sum and 0xFFFF) + (sum ushr 16)
        assertEquals(0xFFFF, sum)
        assertArrayEquals(reply, r.copyOfRange(28, 31))
    }

    @Test fun qnameEmMinusculo() {
        assertEquals("example.org", DnsPacket.qname(dnsQuery("ExAmple.ORG")))
        assertNull(DnsPacket.qname(ByteArray(5)))
    }

    @Test fun nxdomainPreservaIdEPergunta() {
        val q = dnsQuery("bad.example.org")
        val r = DnsPacket.nxdomain(q)!!
        assertEquals(0x12, r[0].toInt()); assertEquals(0x34, r[1].toInt())
        assertEquals(0x81, r[2].toInt() and 0xFF) // QR=1, RD preservado
        assertEquals(0x83, r[3].toInt() and 0xFF) // RA=1, NXDOMAIN
        assertEquals(1, r[5].toInt()) // QDCOUNT
        assertEquals(0, r[7].toInt()) // ANCOUNT
        assertEquals("bad.example.org", DnsPacket.qname(r))
        assertEquals(q.size, r.size)
    }

    @Test fun matchesIncluiSubdominios() {
        val set = setOf("example.org")
        assertTrue(DnsPacket.matches("example.org", set))
        assertTrue(DnsPacket.matches("a.b.example.org", set))
        assertFalse(DnsPacket.matches("notexample.org", set))
        assertFalse(DnsPacket.matches("org", set))
    }

    @Test fun servfailPreservaIdComRcode2() {
        val r = DnsPacket.servfail(dnsQuery("slow.example.org"))!!
        assertEquals(0x1234, DnsPacket.id(r))
        assertEquals(0x82, r[3].toInt() and 0xFF) // RA=1, SERVFAIL
        assertEquals("slow.example.org", DnsPacket.qname(r))
    }

    @Test fun cacheKeyIgnoraIdEMaiusculas() {
        val a = dnsQuery("Example.ORG")
        val b = DnsPacket.withId(dnsQuery("example.org"), 0x9999)
        assertEquals(DnsPacket.cacheKey(a), DnsPacket.cacheKey(b))
        assertFalse(DnsPacket.cacheKey(a) == DnsPacket.cacheKey(dnsQuery("example.com")))
        assertNull(DnsPacket.cacheKey(ByteArray(5)))
    }

    @Test fun withIdTrocaSoOId() {
        val q = dnsQuery("example.org")
        val r = DnsPacket.withId(q, 0xBEEF)
        assertEquals(0xBEEF, DnsPacket.id(r))
        assertArrayEquals(q.copyOfRange(2, q.size), r.copyOfRange(2, r.size))
        assertEquals(0x1234, DnsPacket.id(q)) // original intacto
    }
}
