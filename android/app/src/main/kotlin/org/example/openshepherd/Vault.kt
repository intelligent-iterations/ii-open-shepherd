package org.example.openshepherd

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

internal class Vault(private val directory: File) : MethodChannel.MethodCallHandler {
    private val alias = "shepherd.storage.v1"
    private val codec = StandardMessageCodec.INSTANCE

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val saved = store.getKey(alias, null)
        if (saved != null) return saved as SecretKey
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setKeySize(256)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        )
        return generator.generateKey()
    }

    private fun file(name: String) = AtomicFile(File(directory, name))

    @Suppress("UNCHECKED_CAST")
    private fun read(name: String): MutableMap<String, Any> {
        val source = file(name)
        if (!source.baseFile.exists() && !File(directory, "$name.bak").exists()) return mutableMapOf()
        val bytes = source.readFully()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12))
        cipher.updateAAD(name.toByteArray())
        val clear = cipher.doFinal(bytes, 12, bytes.size - 12)
        val buffer = ByteBuffer.wrap(clear).order(ByteOrder.nativeOrder())
        return (codec.decodeMessage(buffer) as Fields).toMutableMap()
    }

    private fun write(name: String, data: Fields) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        require(cipher.iv.size == 12)
        cipher.updateAAD(name.toByteArray())
        val encoded = requireNotNull(codec.encodeMessage(data))
        val clear = ByteArray(encoded.position())
        encoded.flip()
        encoded.get(clear)
        val encrypted = cipher.doFinal(clear)
        val target = file(name)
        val output = target.startWrite()
        try {
            output.write(cipher.iv)
            output.write(encrypted)
            target.finishWrite(output)
        } catch (e: Exception) {
            target.failWrite(output)
            throw e
        }
    }

    @Suppress("UNCHECKED_CAST")
    @Synchronized
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            val args = call.arguments as? Fields ?: emptyMap()
            val value = when (call.method) {
                "settings" -> read("settings")
                "change", "clearSettings" -> {
                    val settings = read("settings")
                    if (call.method == "clearSettings") settings.clear()
                    else {
                        val key = args["key"] as String
                        require(key.startsWith("flutter."))
                        val value = args["value"]
                        if (value != null) settings[key] = value else settings.remove(key)
                    }
                    write("settings", settings)
                    true
                }
                "list", "save", "unlock", "forget" -> {
                    val rows = (read("logins")["profiles"] as? List<Fields>).orEmpty().toMutableList()
                    val response = Logins(rows).perform(call.method, args)
                    if (call.method == "save" || call.method == "forget") {
                        write("logins", mapOf("profiles" to rows))
                    }
                    response
                }
                else -> return result.notImplemented()
            }
            result.success(value)
        } catch (_: Exception) {
            result.error("storage", "Could not access encrypted device storage.", null)
        }
    }
}
