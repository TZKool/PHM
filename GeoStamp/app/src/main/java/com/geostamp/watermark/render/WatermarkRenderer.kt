package com.geostamp.watermark.render

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import com.geostamp.watermark.model.Anchor
import com.geostamp.watermark.model.ContentItems
import com.geostamp.watermark.model.Element
import com.geostamp.watermark.model.Template
import com.geostamp.watermark.model.WatermarkData
import com.geostamp.watermark.model.WatermarkStyle
import kotlin.math.max
import kotlin.math.min

/** 水印在图片坐标系中的位置与尺寸。 */
data class Placement(val x: Float, val y: Float, val width: Float, val height: Float) {
    val rect: RectF get() = RectF(x, y, x + width, y + height)
}

/**
 * 水印渲染器：预览与导出共用同一套绘制逻辑，保证「所见即所得」。
 * 模板坐标基于 design.w 的逻辑画布，所有尺寸按 scale 等比缩放。
 */
object WatermarkRenderer {

    /** 勾选但模板没有引用的内容项，追加为水印底部的额外行。 */
    data class ExtraLine(val field: String, val text: String)

    fun extraLines(template: Template, data: WatermarkData): List<ExtraLine> {
        val used = template.elements.mapNotNull { it.field }.toSet()
        val out = mutableListOf<ExtraLine>()
        ContentItems.all.forEach { item ->
            if (item.id in data.style.hiddenKeys) return@forEach
            val shown = item.fields.any { it in used } ||
                ((item.id == "latitude" || item.id == "longitude") && "coords" in used)
            if (shown) return@forEach
            for (f in item.fields) {
                val text = data.resolve(f)
                if (text.isNotBlank()) {
                    out += ExtraLine(f, text)
                    break
                }
            }
        }
        return out
    }

    fun extraHeightDesign(template: Template, lines: Int): Float {
        if (lines <= 0) return 0f
        val base = template.design.w * 0.030f
        return base * 0.55f + lines * base * 1.35f
    }

    fun placement(template: Template, style: WatermarkStyle, data: WatermarkData, imageWidth: Float, imageHeight: Float): Placement =
        placement(template, style, imageWidth, imageHeight, extraHeightDesign(template, extraLines(template, data).size))

    fun placement(
        template: Template, style: WatermarkStyle, imageWidth: Float, imageHeight: Float,
        extraDesignHeight: Float = 0f,
    ): Placement {
        val margin = imageWidth * template.margin
        // 水印严格按图片宽度等比缩放，预览与导出观感一致；再用边距与半屏高度兜底
        val ratio = template.widthRatio.coerceIn(0.2f, 0.98f)
        val boxWidth = minOf(imageWidth * ratio * style.scale, maxOf(imageWidth - margin * 2f, imageWidth * 0.2f))
        val boxHeight = minOf(boxWidth / template.design.w * (template.design.h + extraDesignHeight), imageHeight * 0.6f)
        val baseX = when (template.anchor) {
            Anchor.TOP_LEFT, Anchor.CENTER_LEFT, Anchor.BOTTOM_LEFT -> margin
            Anchor.TOP_CENTER, Anchor.CENTER, Anchor.BOTTOM_CENTER -> (imageWidth - boxWidth) / 2f
            else -> imageWidth - boxWidth - margin
        }
        val baseY = when (template.anchor) {
            Anchor.TOP_LEFT, Anchor.TOP_CENTER, Anchor.TOP_RIGHT -> margin
            Anchor.CENTER_LEFT, Anchor.CENTER, Anchor.CENTER_RIGHT -> (imageHeight - boxHeight) / 2f
            else -> imageHeight - boxHeight - margin
        }
        val x = baseX + style.offsetX * imageWidth
        val y = baseY + style.offsetY * imageHeight
        return Placement(x, y, boxWidth, boxHeight)
    }

    fun draw(
        canvas: Canvas,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        placement: Placement,
    ) {
        val scale = placement.width / template.design.w
        val padding = template.bg.padding * scale
        canvas.save()
        canvas.clipRect(placement.x, placement.y, placement.x + placement.width, placement.y + placement.height)

        val layer = canvas.saveLayerAlpha(
            placement.x, placement.y, placement.x + placement.width, placement.y + placement.height,
            (style.opacity.coerceIn(0f, 1f) * 255).toInt(),
        )

        canvas.translate(placement.x, placement.y)
        drawBackground(canvas, template, placement, scale)
        canvas.translate(padding, padding)
        val contentWidth = placement.width - padding * 2
        template.elements.forEach { element ->
            drawElement(canvas, element, template, data, style, scale, contentWidth)
        }

        // 勾选但模板没有对应元素的内容：按顺序追加在模板内容下方
        val extras = extraLines(template, data)
        if (extras.isNotEmpty()) {
            val base = template.design.w * 0.030f
            val color = extraTextColor(template)
            var y = template.design.h + base * 0.55f
            extras.forEach { line ->
                val el = Element(
                    type = "text", text = line.text, x = 0f, y = y,
                    w = template.design.w - template.bg.padding * 2f,
                    size = base * 0.9f, color = color, weight = 400,
                    align = "left", maxLines = 1, autoShrink = true,
                )
                drawElement(canvas, el, template, data, style, scale, contentWidth)
                y += base * 1.35f
            }
        }
        canvas.restoreToCount(layer)
        canvas.restore()
    }

