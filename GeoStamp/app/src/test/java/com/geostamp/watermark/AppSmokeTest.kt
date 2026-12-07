package com.geostamp.watermark

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.test.core.app.ApplicationProvider
import android.graphics.Color
import android.net.Uri
import androidx.exifinterface.media.ExifInterface
import com.geostamp.watermark.data.TemplateRepository
import com.geostamp.watermark.exif.ExifReader
import com.geostamp.watermark.exif.PhotoLoader
import com.geostamp.watermark.geo.Coordinate
import com.geostamp.watermark.model.PhotoMeta
import com.geostamp.watermark.model.WatermarkData
import com.geostamp.watermark.model.WatermarkStyle
import com.geostamp.watermark.render.WatermarkRenderer
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sqrt

/**
 * 构建后冒烟测试：
 * 1. 启动 Activity，确认首页不崩且关键文案可见；
 * 2. 真实解析 assets 里的 8 套模板；
 * 3. 把每套模板画到 1080×1920 画布上，确认真的有像素被绘制；
 * 4. 校验 WGS84 → GCJ-02 偏移量在合理范围（说明纠偏逻辑生效）。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w411dp-h891dp-xhdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class AppSmokeTest {

    @get:Rule
    val composeRule = createAndroidComposeRule<MainActivity>()

    @Test
    fun appLaunchesWithoutCrash() {
        composeRule.waitForIdle()
        composeRule.onNodeWithText("导入照片，自动生成经纬度水印").assertExists()
    }

    @Test
    fun templatesParseAndRenderRealPixels() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val templates = TemplateRepository(context).load()
        assertEquals("assets 里应有 8 套模板", 8, templates.size)
        assertEquals(
            listOf("coords_panel", "classic_bottom", "time_strip", "card_top", "site_record", "coord_grid", "clean_light", "minimal_right"),
            templates.map { it.id },
        )

        val meta = PhotoMeta(
            latitude = 39.9087, longitude = 116.3975, hasGps = true,
            takenAt = 1765000000000L, model = "Pixel 8 Pro", width = 1440, height = 1920,
        )

        templates.forEach { template ->
            val style = WatermarkStyle(templateId = template.id)
            val data = WatermarkData(meta, null, null, style, weather = "晴", temperature = "11℃")
            val bitmap = Bitmap.createBitmap(1080, 1920, Bitmap.Config.ARGB_8888)
            val placement = WatermarkRenderer.placement(template, style, 1080f, 1920f)
            WatermarkRenderer.draw(Canvas(bitmap), template, data, style, placement)

            var painted = 0
            var y = 0
            while (y < 1920) {
                var x = 0
                while (x < 1080) {
                    if (bitmap.getPixel(x, y) != 0) painted++
                    x += 6
                }
                y += 6
            }
            assertTrue("${template.id} 渲染后画面为空，模板可能解析失败", painted > 100)
        }
    }

    @Test
    fun readsExifAndDecodesRealPhoto() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<Context>()

        // 造一张 1200×1600 的 JPEG，并写入与相机一致的 EXIF GPS / 时间 / 机型
        val file = java.io.File(context.cacheDir, "shot.jpg")
        val bmp = Bitmap.createBitmap(1200, 1600, Bitmap.Config.ARGB_8888)
        Canvas(bmp).drawColor(Color.rgb(30, 40, 50))
        java.io.FileOutputStream(file).use { bmp.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        val exif = ExifInterface(file.absolutePath)
        exif.setAttribute(ExifInterface.TAG_GPS_LATITUDE, "39/1,54/1,31.32/1")
        exif.setAttribute(ExifInterface.TAG_GPS_LATITUDE_REF, "N")
        exif.setAttribute(ExifInterface.TAG_GPS_LONGITUDE, "116/1,23/1,51.0/1")
        exif.setAttribute(ExifInterface.TAG_GPS_LONGITUDE_REF, "E")
        exif.setAttribute(ExifInterface.TAG_DATETIME_ORIGINAL, "2026:12:07 09:13:24")
        exif.setAttribute(ExifInterface.TAG_MODEL, "Pixel 8 Pro")
        exif.saveAttributes()

        val uri = Uri.fromFile(file)
        val meta = ExifReader(context).read(uri)
        assertTrue("应识别到 GPS", meta.hasGps)
        assertTrue("纬度解析错误：${meta.lat}", abs(meta.lat - 39.9087) < 0.001)
        assertTrue("经度解析错误：${meta.lng}", abs(meta.lng - 116.3975) < 0.001)
        assertEquals("Pixel 8 Pro", meta.model)
        assertTrue("拍摄时间未解析", (meta.takenAt ?: 0L) > 0L)

        val preview = PhotoLoader.preview(context, uri, 1080)
        assertTrue("照片解码失败", preview != null)
        // 预览按 2 的幂降采样，长边不小于 1080、最多 2 倍，兼顾清晰度与内存
        assertTrue("预览图尺寸异常：${preview!!.width}x${preview.height}", maxOf(preview.width, preview.height) in 1080..2160)

        val template = TemplateRepository(context).load().first { it.id == "coords_panel" }
        val style = WatermarkStyle(templateId = template.id)
        val data = WatermarkData(meta, null, null, style)
        val canvasBitmap = preview.copy(Bitmap.Config.ARGB_8888, true)
        WatermarkRenderer.draw(
            Canvas(canvasBitmap), template, data, style,
            WatermarkRenderer.placement(template, style, canvasBitmap.width.toFloat(), canvasBitmap.height.toFloat()),
        )
        val base = canvasBitmap.getPixel(2, 2)
        var painted = 0
        for (y in 0 until canvasBitmap.height step 5) for (x in 0 until canvasBitmap.width step 5) {
            if (canvasBitmap.getPixel(x, y) != base) painted++
        }
        assertTrue("水印没有画到照片上", painted > 100)
    }

    @Test
    fun coordinateOffsetIsInReasonableRange() {
        val lat = 39.9087
        val lng = 116.3975
        val (gLat, gLng) = Coordinate.wgs84ToGcj02(lat, lng)
        val meters = distanceMeters(lat, lng, gLat, gLng)
        // 北京地区 WGS84 → GCJ-02 通常在 300~700 米，过小说明没纠偏，过大说明公式写错
        assertTrue("GCJ-02 偏移异常：$meters m", meters in 100.0..900.0)

        val (bLat, bLng) = Coordinate.gcj02ToBd09(gLat, gLng)
        val bdMeters = distanceMeters(lat, lng, bLat, bLng)
        assertTrue("BD-09 偏移异常：$bdMeters m", bdMeters in 100.0..1500.0)

        // 境外坐标不做纠偏
        val (oLat, oLng) = Coordinate.wgs84ToGcj02(48.8566, 2.3522)
        assertTrue(abs(oLat - 48.8566) < 1e-9 && abs(oLng - 2.3522) < 1e-9)
    }

    private fun distanceMeters(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
        val r = 6371000.0
        val dLat = Math.toRadians(lat2 - lat1)
        val dLng = Math.toRadians(lng2 - lng1)
        val a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
            cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2)
        return 2 * r * Math.atan2(sqrt(a), sqrt(1 - a))
    }
}