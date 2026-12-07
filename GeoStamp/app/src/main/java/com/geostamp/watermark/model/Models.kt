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

data class WatermarkStyle(
    val templateId: String,
    val scale: Float = 1f,
    val offsetX: Float = 0f,        // 相对图片宽度
    val offsetY: Float = 0f,        // 相对图片高度
    val opacity: Float = 1f,
    val fontScale: Float = 1f,
    val coordFormat: CoordFormat = CoordFormat.DECIMAL,
    val showSeconds: Boolean = true,
    val note: String = "",
    val title: String = "",
    val overrides: Map<String, String> = emptyMap(),
)

/** 一次拍摄的原始信息，全部来自 EXIF，不上传服务器。 */
data class PhotoMeta(
    val latitude: Double? = null,
    val longitude: Double? = null,
    val altitude: Double? = null,
    val accuracyMeters: Float? = null,
    val takenAt: Long? = null,
    val model: String? = null,
    val lens: String? = null,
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
