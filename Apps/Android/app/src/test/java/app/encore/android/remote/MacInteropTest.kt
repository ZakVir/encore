package app.encore.android.remote

import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Talks to a real EncoreKit RemoteServer (started by the Swift test `ZZAndroidInterop` on port 52199 with code
 * "424242"). Skipped unless ENCORE_INTEROP=1.
 */
class MacInteropTest {
    @Test fun handshakeHelloAndAnswer() {
        assumeTrue(System.getenv("ENCORE_INTEROP") == "1")
        val ch = PskTls.connect("127.0.0.1", 52199, "424242", timeoutMs = 8000)
        val hello = FrameDecoder.frame(RemoteCodec.encode(ClientCommand.Hello("Pixel test", "424242")))
        ch.output.write(hello); ch.output.flush()
        val ping = FrameDecoder.frame(RemoteCodec.encode(ClientCommand.Ping(1.0)))
        ch.output.write(ping); ch.output.flush()
        val decoder = FrameDecoder()
        val buf = ByteArray(65536)
        val got = mutableListOf<ServerMessage>()
        val deadline = System.currentTimeMillis() + 8000
        while (System.currentTimeMillis() < deadline && got.none { it is ServerMessage.Pong }) {
            val n = ch.input.read(buf)
            if (n < 0) break
            decoder.append(buf, n).forEach { got += RemoteCodec.decode(it) }
        }
        println("INTEROP got: " + got.map { it::class.simpleName })
        ch.close()
        assertTrue("pairing accepted", got.any { it is ServerMessage.PairingResult && it.accepted })
        assertTrue("pong", got.any { it is ServerMessage.Pong })
    }

    @Test fun wrongCodeIsRefused() {
        assumeTrue(System.getenv("ENCORE_INTEROP") == "1")
        val refused = runCatching { PskTls.connect("127.0.0.1", 52199, "000000", timeoutMs = 8000) }
            .fold({ ch ->
                // Some stacks finish the handshake lazily: the first read then fails.
                runCatching { ch.output.write(FrameDecoder.frame(RemoteCodec.encode(ClientCommand.Ping(1.0)))); ch.output.flush(); ch.input.read() }
                    .fold({ it < 0 }, { true })
            }, { true })
        assertTrue(refused)
    }
}
