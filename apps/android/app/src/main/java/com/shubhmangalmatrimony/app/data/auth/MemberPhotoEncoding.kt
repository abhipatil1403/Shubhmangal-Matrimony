package com.shubhmangalmatrimony.app.data.auth

import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import kotlin.math.roundToInt

internal class InvalidPhoto : IOException()

internal object MemberPhotoEncoding {
    const val maximumUploadBytes = 2 * 1_024 * 1_024
    private const val maxSelectionBytes = 20 * 1_024 * 1_024
    private const val maxEdge = 1_600

    fun normalize(resolver: ContentResolver, uri: Uri): ByteArray {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) throw InvalidPhoto()
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val buffer = ByteArray(16_384)
            val output = ByteArrayOutputStream()
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (output.size() + count > maxSelectionBytes) throw InvalidPhoto()
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        } ?: throw InvalidPhoto()
        val decoded = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                val size = info.size
                requireSafeDimensions(size.width, size.height)
                val scale = (maxEdge.toFloat() / maxOf(size.width, size.height)).coerceAtMost(1f)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSize((size.width * scale).roundToInt().coerceAtLeast(1),
                    (size.height * scale).roundToInt().coerceAtLeast(1))
            }
        } else {
            decodeLegacy(bytes)
        }
        try {
            val resizeRatio = (maxEdge.toFloat() / maxOf(decoded.width, decoded.height)).coerceAtMost(1f)
            val width = (decoded.width * resizeRatio).roundToInt().coerceAtLeast(1)
            val height = (decoded.height * resizeRatio).roundToInt().coerceAtLeast(1)
            val canvasBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            try {
                Canvas(canvasBitmap).apply {
                    drawColor(Color.WHITE)
                    scale(width.toFloat() / decoded.width, height.toFloat() / decoded.height)
                    drawBitmap(decoded, 0f, 0f, null)
                }
                val output = ByteArrayOutputStream()
                for (quality in listOf(90, 80, 70)) {
                    if (!canvasBitmap.compress(Bitmap.CompressFormat.JPEG, quality, output)) throw InvalidPhoto()
                    if (output.size() <= maximumUploadBytes) return output.toByteArray()
                    output.reset()
                }
                throw InvalidPhoto()
            } finally {
                canvasBitmap.recycle()
            }
        } finally {
            decoded.recycle()
        }
    }

    private fun decodeLegacy(bytes: ByteArray): Bitmap {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        requireSafeDimensions(options.outWidth, options.outHeight)
        options.inJustDecodeBounds = false
        while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize.coerceAtLeast(1) > maxEdge * 2) {
            options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
        }
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options) ?: throw InvalidPhoto()
        val orientation = bytes.inputStream().use { source ->
            runCatching { ExifInterface(source).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1) }.getOrDefault(1)
        }
        val transform = Matrix()
        when (orientation) {
            2 -> transform.setScale(-1f, 1f)
            3 -> transform.setRotate(180f)
            4 -> transform.setScale(1f, -1f)
            5 -> {
                transform.setRotate(90f)
                transform.postScale(-1f, 1f)
            }
            6 -> transform.setRotate(90f)
            7 -> {
                transform.setRotate(270f)
                transform.postScale(-1f, 1f)
            }
            8 -> transform.setRotate(270f)
            else -> return bitmap
        }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, transform, true).also {
            if (it !== bitmap) bitmap.recycle()
        }
    }

    private fun requireSafeDimensions(width: Int, height: Int) {
        if (width !in 1..16_000 || height !in 1..16_000 || width.toLong() * height > 100_000_000L) throw InvalidPhoto()
    }
}
