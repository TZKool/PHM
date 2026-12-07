package com.geostamp.watermark.render

import android.graphics.Bitmap
import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.geostamp.watermark.model.Template
import com.geostamp.watermark.model.WatermarkData
import com.geostamp.watermark.model.WatermarkStyle
import kotlin.math.min

/** 图片在画布中的绘制区域（保持比例居中）。 */
private data class FitRect(val left: Float, val top: Float, val width: Float, val height: Float)

private fun fitRect(canvasWidth: Float, canvasHeight: Float, bitmap: Bitmap): FitRect {
    val scale = min(canvasWidth / bitmap.width, canvasHeight / bitmap.height)
    val w = bitmap.width * scale
    val h = bitmap.height * scale
    return FitRect((canvasWidth - w) / 2f, (canvasHeight - h) / 2f, w, h)
}

@Composable
fun PhotoWatermarkCanvas(
    bitmap: Bitmap,
    template: Template?,
    data: WatermarkData?,
    style: WatermarkStyle?,
    selected: Boolean,
    onTransform: (dxFraction: Float, dyFraction: Float, zoom: Float) -> Unit,
    onLongPress: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val image = remember(bitmap) { bitmap.asImageBitmap() }
    val dash = remember { PathEffect.dashPathEffect(floatArrayOf(20f, 14f)) }

    Canvas(
        modifier = modifier
            .pointerInput(template?.id, style?.templateId) {
                detectTransformGestures { _, pan, zoom, _ ->
                    if (template != null && style != null && (pan != Offset.Zero || zoom != 1f)) {
                        onTransform(
                            pan.x / size.width,
                            pan.y / size.height,
                            zoom,
                        )
                    }
                }
            }
            .pointerInput(template?.id) {
                detectTapGestures(onLongPress = { onLongPress() })
            },
    ) {
        val fit = fitRect(size.width, size.height, bitmap)
        drawImage(
            image = image,
            dstOffset = IntOffset(fit.left.toInt(), fit.top.toInt()),
            dstSize = IntSize(fit.width.toInt(), fit.height.toInt()),
            filterQuality = FilterQuality.Medium,
        )

        if (template != null && data != null && style != null) {
            val placement = WatermarkRenderer.placement(template, style, data, fit.width, fit.height)
            val canvasX = fit.left + placement.x
            val canvasY = fit.top + placement.y
            val scaled = Placement(canvasX, canvasY, placement.width, placement.height)
            drawIntoCanvas { canvas ->
                WatermarkRenderer.draw(canvas.nativeCanvas, template, data, style, scaled)
            }

            if (selected) {
                drawRoundRect(
                    color = Color(0xFFFFD54F),
                    topLeft = Offset(canvasX - 2f, canvasY - 2f),
                    size = Size(placement.width + 4f, placement.height + 4f),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(10f, 10f),
                    style = Stroke(width = 2f, pathEffect = dash),
                )
                val handle = 10f
                listOf(
                    Offset(canvasX, canvasY),
                    Offset(canvasX + placement.width, canvasY),
                    Offset(canvasX, canvasY + placement.height),
                    Offset(canvasX + placement.width, canvasY + placement.height),
                ).forEach { point ->
                    drawCircle(Color(0xFFFFD54F), radius = handle / 2f, center = point)
                }
            }
        }
    }
}

/** 模板缩略图：用当前照片做底，直接渲染该模板，选模板时所见即所得。 */
@Composable
fun TemplateThumb(
    bitmap: Bitmap?,
    template: Template,
    data: WatermarkData?,
    style: WatermarkStyle?,
    modifier: Modifier = Modifier,
) {
    val image = remember(bitmap) { bitmap?.asImageBitmap() }
    Canvas(modifier = modifier) {
        if (image != null) {
            val scale = maxOf(size.width / image.width, size.height / image.height)
            val srcW = (size.width / scale).toInt().coerceIn(1, image.width)
            val srcH = (size.height / scale).toInt().coerceIn(1, image.height)
            drawImage(
                image = image,
                srcOffset = IntOffset((image.width - srcW) / 2, (image.height - srcH) / 2),
                srcSize = IntSize(srcW, srcH),
                dstOffset = IntOffset(0, 0),
                dstSize = IntSize(size.width.toInt(), size.height.toInt()),
                filterQuality = FilterQuality.Low,
            )
            drawRect(Color(0x33000000))
        } else {
            drawRect(Color(0xFF2A2F3A))
        }

        if (data != null && style != null) {
            val thumbStyle = style.copy(
                templateId = template.id,
                scale = 0.82f,
                offsetX = 0f,
                offsetY = 0f,
            )
            val placement = WatermarkRenderer.placement(template, thumbStyle, data, size.width, size.height)
            drawIntoCanvas { canvas ->
                WatermarkRenderer.draw(canvas.nativeCanvas, template, data, thumbStyle, placement)
            }
        } else {
            drawIntoCanvas { canvas ->
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = android.graphics.Color.WHITE
                    textSize = size.minDimension * 0.16f
                    textAlign = Paint.Align.CENTER
                }
                canvas.nativeCanvas.drawText(template.name, size.width / 2f, size.height / 2f, paint)
            }
        }
    }
}

/** 给"无照片"空状态使用的水印预览：纯色底 + 当前模板。 */
@Composable
fun PreviewPlaceholder(
    template: Template?,
    data: WatermarkData?,
    style: WatermarkStyle?,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        drawRect(Color(0xFF1B2029))
        if (template != null && data != null && style != null) {
            val placement = WatermarkRenderer.placement(template, style, data, size.width, size.height)
            drawIntoCanvas { canvas ->
                WatermarkRenderer.draw(canvas.nativeCanvas, template, data, style, placement)
            }
        }
    }
}