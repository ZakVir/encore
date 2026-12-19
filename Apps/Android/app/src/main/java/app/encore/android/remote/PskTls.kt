package app.encore.android.remote

import org.bouncycastle.crypto.digests.SHA256Digest
import org.bouncycastle.crypto.generators.HKDFBytesGenerator
import org.bouncycastle.crypto.params.HKDFParameters
import org.bouncycastle.tls.BasicTlsPSKIdentity
import org.bouncycastle.tls.CipherSuite
import org.bouncycastle.tls.PSKTlsClient
import org.bouncycastle.tls.ProtocolVersion
import org.bouncycastle.tls.TlsClientProtocol
import org.bouncycastle.tls.crypto.impl.bc.BcTlsCrypto
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.security.SecureRandom

/**
 * The Mac's channel: TLS 1.2 with a pre-shared key, as RemoteTLS.makeParameters builds it. The key is
 * HKDF-SHA256(code, salt "encore-remote-v1", info "encore-remote", 32 bytes), identity "encore-remote",
 * cipher suite TLS_PSK_WITH_AES_128_GCM_SHA256.
 */
object PskTls {
    private val salt = "encore-remote-v1".toByteArray()
    private val identity = "encore-remote".toByteArray()

    fun key(pairingCode: String): ByteArray {
        val out = ByteArray(32)
        HKDFBytesGenerator(SHA256Digest()).apply {
            init(HKDFParameters(pairingCode.toByteArray(Charsets.UTF_8), salt, identity))
            generateBytes(out, 0, out.size)
        }
        return out
    }

    class Channel(val socket: Socket, val input: InputStream, val output: OutputStream, private val protocol: TlsClientProtocol?) {
        fun close() {
            runCatching { protocol?.close() }
            runCatching { socket.close() }
        }
    }

    /** Opens TCP, then the PSK handshake (blocking). No code: plain TCP, like the Mac without a code. */
    fun connect(host: String, port: Int, pairingCode: String?, timeoutMs: Int = 4000): Channel {
        val socket = Socket()
        socket.tcpNoDelay = true
        socket.connect(InetSocketAddress(host, port), timeoutMs)
        socket.soTimeout = timeoutMs // handshake; cleared after
        if (pairingCode.isNullOrEmpty()) {
            socket.soTimeout = 0
            return Channel(socket, socket.getInputStream(), socket.getOutputStream(), null)
        }
        val crypto = BcTlsCrypto(SecureRandom())
        val client = object : PSKTlsClient(crypto, BasicTlsPSKIdentity(identity, key(pairingCode))) {
            override fun getSupportedCipherSuites(): IntArray = intArrayOf(CipherSuite.TLS_PSK_WITH_AES_128_GCM_SHA256)
            override fun getSupportedVersions(): Array<ProtocolVersion> = ProtocolVersion.TLSv12.only()
        }
        val protocol = TlsClientProtocol(socket.getInputStream(), socket.getOutputStream())
        try {
            protocol.connect(client)
        } catch (e: Exception) {
            runCatching { socket.close() }
            throw TlsRefused(e)
        }
        socket.soTimeout = 0
        return Channel(socket, protocol.inputStream, protocol.outputStream, protocol)
    }

    /** The handshake failed: almost always a wrong pairing code. */
    class TlsRefused(cause: Throwable) : Exception(cause.message, cause)
}