    /** 额外行文字颜色：浅色卡片用深色字，深色模板用浅色字。 */
    fun extraTextColor(template: Template): String {
        val fill = template.bg.fill ?: return "#FFFFFFE6"
        val c = parseColor(fill)
        val lum = 0.299f * Color.red(c) / 255f + 0.587f * Color.green(c) / 255f + 0.114f * Color.blue(c) / 255f
        return if (lum > 0.6f) "#111827E6" else "#FFFFFFE6"
    }

    private fun drawBackground(canvas: Canvas, template: Template, placement: Placement, scale: Float) {
        val bg = template.bg
        val rect = RectF(0f, 0f, placement.width, placement.height)
        if (bg.fill != null || bg.gradient != null) {
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                bg.fill?.let { color = parseColor(it) }
                bg.gradient?.takeIf { it.size >= 2 }?.let { colors ->
                    shader = LinearGradient(
                        0f, 0f, 0f, placement.height,
                        colors.map { parseColor(it) }.toIntArray(), null, Shader.TileMode.CLAMP,
                    )
                }
            }
            val radius = bg.radius * scale
            if (radius > 0f) canvas.drawRoundRect(rect, radius, radius, paint) else canvas.drawRect(rect, paint)
        }
        if (bg.stroke != null && bg.strokeWidth > 0f) {
            val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                color = parseColor(bg.stroke)
                strokeWidth = bg.strokeWidth * scale
            }
            val radius = bg.radius * scale
            val inset = strokePaint.strokeWidth / 2f
            val strokeRect = RectF(rect.left + inset, rect.top + inset, rect.right - inset, rect.bottom - inset)
            if (radius > 0f) canvas.drawRoundRect(strokeRect, radius, radius, strokePaint)
            else canvas.drawRect(strokeRect, strokePaint)
        }
    }

    private fun drawElement(
        canvas: Canvas,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: Float,
        contentWidth: Float,
        shiftY: Float = 0f,
    ) {
        val ey = element.y - shiftY
        when (element.type) {
            "line" -> {
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = parseColor(element.color) }
                val w = max(element.w ?: element.size, 1f) * scale
                val h = max(element.h ?: element.size, 1f) * scale
                val radius = min(w, h) / 2f
                canvas.drawRoundRect(
                    RectF(element.x * scale, ey * scale, element.x * scale + w, ey * scale + h),
                    radius, radius, paint,
                )
            }
            "rect" -> {
                val w = (element.w ?: 40f) * scale
                val h = (element.h ?: 40f) * scale
                val rect = RectF(element.x * scale, ey * scale, element.x * scale + w, ey * scale + h)
                element.fill?.let {
                    canvas.drawRoundRect(rect, element.radius * scale, element.radius * scale, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        color = parseColor(it)
                        this.style = Paint.Style.FILL
                    })
                }
                element.stroke?.let {
                    canvas.drawRoundRect(rect, element.radius * scale, element.radius * scale, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                        color = parseColor(it)
                        this.style = Paint.Style.STROKE
                        strokeWidth = element.strokeWidth * scale
                    })
                }
            }
            "badge" -> drawBadge(canvas, element, template, data, style, scale, shiftY)
            else -> drawText(canvas, element, template, data, style, scale, contentWidth, shiftY)
        }
    }

    private fun drawBadge(
        canvas: Canvas,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: Float,
        shiftY: Float = 0f,
    ) {
        val ey = element.y - shiftY
        val label = element.text ?: data.resolve(element.field)
        if (label.isBlank()) return
        val textSize = element.size * scale * style.fontScale
        val paint = textPaint(element, template, textSize, style)
        val textWidth = paint.measureText(label)
        val padX = element.paddingX * scale
        val padY = element.paddingY * scale
        val w = textWidth + padX * 2
        val h = textSize + padY * 2
        val rect = RectF(element.x * scale, ey * scale, element.x * scale + w, ey * scale + h)
        canvas.drawRoundRect(rect, element.radius * scale, element.radius * scale, Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = parseColor(element.fill ?: "#FFFFFF")
            this.style = Paint.Style.FILL
        })
        paint.color = parseColor(element.color)
        canvas.drawText(label, rect.left + padX, rect.top + padY + textSize * 0.82f, paint)
    }

    private fun drawText(
        canvas: Canvas,
        element: Element,
        template: Template,
        data: WatermarkData,
        style: WatermarkStyle,
        scale: Float,
        contentWidth: Float,
        shiftY: Float = 0f,
    ) {
        val value = when {
            element.text != null -> element.text
            else -> data.resolve(element.field)
        }
        if (value.isBlank()) return

        var textSize = element.size * scale * style.fontScale
        val boxX = element.x * scale
        val boxTop = (element.y - shiftY) * scale
        // 可用宽度按内容区裁一刀：模板里若把文字框写超出内边距，字会被面板 clip 切掉尾巴
        val available = contentWidth / scale - element.x
        val boxWidth = minOf(element.w ?: available, available)
        val maxWidth = (boxWidth * scale).coerceAtLeast(40f)

        val maxLines = element.maxLines.coerceAtLeast(1)
        var paint = textPaint(element, template, textSize, style)
        var lines: List<String>
        if (maxLines == 1) {
            // 单行字段（时间/日期/经纬度）绝不折行截字：超宽就缩字号，和 iOS 端一致
            if (element.autoShrink) {
                var guard = 0
                while (paint.measureText(value) > maxWidth && guard < 14) {
                    textSize *= 0.92f
                    paint = textPaint(element, template, textSize, style)
                    guard++
                }
            }
            lines = listOf(value)
        } else {
            lines = wrap(value, paint, maxWidth, maxLines)
            if (element.autoShrink) {
                var guard = 0
                while (lines.size > maxLines && guard < 10) {
                    textSize *= 0.92f
                    paint = textPaint(element, template, textSize, style)
                    lines = wrap(value, paint, maxWidth, maxLines)
                    guard++
                }
            }
        }

        val lineHeight = textSize * 1.22f
        lines.forEachIndexed { index, line ->
            val lineWidth = paint.measureText(line)
            val x = when (element.align) {
                "center" -> boxX + (maxWidth - lineWidth) / 2f
                "right" -> boxX + maxWidth - lineWidth
                else -> boxX
            }
            val baseline = boxTop + textSize * 0.82f + index * lineHeight
            canvas.drawText(line, x, baseline, paint)
        }
    }

    private fun textPaint(element: Element, template: Template, textSize: Float, style: WatermarkStyle): Paint {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            this.textSize = textSize
            color = parseColor(element.color)
            isSubpixelText = true
            typeface = when {
                element.mono -> Typeface.create(Typeface.MONOSPACE, if (element.weight >= 600) Typeface.BOLD else Typeface.NORMAL)
                element.weight >= 600 -> Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                else -> Typeface.create(Typeface.DEFAULT, Typeface.NORMAL)
            }
            if (element.letterSpacing != 0f) letterSpacing = element.letterSpacing
        }
        if (template.shadow) {
            paint.setShadowLayer(textSize * 0.06f + 1f, 0f, textSize * 0.02f + 1f, 0x8C000000.toInt())
        }
        return paint
    }

    /** 中英混排的简单折行：优先在空格处断，超宽才逐字断开；最多 maxLines 行。 */
    private fun wrap(text: String, paint: Paint, maxWidth: Float, maxLines: Int): List<String> {
        if (text.isEmpty()) return emptyList()
        if (paint.measureText(text) <= maxWidth) return listOf(text)
        val result = ArrayList<String>()
        val current = StringBuilder()
        for (ch in text) {
            current.append(ch)
            if (paint.measureText(current.toString()) > maxWidth) {
                if (ch == ' ' || ch == '·' || ch == '，' || ch == ',') {
                    result.add(current.toString().trimEnd())
                    current.clear()
                } else {
                    // 回退一个字符，避免行首出现半个词
                    val cut = current.length - 1
                    if (cut > 0) {
                        result.add(current.substring(0, cut))
                        current.clear()
                        current.append(ch)
                    }
                }
                if (result.size >= maxLines) break
            }
        }
        if (result.size < maxLines && current.isNotEmpty()) {
            result.add(current.toString().trimEnd())
        }
        return result.take(maxLines)
    }

    fun parseColor(raw: String): Int = runCatching {
        when {
            raw.length == 9 -> Color.parseColor(raw)
            raw.length == 7 -> Color.parseColor(raw)
            raw.length == 4 -> Color.parseColor(raw)
            else -> Color.WHITE
        }
    }.getOrDefault(Color.WHITE)
}