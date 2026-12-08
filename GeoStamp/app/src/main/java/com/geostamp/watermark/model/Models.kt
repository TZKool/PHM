package com.geostamp.watermark.model

import kotlinx.serialization.Serializable

/** 水印锚点：九宫格位置，配合 margin 与用户拖拽偏移定位。 */
enum class Anchor { TOP_LEFT, TOP_CENTER, TOP_RIGHT, CENTER_LEFT, CENTER, CENTER_RIGHT, BOTTOM_LEFT, BOTTOM_CENTER, BOTTOM_RIGHT }

@Serializable
data class Design(val w: Float = 1000f, val h: Float = 300f)

@Serializable
data class TemplateBg(
    val fill: String? = null,
    val gradient: List<String>? = null,
    val radius: Float = 0f,
    val padding: Float = 0f,
    val stroke: String? = null,
    val strokeWidth: Float = 0f,
)

/**
 * 模板元素。坐标全部基于 design 画布（默认 1000 宽），渲染时整体等比缩放，
 * 因此同一模板在大图导出与手机预览里完全一致（WYSIWYG）。
 */
@Serializable
data class Element(
    val type: String,                // text | badge | line | rect
    val field: String? = null,       // 动态字段，见 WatermarkData.resolve
    val text: String? = null,        // 静态文案
    val x: Float = 0f,
    val y: Float = 0f,
    val w: Float? = null,
    val h: Float? = null,
    val size: Float = 36f,
    val color: String = "#FFFFFF",
    val weight: Int = 400,
    val align: String = "left",      // left | center | right
    val maxLines: Int = 1,
    val autoShrink: Boolean = false,
    val mono: Boolean = false,
    val radius: Float = 12f,
    val paddingX: Float = 0f,
    val paddingY: Float = 0f,
    val fill: String? = null,
    val stroke: String? = null,
    val strokeWidth: Float = 0f,
    val letterSpacing: Float = 0f,
)

@Serializable
data class Template(
    val id: String,
    val name: String,
    val category: String,
    val desc: String = "",
    val anchor: Anchor = Anchor.BOTTOM_LEFT,
    val design: Design = Design(),
    val widthRatio: Float = 0.9f,
    val margin: Float = 0.03f,
    val bg: TemplateBg = TemplateBg(),
    val shadow: Boolean = true,
    val textTheme: String = "light",  // light | dark
    val elements: List<Element> = emptyList(),
)

enum class CoordFormat { DECIMAL, DMS }

/** 水印上显示的坐标系。只影响显示的数字，导出 EXIF 仍写 WGS84。 */
enum class CoordSystem(val label: String, val note: String) {
    WGS84("WGS84", "EXIF 原始值，国际通用、GPS 设备直出"),
    GCJ02("GCJ-02", "高德 / 腾讯使用的国测局坐标（火星坐标）"),
    BD09("BD-09", "百度坐标，在 GCJ-02 上再偏移一次"),
}

/** 水印里可选的内容项：勾选后模板里对应字段才会绘制。 */
data class ContentItem(val id: String, val title: String, val subtitle: String, val fields: List<String>)

object ContentItems {
    val all: List<ContentItem> = listOf(
        ContentItem("latitude", "纬度", "EXIF GPSLatitude", listOf("latValue", "lat")),
        ContentItem("longitude", "经度", "EXIF GPSLongitude", listOf("lngValue", "lng")),
        ContentItem("coordSys", "坐标系", "WGS84 / GCJ-02 / BD-09", listOf("coordSys")),
        ContentItem("address", "地址", "逆地理编码结果", listOf("address", "addressShort", "addressLabel")),
        ContentItem("time", "时间", "按时间来源与格式生成", listOf("time", "timeShort", "datetime")),
        ContentItem("date", "日期", "拍摄日期", listOf("date", "dateCN", "dateDot")),
        ContentItem("weekdayWeather", "星期与天气", "星期 / 天气 / 温度", listOf("weekday", "weekdayWeather", "weather")),
        ContentItem("device", "设备型号", "Make + Model", listOf("device")),
        ContentItem("brand", "品牌", "Make", listOf("brand")),
        ContentItem("lens", "镜头", "LensModel", listOf("lens")),
        ContentItem("aperture", "光圈", "FNumber", listOf("aperture")),
        ContentItem("shutter", "快门", "ExposureTime", listOf("shutter")),
        ContentItem("iso", "ISO", "ISOSpeedRatings", listOf("iso")),
        ContentItem("focal", "焦距", "FocalLength", listOf("focal")),
        ContentItem("altitude", "海拔", "GPSAltitude", listOf("altitude")),
        ContentItem("gpsTime", "GPS 时间", "GPS 时间戳", listOf("gpsTime")),
        ContentItem("size", "图片尺寸", "图片宽高", listOf("size")),
        ContentItem("software", "软件", "Software", listOf("software")),
        ContentItem("title", "标题", "自定义标题", listOf("title")),
        ContentItem("note", "备注", "自定义备注", listOf("note")),
        ContentItem("verify", "防伪码", "一致性校验码", listOf("verify")),
    )

