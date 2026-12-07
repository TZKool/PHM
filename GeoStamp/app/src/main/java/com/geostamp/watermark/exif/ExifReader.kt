package com.geostamp.watermark.exif

import android.content.Context
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import com.geostamp.watermark.model.PhotoMeta
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Locale

/**
 * 读取拍照设备写入的 EXIF：GPS、拍摄时间、机型、镜头、定位精度。
 * EXIF 的 GPS 坐标系是 WGS84；调用逆地理前必须按服务要求转换（见 Coordinate）。
 */
class ExifReader(private val context: Context) {

    suspend fun read(uri: Uri): PhotoMeta = withContext(Dispatchers.IO) {
        val latLng = FloatArray(2)
        var hasGps = false
        var altitude: Double? = null
        var accuracy: Float? = null
        var takenAt: Long? = null
        var model: String? = null
        var lens: String? = null
        var brand: String? = null
        var aperture: String? = null
        var shutter: String? = null
        var iso: String? = null
        var focal: String? = null
        var software: String? = null
        var gpsTime: Long? = null
        var width = 0
        var height = 0

        context.contentResolver.openInputStream(uri)?.use { stream ->
            val exif = ExifInterface(stream)
            if (exif.getLatLong(latLng)) hasGps = true
            altitude = exif.getAltitude(Double.NaN).takeUnless { it.isNaN() }
            accuracy = exif.getAttribute("GPSHPositioningError")
                ?.let { parseRational(it) }?.toFloat()?.takeIf { it in 0f..9999f }
            takenAt = exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)?.let { parseExifTime(it) }
                ?: exif.getAttribute(ExifInterface.TAG_DATETIME)?.let { parseExifTime(it) }
            model = exif.getAttribute(ExifInterface.TAG_MODEL)?.trim()
            lens = exif.getAttribute(ExifInterface.TAG_LENS_MODEL)?.trim()
            brand = exif.getAttribute(ExifInterface.TAG_MAKE)?.trim()
            software = exif.getAttribute(ExifInterface.TAG_SOFTWARE)?.trim()
            aperture = exif.getAttribute(ExifInterface.TAG_F_NUMBER)?.let(::numericText)
            shutter = exif.getAttribute(ExifInterface.TAG_EXPOSURE_TIME)?.let(::numericText)
            iso = exif.getAttribute(ExifInterface.TAG_ISO_SPEED_RATINGS)?.trim()
                ?: exif.getAttribute(ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY)?.trim()
            focal = exif.getAttribute(ExifInterface.TAG_FOCAL_LENGTH)?.let(::numericText)
            gpsTime = exif.getAttribute(ExifInterface.TAG_GPS_TIMESTAMP)
                ?.trim()?.toLongOrNull()?.times(1000L)
            width = exif.getAttributeInt(ExifInterface.TAG_IMAGE_WIDTH, 0)
            height = exif.getAttributeInt(ExifInterface.TAG_IMAGE_LENGTH, 0)
        }

        val fileTime = runCatching {
            context.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex("last_modified")
                        .takeIf { it >= 0 } ?: cursor.getColumnIndex("date_modified")
                    if (idx >= 0) cursor.getLong(idx) * 1000L else null
                } else null
            }
        }.getOrNull()

        PhotoMeta(
            latitude = if (hasGps) latLng[0].toDouble() else null,
            longitude = if (hasGps) latLng[1].toDouble() else null,
            altitude = altitude,
            accuracyMeters = accuracy,
            takenAt = takenAt ?: fileTime,
            model = model,
            brand = brand,
            lens = lens,
            aperture = aperture,
            shutter = shutter,
            iso = iso,
            focal = focal,
            software = software,
            gpsTime = gpsTime,
            width = width,
            height = height,
            hasGps = hasGps,
        )
    }

    /** EXIF 数值可能是 "2.8" 也可能是 "1/120"。 */
    private fun numericText(raw: String): String? {
        val v = parseRational(raw)
        if (v <= 0.0) return raw.ifBlank { null }
        return if (v == v.toLong().toDouble()) v.toLong().toString() else String.format(Locale.US, "%.1f", v)
    }

    private fun parseRational(raw: String): Double = runCatching {
        if (raw.contains("/")) {
            val (num, den) = raw.split("/")
            num.toDouble() / den.toDouble()
        } else raw.toDouble()
    }.getOrDefault(0.0)

    private fun parseExifTime(raw: String): Long? = runCatching {
        SimpleDateFormat("yyyy:MM:dd HH:mm:ss", Locale.US).parse(raw)?.time
    }.getOrNull()
}