package org.example.openshepherd

import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

// Use the DNS-SD service advertised by SSH. Selecting a result only fills
// in the form. Authentication and fingerprint checks remain in Dart.
@Suppress("DEPRECATION")
internal class NearbyServers(private val manager: NsdManager) : EventChannel.StreamHandler {
    private val main = Handler(Looper.getMainLooper())
    private var active: Search? = null

    override fun onListen(args: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val search = Search(events)
        active = search
        try {
            manager.discoverServices("_ssh._tcp.", NsdManager.PROTOCOL_DNS_SD, search)
        } catch (_: RuntimeException) {
            search.failed()
        }
    }

    override fun onCancel(args: Any?) {
        val old = active ?: return
        active = null
        runCatching { manager.stopServiceDiscovery(old) }
    }

    private inner class Search(val events: EventChannel.EventSink) : NsdManager.DiscoveryListener {
        private val found = linkedMapOf<String, Fields>()
        private val queue = linkedMapOf<String, NsdServiceInfo>()
        private var resolving: NsdServiceInfo? = null

        private fun handle(block: () -> Unit) {
            main.post { if (active === this) block() }
        }

        fun failed() = handle {
            events.error("unavailable", "Cannot search this network.", null)
            onCancel(null)
        }

        override fun onDiscoveryStarted(type: String) {}
        override fun onDiscoveryStopped(type: String) {}
        override fun onStartDiscoveryFailed(type: String, code: Int) = failed()
        override fun onStopDiscoveryFailed(type: String, code: Int) = failed()

        override fun onServiceFound(info: NsdServiceInfo) = handle {
            if (info.serviceType.trimEnd('.') != "_ssh._tcp") return@handle
            if (queue.size + found.size >= 100) return@handle
            queue[info.serviceName] = info
            resolveNext()
        }

        override fun onServiceLost(info: NsdServiceInfo) = handle {
            queue.remove(info.serviceName)
            if (found.remove(info.serviceName) != null) events.success(found.values.toList())
        }

        // Older Android versions only permit one pending resolution.
        private fun resolveNext() {
            if (resolving != null) return
            val info = queue.values.firstOrNull() ?: return
            resolving = info
            val name = info.serviceName
            fun finish(resolved: NsdServiceInfo?) = handle {
                if (resolving !== info) return@handle
                resolving = null
                if (queue[name] === info) {
                    queue.remove(name)
                    val host = resolved?.host?.hostAddress
                    if (host != null && resolved.port in 1..65535) {
                        found[name] = mapOf("name" to name, "host" to host, "port" to resolved.port)
                        events.success(found.values.toList())
                    }
                }
                resolveNext()
            }
            try {
                manager.resolveService(info, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(service: NsdServiceInfo, code: Int) = finish(null)
                    override fun onServiceResolved(service: NsdServiceInfo) = finish(service)
                })
            } catch (_: SecurityException) {
                failed()
            } catch (_: RuntimeException) {
                finish(null)
            }
        }
    }
}
