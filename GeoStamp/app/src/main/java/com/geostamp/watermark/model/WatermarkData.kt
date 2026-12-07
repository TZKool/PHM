package com.geostamp.watermark.model

import com.geostamp.watermark.geo.Coordinate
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

    /** 按当前坐标系换算后的显示经纬度，只影响显示，不影响地址解析与 EXIF 回写。 */
    private val displayCoords: Pair<Double, Double>
        get() = when (style.coordSystem) {
            CoordSystem.WGS84 -> meta.lat to meta.lng
            CoordSystem.GCJ02 -> Coordinate.wgs84ToGcj02(meta.lat, meta.lng)
            CoordSystem.BD09 -> {
                val g = Coordinate.wgs84ToGcj02(meta.lat, meta.lng)
                Coordinate.gcj02ToBd09(g.first, g.second)
            }
        }

    /** 字段是否被内容勾选；模板里没有归属项的字段始终可见。 */
    fun isVisible(field: String): Boolean {
        val key = ContentItems.fieldOwner[field] ?: return true
        if (field == "coords") {
            return "latitude" !in style.hiddenKeys && "longitude" !in style.hiddenKeys
        }
        return key !in style.hiddenKeys
    }

    private fun latText(): String {
        val v = displayCoords.first
        return when (style.coordFormat) {
            CoordFormat.DMS -> Formatters.dms(v, true)
            CoordFormat.DECIMAL -> Formatters.decimal(v, style.decimalDigits) + if (v >= 0) "°N" else "°S"
        }
    }

    private fun lngText(): String {
        val v = displayCoords.second
        return when (style.coordFormat) {
            CoordFormat.DMS -> Formatters.dms(v, false)
            CoordFormat.DECIMAL -> Formatters.decimal(v, style.decimalDigits) + if (v >= 0) "°E" else "°W"
        }
    }

    private val addressText: String
        get() = style.overrides["address"]?.takeIf { it.isNotBlank() }
            ?: report?.mergedAddress?.takeIf { it.isNotBlank() }
            ?: place?.address?.takeIf { it.isNotBlank() }
            ?: place?.poi
            ?: ""

    fun resolve(field: String?): String {
        if (field.isNullOrBlank()) return ""
        // 未勾选的内容项一律不输出，模板对应元素会因空串被跳过。
        if (!isVisible(field)) return ""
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
            "coords" -> {
                val d = displayCoords
                val base = Formatters.coordPair(d.first, d.second, style.coordFormat, withLabel = true, digits = style.decimalDigits)
                if (isVisible("coordSys")) "$base  ·  ${style.coordSystem.label}" else base
            }
            "coordSys" -> style.coordSystem.label
            "brand" -> meta.brand ?: ""
            "aperture" -> meta.aperture?.takeIf { it.isNotBlank() }?.let { "光圈 f/$it" } ?: ""
            "shutter" -> meta.shutter?.takeIf { it.isNotBlank() }?.let { "快门 $it" } ?: ""
            "iso" -> meta.iso?.takeIf { it.isNotBlank() }?.let { "ISO $it" } ?: ""
            "focal" -> meta.focal?.takeIf { it.isNotBlank() }?.let { "焦距 ${it}mm" } ?: ""
            "gpsTime" -> meta.gpsTime?.let { "GPS ${Formatters.fmt("yyyy-MM-dd HH:mm:ss", it)}" } ?: ""
            "size" -> if (meta.width > 0 && meta.height > 0) "${meta.width}×${meta.height}" else ""
            "software" -> meta.software ?: ""
            "altitude" -> meta.altitude?.let { "海拔 ${Formatters.decimal(it, 1)}m" } ?: ""
            "accuracy" -> meta.accuracyMeters?.let { "定位精度 ±${it.toInt()}m" } ?: ""
            "device" -> listOfNotNull(meta.brand, meta.model).filter { it.isNotBlank() }.joinToString(" ")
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
