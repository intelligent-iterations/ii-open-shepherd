package org.example.openshepherd

import android.content.ContentResolver
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.os.ext.SdkExtensions
import android.provider.MediaStore
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/**
 * PNG, GIF and WebP images up to 10 MB keep their bytes, so screenshots stay
 * sharp. Photos and larger images become JPEG with the longest side at most
 * 2048 pixels, turned upright and without location or camera metadata.
 */
object PastedImages {
    const val MAX = 4
    private const val LIMIT = 10 * 1024 * 1024
    private val kept = mapOf("image/png" to "png", "image/gif" to "gif", "image/webp" to "webp")

    /** The system photo picker needs no storage permission and returns only the chosen photos. */
    fun pickIntent(): Intent =
        if (Build.VERSION.SDK_INT >= 33 ||
            (Build.VERSION.SDK_INT >= 30 && SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)
        ) {
            Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*")
                .putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, MAX)
        } else {
            Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE)
                .setType("image/*").putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }

    fun picked(data: Intent?): List<Uri> {
        val clip = data?.clipData
        val uris = if (clip != null) (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
        else listOfNotNull(data?.data)
        return uris.filter { it.scheme == "content" }.take(MAX)
    }

    fun read(resolver: ContentResolver, uri: Uri): Map<String, Any>? {
        val bytes = requireNotNull(resolver.openInputStream(uri)).use { stream ->
            val buffer = ByteArrayOutputStream()
            val chunk = ByteArray(65536)
            while (buffer.size() <= 4 * LIMIT) {
                val size = stream.read(chunk)
                if (size < 0) break
                buffer.write(chunk, 0, size)
            }
            buffer.toByteArray()
        }
        if (bytes.isEmpty() || bytes.size > 4 * LIMIT) return null
        val type = kept[resolver.getType(uri)]
        if (type != null && bytes.size <= LIMIT) return mapOf("bytes" to bytes, "type" to type)
        return jpeg(bytes)?.let { mapOf("bytes" to it, "type" to "jpg") }
    }

    fun jpeg(bytes: ByteArray): ByteArray? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val longest = maxOf(bounds.outWidth, bounds.outHeight)
        if (longest <= 0) return null
        var sample = 1
        while (longest / (sample * 2) >= 2048) sample *= 2
        val decoded = BitmapFactory.decodeByteArray(
            bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample },
        ) ?: return null
        val ratio = minOf(1f, 2048f / maxOf(decoded.width, decoded.height))
        val transform = upright(bytes).apply { postScale(ratio, ratio) }
        val image = Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, transform, true)
        // Compressing pixels alone writes no location or camera metadata.
        return ByteArrayOutputStream().use { out ->
            image.compress(Bitmap.CompressFormat.JPEG, 85, out)
            out.toByteArray()
        }
    }

    /** Applies the camera's orientation tag, which the decoder ignores. */
    private fun upright(bytes: ByteArray): Matrix {
        val orientation = runCatching {
            ExifInterface(ByteArrayInputStream(bytes))
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
        return Matrix().apply {
            when (orientation) {
                ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> setScale(-1f, 1f)
                ExifInterface.ORIENTATION_ROTATE_180 -> setRotate(180f)
                ExifInterface.ORIENTATION_FLIP_VERTICAL -> { setRotate(180f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_TRANSPOSE -> { setRotate(90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_90 -> setRotate(90f)
                ExifInterface.ORIENTATION_TRANSVERSE -> { setRotate(-90f); postScale(-1f, 1f) }
                ExifInterface.ORIENTATION_ROTATE_270 -> setRotate(-90f)
            }
        }
    }
}
