package com.geostamp.watermark.data

import android.content.Context
import com.geostamp.watermark.model.Template
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json

/**
 * 模板仓库：assets/templates 目录下的 JSON 文件。
 * 新增水印样式不需要发版改代码，只要放一个 JSON（字段见 README 的模板规范）。
 */
class TemplateRepository(private val context: Context) {

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }
    private val order = listOf(
        "coords_panel", "classic_bottom", "time_strip", "card_top",
        "site_record", "coord_grid", "clean_light", "minimal_right",
    )

    @Volatile
    private var cached: List<Template>? = null

    suspend fun load(): List<Template> = withContext(Dispatchers.IO) {
        cached ?: run {
            val files = context.assets.list("templates").orEmpty().filter { it.endsWith(".json") }
            val parsed = files.mapNotNull { name ->
                runCatching {
                    context.assets.open("templates/$name").bufferedReader().use { it.readText() }
                        .let { json.decodeFromString<Template>(it) }
                }.getOrNull()
            }
            val sorted = parsed.sortedBy { t ->
                order.indexOf(t.id).let { if (it < 0) 99 else it }
            }
            sorted.ifEmpty { fallbackTemplates() }.also { cached = it }
        }
    }

    fun find(id: String): Template? = cached?.firstOrNull { it.id == id }

    /** 极端情况下 assets 丢失的兜底，保证编辑页不至于空白。 */
    private fun fallbackTemplates(): List<Template> = listOf(
        Template(
            id = "fallback", name = "基础经纬", category = "经纬地址",
            desc = "经纬度 + 地址 + 时间",
            elements = listOf(
                com.geostamp.watermark.model.Element(type = "text", field = "time", x = 0f, y = 0f, size = 110f, weight = 700),
                com.geostamp.watermark.model.Element(type = "text", field = "date", x = 0f, y = 120f, size = 40f),
                com.geostamp.watermark.model.Element(type = "text", field = "address", x = 0f, y = 180f, w = 860f, size = 36f, maxLines = 2),
                com.geostamp.watermark.model.Element(type = "text", field = "coords", x = 0f, y = 250f, size = 26f, mono = true),
            ),
        )
    )
}