package org.example.openshepherd

import android.app.Activity
import android.content.ClipboardManager
import android.content.Intent
import android.net.ConnectivityManager
import android.net.Network
import android.net.nsd.NsdManager
import android.net.Uri
import android.provider.OpenableColumns
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val keyPicker = 617
    private val photoPicker = 618
    private var pending: MethodChannel.Result? = null
    private var pendingPhotos: MethodChannel.Result? = null
    private val reads = Executors.newSingleThreadExecutor()
    private var nearby: NearbyServers? = null
    private var changes: NetworkChanges? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        // Hide session contents from the system task switcher. A user may
        // still deliberately capture a screenshot while the app is open.
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        val messenger = engine.dartExecutor.binaryMessenger
        val vault = MethodChannel(
            messenger, "relay/deviceStorage",
            io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        )
        vault.setMethodCallHandler(Vault(noBackupFilesDir))
        nearby = NearbyServers(getSystemService(NsdManager::class.java))
        changes = NetworkChanges(getSystemService(ConnectivityManager::class.java))
        EventChannel(messenger, "relay/sshHosts").setStreamHandler(nearby)
        EventChannel(messenger, "relay/networkChanges").setStreamHandler(changes)
        MethodChannel(messenger, "relay/clipboardImages").setMethodCallHandler { call, result ->
            if (call.method != "read") return@setMethodCallHandler result.notImplemented()
            val clip = getSystemService(ClipboardManager::class.java)?.primaryClip
            val uris = (0 until (clip?.itemCount ?: 0)).mapNotNull { clip?.getItemAt(it)?.uri }
                .filter { it.scheme == "content" && contentResolver.getType(it)?.startsWith("image/") == true }
                .take(PastedImages.MAX)
            if (uris.isEmpty()) return@setMethodCallHandler result.success(null)
            readImages(uris, result)
        }
        MethodChannel(messenger, "relay/photoPicker").setMethodCallHandler { call, result ->
            when {
                call.method != "open" -> result.notImplemented()
                pendingPhotos != null -> result.error("busy", "The photo picker is open.", null)
                else -> {
                    pendingPhotos = result
                    try {
                        startActivityForResult(PastedImages.pickIntent(), photoPicker)
                    } catch (_: Exception) {
                        pendingPhotos = null
                        result.error("unavailable", "Cannot open the photo picker.", null)
                    }
                }
            }
        }
        MethodChannel(messenger, "relay/keyPicker").setMethodCallHandler { call, result ->
            when {
                call.method != "open" -> result.notImplemented()
                pending != null -> result.error("busy", "Key picker is open.", null)
                else -> {
                    pending = result
                    try {
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                        startActivityForResult(intent, keyPicker)
                    } catch (_: Exception) {
                        pending = null
                        result.error("unavailable", "Cannot open the file picker.", null)
                    }
                }
            }
        }
    }

    private fun readImages(uris: List<Uri>, result: MethodChannel.Result) {
        reads.execute {
            val images = uris.mapNotNull { runCatching { PastedImages.read(contentResolver, it) }.getOrNull() }
            runOnUiThread { result.success(images) }
        }
    }

    private fun readKey(uri: Uri): Map<String, String> {
        require(uri.scheme == "content")
        val column = OpenableColumns.DISPLAY_NAME
        val name = contentResolver.query(uri, arrayOf(column), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
        val bytes = ByteArray(65537)
        var count = 0
        requireNotNull(contentResolver.openInputStream(uri)).use { stream ->
            while (count < bytes.size) {
                val size = stream.read(bytes, count, bytes.size - count)
                if (size <= 0) break
                count += size
            }
        }
        require(count in 1..65536)
        return mapOf("name" to (name ?: "SSH key"), "text" to bytes.decodeToString(0, count, true))
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == photoPicker) {
            val completion = pendingPhotos ?: return
            pendingPhotos = null
            val uris = if (resultCode == Activity.RESULT_OK) PastedImages.picked(data) else emptyList()
            return if (uris.isEmpty()) completion.success(null) else readImages(uris, completion)
        }
        if (requestCode != keyPicker) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val completion = pending ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pending = null
            return completion.success(null)
        }
        reads.execute {
            val file = runCatching { readKey(uri) }.getOrNull()
            runOnUiThread {
                if (pending === completion) {
                    pending = null
                    if (file != null) completion.success(file)
                    else completion.error("invalid", "Cannot read the SSH key.", null)
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(engine: FlutterEngine) {
        nearby?.onCancel(null)
        changes?.onCancel(null)
        pending?.success(null)
        pending = null
        pendingPhotos?.success(null)
        pendingPhotos = null
        reads.shutdownNow()
        super.cleanUpFlutterEngine(engine)
    }
}

private class NetworkChanges(private val connectivity: ConnectivityManager) : EventChannel.StreamHandler {
    private var callback: ConnectivityManager.NetworkCallback? = null
    private val main = android.os.Handler(android.os.Looper.getMainLooper())

    override fun onListen(args: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val next = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                main.post { if (callback === this) events.success(true) }
            }
        }
        connectivity.registerDefaultNetworkCallback(next)
        callback = next
    }

    override fun onCancel(args: Any?) {
        callback?.let { runCatching { connectivity.unregisterNetworkCallback(it) } }
        callback = null
    }
}
