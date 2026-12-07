package com.geostamp.watermark.model

import com.geostamp.watermark.util.Formatters
import java.security.MessageDigest

/**
 * 水印渲染时的数据源：把 EXIF、逆地理结果、用户编辑合并成模板可绑定的字段表。
 * 所有字段都是"按需计算"的，模板里换个字段不需要改代码。
 */
class WatermarkData(
    val meta: PhotoMeta,
    val place: GeoPlace?,
    val report: GeoReport?,
    val style: WatermarkStyle,
    val weather: String = "",
    val temperature: String = "",
) {
    private val takenAt: Long get() = meta.takenAt ?: System.currentTimeMillis()

    /** 六位防伪码：由拍摄信息派生，用于水印一致性校验（非密码学签名，详见设计文档）。 */
    val verifyCode: String by lazy {
        val seed = buildString {
            append(meta.lat); append(meta.lng); append(takenAt)
            append(meta.model ?: ""); append(style.templateId)
        }
        val digest = MessageDigest.getInstance("SHA-1").digest(seed.toByteArray())
        val alphabet = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
        buildString { digest.take(6).forEach { append(alphabet[(it.toInt() and 0xFF) % alphabet.length]) } }
    }

    private fun latText(): String = when (style.coordFormat) {
        CoordFormat.DMS -> Formatters.dms(meta.lat, true)
        CoordFormat.DECIMAL -> Formatters.decimal(meta.lat) + "°N"
    }

    private fun lngText(): String = when (style.coordFormat) {
        CoordFormat.DMS -> Formatters.dms(meta.lng, false)
        CoordFormat.DECIMAL -> Formatters.decimal(meta.lng) + "°E"
    }

    private val addressText: String
        get() = report?.mergedAddress?.takeIf { it.isNotBlank() }
            ?: place?.address?.takeIf { it.isNotBlank() }
            ?: place?.poi
            ?: ""

    fun resolve(field: String?): String {
        if (field.isNullOrBlank()) return ""
        style.overrides[field]?.let { return it }
        return when (field) {
            "time" -> Formatters.fmt(if (style.showSeconds) "HH:mm:ss" else "HH:mm", takenAt)
            "timeShort" -> Formatters.fmt("HH:mm", takenAt)
            "date" -> Formatters.fmt("yyyy-MM-dd", takenAt)
            "dateCN" -> Formatters.fmt("yyyy年M月d日", takenAt)
            "dateDot" -> Formatters.fmt("yyyy.MM.dd", takenAt)
            "weekday" -> Formatters.weekday(takenAt)
            "weekdayWeather" -> listOfNotNull(
                Formatters.weekday(takenAt),
                weather.takeIf { it.isNotBlank() },
                temperature.takeIf { it.isNotBlank() }?.let { it + "℃" },
            ).joinToString("  ")
            "weather" -> listOfNotNull(weather.takeIf { it.isNotBlank() }, temperature.takeIf { it.isNotBlank() }?.let { it + "℃" })
                .joinToString(" ").ifBlank { "—" }
            "address" -> addressText
            "addressShort" -> (place?.poi ?: place?.street ?: place?.township ?: place?.district ?: "").ifBlank { addressText }
            "addressLabel" -> "地址"
            "timeLabel" -> "时间"
            "latValue" -> "纬度  ${latText()}"
            "lngValue" -> "经度  ${lngText()}"
            "lat" -> latText()
            "lng" -> lngText()
            "coords" -> Formatters.coordPair(meta.lat, meta.lng, style.coordFormat, withLabel = true)
            "altitude" -> meta.altitude?.let { "海拔 ${Formatters.decimal(it, 1)}m" } ?: ""
            "accuracy" -> meta.accuracyMeters?.let { "定位精度 ±${it.toInt()}m" } ?: ""
            "device" -> meta.model ?: ""
            "datetime" -> Formatters.fmt("yyyy-MM-dd HH:mm:ss", takenAt)
            "verify" -> "防伪码 $verifyCode"
            "title" -> style.title.ifBlank { "现场记录" }
            "note" -> style.note.ifBlank { "长按水印可编辑备注" }
            "source" -> report?.sourceLabel ?: ""
            "custom" -> ""
            else -> style.overrides[field] ?: ""
        }
    }
}
