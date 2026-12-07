package com.geostamp.watermark.export

import android.content.ContentValues
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.exifinterface.media.ExifInterface
import com.geostamp.watermark.model.PhotoMeta
import com.geostamp.watermark.model.Template
import com.geostamp.watermark.model.WatermarkData
import com.geostamp.watermark.model.WatermarkStyle
import com.geostamp.watermark.render.WatermarkRenderer
import java.io.File
import java.io.FileOutputStream

/**
 * 导出：按原图分辨率重绘水印（不是把预览图放大），JPEG 95，并回写 EXIF 位置与时间。
 * 原图 EXIF 的 GPS 会保留，方便二次核验；水印文字本身是烧录像素，无法被相册编辑。
 */
object Exporter {

    fun render(src: Bitmap, template: Template, data: WatermarkData, style: WatermarkStyle): Bitmap {
        val out = if (src.isMutable) src else (src.copy(Bitmap.Config.ARGB_8888, true) ?: src)
        val canvas = Canvas(out)
        val placement = WatermarkRenderer.placement(template, style, data, out.width.toFloat(), out.height.toFloat())
        WatermarkRenderer.draw(canvas, template, data, style, placement)
        return out
    }

    fun save(context: Context, bitmap: Bitmap, displayName: String, source: Uri, meta: PhotoMeta): Uri? {
        val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveViaMediaStore(context, bitmap, displayName)
        } else {
            saveLegacy(context, bitmap, displayName)
        }
        uri?.let { copyExif(context, source, it, meta) }
        return uri
    }

    private fun saveViaMediaStore(context: Context, bitmap: Bitmap, name: String): Uri? {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
            put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/GeoStamp")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return null
        val ok = runCatching {
            resolver.openOutputStream(uri)?.use { out ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 95, out)
            } ?: error("openOutputStream failed")
        }.isSuccess
        if (!ok) {
            resolver.delete(uri, null, null)
            return null
        }
        values.clear()
        values.put(MediaStore.Images.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
        return uri
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(context: Context, bitmap: Bitmap, name: String): Uri? {
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "GeoStamp")
        if (!dir.exists() && !dir.mkdirs()) return null
        val file = File(dir, name)
        return runCatching {
            FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 95, it) }
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DATA, file.absolutePath)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(MediaStore.Images.Media.DISPLAY_NAME, name)
            }
            context.contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
        }.getOrNull()
    }

    /** 把原片 EXIF 的位置、时间、机型写回导出图，避免"水印有地址、EXIF 却为空"。 */
    private fun copyExif(context: Context, source: Uri, target: Uri, meta: PhotoMeta) {
        runCatching {
            context.contentResolver.openInputStream(source)?.use { input ->
                val src = ExifInterface(input)
                context.contentResolver.openFileDescriptor(target, "rw")?.use { pfd ->
                    val dst = ExifInterface(pfd.fileDescriptor)
                    listOf(
                        ExifInterface.TAG_DATETIME_ORIGINAL,
                        ExifInterface.TAG_DATETIME,
                        ExifInterface.TAG_MAKE,
                        ExifInterface.TAG_MODEL,
                        ExifInterface.TAG_LENS_MODEL,
                        ExifInterface.TAG_GPS_LATITUDE,
                        ExifInterface.TAG_GPS_LATITUDE_REF,
                        ExifInterface.TAG_GPS_LONGITUDE,
                        ExifInterface.TAG_GPS_LONGITUDE_REF,
                        ExifInterface.TAG_GPS_ALTITUDE,
                        ExifInterface.TAG_GPS_ALTITUDE_REF,
                        ExifInterface.TAG_GPS_TIMESTAMP,
                        ExifInterface.TAG_GPS_DATESTAMP,
                    ).forEach { tag ->
                        src.getAttribute(tag)?.let { dst.setAttribute(tag, it) }
                    }
                    if (meta.hasGps) {
                        dst.setAttribute(ExifInterface.TAG_GPS_LATITUDE, latToDms(meta.lat, true))
                        dst.setAttribute(ExifInterface.TAG_GPS_LATITUDE_REF, if (meta.lat >= 0) "N" else "S")
                        dst.setAttribute(ExifInterface.TAG_GPS_LONGITUDE, latToDms(meta.lng, false))
                        dst.setAttribute(ExifInterface.TAG_GPS_LONGITUDE_REF, if (meta.lng >= 0) "E" else "W")
                    }
                    // 输出图已按方向摆正，必须把方向重置为 NORMAL，否则相册会二次旋转
                    dst.setAttribute(ExifInterface.TAG_ORIENTATION, "1")
                    dst.saveAttributes()
                }
            }
        }
    }

    private fun latToDms(value: Double, isLat: Boolean): String {
        val abs = kotlin.math.abs(value)
        val d = abs.toInt()
        val m = ((abs - d) * 60).toInt()
        val s = ((abs - d) * 60 - m) * 60
        return "$d/1,$m/1,${String.format(java.util.Locale.US, "%.4f", s)}/1"
    }
}