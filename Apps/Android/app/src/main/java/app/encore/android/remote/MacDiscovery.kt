package app.encore.android.remote

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.util.concurrent.Executors

/** A Mac running Encore, found with Bonjour (`_encore._tcp`) or typed in by address. */
data class DiscoveredMac(val id: String, val name: String, val host: String, val port: Int)

/** Browses `_encore._tcp` like the iPhone's NWBrowser. */
class MacDiscovery(context: Context) {
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as NsdManager
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private var lock: WifiManager.MulticastLock? = null
    private var listener: NsdManager.DiscoveryListener? = null
    private val resolving = Executors.newSingleThreadExecutor()
    private val found = mutableMapOf<String, DiscoveredMac>()
    private val _macs = MutableStateFlow<List<DiscoveredMac>>(emptyList())
    val macs: StateFlow<List<DiscoveredMac>> = _macs

    fun start() {
        if (listener != null) return
        lock = wifi.createMulticastLock("encore-bonjour").apply { setReferenceCounted(false); acquire() }
        val l = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) {}
            override fun onDiscoveryStopped(serviceType: String) {}
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) { listener = null }
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
            override fun onServiceFound(info: NsdServiceInfo) { resolve(info) }
            override fun onServiceLost(info: NsdServiceInfo) {
                synchronized(found) { found.remove(info.serviceName); publish() }
            }
        }
        listener = l
        nsd.discoverServices(RemoteProtocolConstants.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, l)
    }

    fun stop() {
        listener?.let { runCatching { nsd.stopServiceDiscovery(it) } }
        listener = null
        lock?.let { runCatching { it.release() } }
        lock = null
    }

    @Suppress("DEPRECATION") // resolveService: the replacement needs API 34; one at a time is enough here.
    private fun resolve(info: NsdServiceInfo) {
        resolving.execute {
            val done = java.util.concurrent.CountDownLatch(1)
            nsd.resolveService(info, object : NsdManager.ResolveListener {
                override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) { done.countDown() }
                override fun onServiceResolved(resolved: NsdServiceInfo) {
                    val host = resolved.host?.hostAddress
                    if (host != null) {
                        val name = resolved.attributes["name"]?.toString(Charsets.UTF_8) ?: resolved.serviceName
                        synchronized(found) {
                            found[resolved.serviceName] = DiscoveredMac(resolved.serviceName, name, host, resolved.port)
                            publish()
                        }
                    }
                    done.countDown()
                }
            })
            done.await(5, java.util.concurrent.TimeUnit.SECONDS)
        }
    }

    private fun publish() { _macs.value = found.values.sortedBy { it.name.lowercase() } }
}