    /** 字段 -> 内容项 id 的反查表。 */
    val fieldOwner: Map<String, String> = all
        .flatMap { item -> item.fields.map { it to item.id } }
        .toMap() + ("coords" to "latitude")
}

data class WatermarkStyle(
    val templateId: String,
    val scale: Float = 1f,
    val offsetX: Float = 0f,        // 相对图片宽度
    val offsetY: Float = 0f,        // 相对图片高度
    val opacity: Float = 1f,
    val fontScale: Float = 1f,
    val coordFormat: CoordFormat = CoordFormat.DECIMAL,
    val coordSystem: CoordSystem = CoordSystem.WGS84,
    val decimalDigits: Int = 6,
    /** 未勾选的内容项 id（默认全勾选）。 */
    val hiddenKeys: Set<String> = emptySet(),
    val showSeconds: Boolean = true,
    val note: String = "",
    val title: String = "",
    val overrides: Map<String, String> = emptyMap(),
    /** 用户自定义追加行（内容面板「添加自定义行」写入）。 */
    val customLines: List<String> = emptyList(),
)

/** 一次拍摄的原始信息，全部来自 EXIF，不上传服务器。 */
data class PhotoMeta(
    val latitude: Double? = null,
    val longitude: Double? = null,
    val altitude: Double? = null,
    val accuracyMeters: Float? = null,
    val takenAt: Long? = null,
    val gpsTime: Long? = null,
    val model: String? = null,
    val brand: String? = null,
    val lens: String? = null,
    val aperture: String? = null,
    val shutter: String? = null,
    val iso: String? = null,
    val focal: String? = null,
    val software: String? = null,
    val width: Int = 0,
    val height: Int = 0,
    val hasGps: Boolean = false,
    val gpsFromNeighbor: Boolean = false,
) {
    val lat: Double get() = latitude ?: 0.0
    val lng: Double get() = longitude ?: 0.0
}

enum class GeoState { IDLE, LOADING, DONE, NO_GPS, ERROR }

/** 某一个逆地理解析服务返回的结果。 */
data class GeoPlace(
    val providerId: String,
    val providerName: String,
    val address: String? = null,
    val poi: String? = null,
    val province: String? = null,
    val city: String? = null,
    val district: String? = null,
    val township: String? = null,
    val street: String? = null,
    val number: String? = null,
    val level: String? = null,
    val distance: Int? = null,
    val coordSys: String = "GCJ-02",
    val latencyMs: Long = 0L,
) {
    /** 粒度评分：门牌 > POI > 街道 > 乡镇 > 区县 > 城市，用于多源择优。 */
    fun score(): Int {
        var s = 10
        if (!address.isNullOrBlank()) s += 10
        if (!city.isNullOrBlank()) s += 5
        if (!district.isNullOrBlank()) s += 8
        if (!township.isNullOrBlank()) s += 10
        if (!street.isNullOrBlank()) s += 15
        if (!number.isNullOrBlank()) s += 25
        if (!poi.isNullOrBlank()) s += 20
        if (distance != null) s += (30 - (distance / 50)).coerceIn(0, 25)
        if (level != null && (level.contains("门牌") || level.contains("兴趣点") || level.contains("POI"))) s += 10
        return s
    }
}

data class GeoReport(
    val best: GeoPlace? = null,
    val alternatives: List<GeoPlace> = emptyList(),
    val mergedAddress: String? = null,
    val precisionLabel: String = "未解析",
    val sourceLabel: String = "",
) {
    val hasResult: Boolean get() = best != null
}
