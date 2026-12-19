package app.encore.android.remote

import org.junit.Assume.assumeTrue
import org.junit.Test

/** Lists what the running Mac sends after hello (ENCORE_PROBE_CODE set). Never prints the code. */
class LiveMacProbe {
    @Test fun probe() {
        val code = System.getenv("ENCORE_PROBE_CODE"); assumeTrue(!code.isNullOrEmpty())
        val ch = PskTls.connect("127.0.0.1", 52100, code, timeoutMs = 8000)
        ch.output.write(FrameDecoder.frame(RemoteCodec.encode(ClientCommand.Hello("Probe", code)))); ch.output.flush()
        val dec = FrameDecoder(); val buf = ByteArray(65536); val end = System.currentTimeMillis() + 6000
        ch.socket.soTimeout = 1000
        while (System.currentTimeMillis() < end) {
            val n = try { ch.input.read(buf) } catch (e: java.net.SocketTimeoutException) { continue }
            if (n < 0) break
            for (f in dec.append(buf, n)) {
                val name = String(f, 0, minOf(60, f.size)).substringAfter("{\"payload\":{\"").substringBefore("\"")
                if (name != "state") println("PROBE ${f.size} bytes: $name " + runCatching { RemoteCodec.decode(f)::class.simpleName }.getOrElse { "DECODE FAIL $it" })
            }
        }
        ch.close()
    }
}
