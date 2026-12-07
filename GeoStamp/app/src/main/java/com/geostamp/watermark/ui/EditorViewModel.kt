package com.geostamp.watermark.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.geostamp.watermark.data.SettingsStore
import com.geostamp.watermark.data.TemplateRepository
import com.geostamp.watermark.exif.ExifReader
import com.geostamp.watermark.exif.PhotoLoader
import com.geostamp.watermark.export.Exporter
import com.geostamp.watermark.geo.GeoResolver
import com.geostamp.watermark.geo.WeatherService
import com.geostamp.watermark.geo.defaultHttpClient
import com.geostamp.watermark.model.CoordFormat
import com.geostamp.watermark.model.CoordSystem
import com.geostamp.watermark.model.GeoReport
import com.geostamp.watermark.model.GeoState
import com.geostamp.watermark.model.PhotoMeta
import com.geostamp.watermark.model.Template
import com.geostamp.watermark.model.WatermarkData
import com.geostamp.watermark.model.WatermarkStyle
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

enum class EditorPanel { TEMPLATE, STYLE, CONTENT }

data class EditorUiState(
    val templates: List<Template> = emptyList(),
    val template: Template? = null,
    val style: WatermarkStyle? = null,
    val photoUri: Uri? = null,
    val preview: android.graphics.Bitmap? = null,
    val meta: PhotoMeta? = null,
    val report: GeoReport? = null,
    val geoState: GeoState = GeoState.IDLE,
    val geoMessage: String = "导入照片后自动解析地址",
    val loadingPhoto: Boolean = false,
    val exporting: Boolean = false,
    val panel: EditorPanel = EditorPanel.TEMPLATE,
    val selected: Boolean = true,
    val weather: String = "",
    val temperature: String = "",
    val message: String? = null,
    val lastExport: Uri? = null,
    val showSettings: Boolean = false,
    val providers: List<com.geostamp.watermark.geo.ProviderInfo> = com.geostamp.watermark.geo.Providers.ALL,
    val keys: Map<String, String> = emptyMap(),
    val selectedProvider: String = com.geostamp.watermark.geo.Providers.AMAP,
) {
    val ready: Boolean get() = template != null && style != null && meta != null
    val canExport: Boolean get() = ready && photoUri != null && !exporting
}

class EditorViewModel(app: Application) : AndroidViewModel(app) {

    private val repo = TemplateRepository(app)
    private val settings = SettingsStore(app)
    private val exif = ExifReader(app)
    private val resolver = GeoResolver(settings, defaultHttpClient())

    private val _state = MutableStateFlow(EditorUiState())
    val state: StateFlow<EditorUiState> = _state.asStateFlow()

    init {
        viewModelScope.launch {
            val templates = repo.load()
            val snapshot = settings.snapshot()
            val initial = templates.firstOrNull { it.id == snapshot.lastTemplateId }
                ?: templates.firstOrNull { it.id == "coords_panel" }
                ?: templates.firstOrNull()
            _state.update {
                it.copy(
                    templates = templates,
                    template = initial,
                    style = initial?.let { t -> WatermarkStyle(templateId = t.id) },
                    weather = snapshot.weather,
                    temperature = snapshot.temperature,
                    keys = snapshot.keys,
                    selectedProvider = snapshot.selectedProvider,
                )
            }
        }
    }

    fun loadPhoto(uri: Uri) {
        viewModelScope.launch {
            _state.update { it.copy(loadingPhoto = true, photoUri = uri, message = null, lastExport = null) }
            val preview = runCatching { PhotoLoader.preview(getApplication<Application>(), uri, 1080) }.getOrNull()
            val meta = runCatching { exif.read(uri) }.getOrNull()
            if (preview == null || meta == null) {
                _state.update { it.copy(loadingPhoto = false, message = "这张照片读取失败，换一张试试") }
                return@launch
            }
            _state.update {
                it.copy(
                    loadingPhoto = false,
                    preview = preview,
                    meta = meta,
                    geoState = if (meta.hasGps) GeoState.LOADING else GeoState.NO_GPS,
                    geoMessage = if (meta.hasGps) "正在根据 GPS 解析地址…" else "这张照片没有 GPS 信息",
                    report = null,
                )
            }
            if (meta.hasGps) resolveInternal(meta, force = true)
        }
    }

    fun selectTemplate(id: String) {
        val template = _state.value.templates.firstOrNull { it.id == id } ?: return
        _state.update { current ->
            current.copy(
                template = template,
                style = (current.style ?: WatermarkStyle(id)).copy(
                    templateId = id, scale = 1f, offsetX = 0f, offsetY = 0f,
                ),
                selected = true,
            )
        }
        viewModelScope.launch { settings.setLastTemplate(id) }
    }

    fun updateStyle(block: (WatermarkStyle) -> WatermarkStyle) {
        _state.update { current ->
            val style = current.style ?: return@update current
            current.copy(style = block(style))
        }
    }

    fun onTransform(dx: Float, dy: Float, zoom: Float) {
        updateStyle { s ->
            s.copy(
                scale = (s.scale * zoom).coerceIn(0.45f, 2.2f),
                offsetX = (s.offsetX + dx).coerceIn(-0.45f, 0.45f),
                offsetY = (s.offsetY + dy).coerceIn(-0.45f, 0.45f),
            )
        }
    }

    fun resetPosition() = updateStyle { it.copy(offsetX = 0f, offsetY = 0f, scale = 1f) }

    fun setNote(value: String) = updateStyle { it.copy(note = value) }
    fun setTitle(value: String) = updateStyle { it.copy(title = value) }
    fun setCoordFormat(format: CoordFormat) = updateStyle { it.copy(coordFormat = format) }
    fun setCoordSystem(system: CoordSystem) {
        if (_state.value.style?.coordSystem == system) return
        updateStyle { it.copy(coordSystem = system) }
        val meta = _state.value.meta
        if (meta != null && meta.hasGps) {
            _state.update { it.copy(geoMessage = "已切换到 ${system.label}，正在重新解析…") }
            viewModelScope.launch { resolveInternal(meta, force = true) }
        }
    }
    fun setDecimalDigits(n: Int) = updateStyle { it.copy(decimalDigits = n.coerceIn(1, 8)) }

    fun setShowSeconds(value: Boolean) = updateStyle { it.copy(showSeconds = value) }
    fun setOpacity(value: Float) = updateStyle { it.copy(opacity = value.coerceIn(0.2f, 1f)) }
    fun setFontScale(value: Float) = updateStyle { it.copy(fontScale = value.coerceIn(0.7f, 1.6f)) }

    fun setPanel(panel: EditorPanel) = _state.update { it.copy(panel = panel) }
    fun toggleSelected() = _state.update { it.copy(selected = !it.selected) }
    fun dismissMessage() = _state.update { it.copy(message = null, lastExport = null) }

    fun setWeather(weather: String, temperature: String) {
        _state.update { it.copy(weather = weather, temperature = temperature) }
        viewModelScope.launch { settings.setWeather(weather, temperature) }
    }

    fun resolve(force: Boolean = true) {
        val meta = _state.value.meta ?: return
        if (!meta.hasGps) {
            _state.update { it.copy(geoState = GeoState.NO_GPS, geoMessage = "这张照片没有 GPS 信息，可手动输入坐标") }
            return
        }
        viewModelScope.launch { resolveInternal(meta, force) }
    }

    /** 按经纬度联网取天气；有手填值时不动。 */
    private suspend fun refreshWeather(meta: PhotoMeta) {
        val snap = settings.snapshot()
        if (!snap.autoWeather) return
        if (snap.weather.isNotBlank() && !snap.weatherIsAuto) return
        val report = WeatherService.fetch(meta.lat, meta.lng) ?: return
        val temp = kotlin.math.round(report.temperature).toInt().toString()
        settings.applyAutoWeather(report.condition, temp)
        _state.update { it.copy(weather = report.condition, temperature = temp) }
    }

    private suspend fun resolveInternal(meta: PhotoMeta, force: Boolean) {
        val provName = com.geostamp.watermark.geo.Providers.info(_state.value.selectedProvider)?.name ?: "地图服务"
        _state.update { it.copy(geoState = GeoState.LOADING, geoMessage = "正在通过 $provName 解析地址…") }
        val report = runCatching { resolver.resolve(meta.lat, meta.lng, force) }.getOrNull()
        if (report == null || !report.hasResult) {
            _state.update {
                it.copy(
                    geoState = GeoState.ERROR,
                    geoMessage = report?.sourceLabel ?: "解析失败，请检查网络或 Key",
                    report = report,
                )
            }
            return
        }
        _state.update {
            it.copy(
                geoState = GeoState.DONE,
                report = report,
                geoMessage = "${report.precisionLabel} · ${report.sourceLabel}",
            )
        }
        refreshWeather(meta)
    }

    fun manualLocation(lat: Double, lng: Double) {
        val current = _state.value.meta ?: PhotoMeta()
        val meta = current.copy(
            latitude = lat, longitude = lng, hasGps = true, gpsFromNeighbor = false,
        )
        _state.update { it.copy(meta = meta) }
        viewModelScope.launch { resolveInternal(meta, force = true) }
    }

    fun refreshSettings() {
        viewModelScope.launch {
            val snapshot = settings.snapshot()
            _state.update { it.copy(keys = snapshot.keys, selectedProvider = snapshot.selectedProvider) }
        }
    }

    fun saveKey(providerId: String, value: String) {
        viewModelScope.launch {
            settings.setKey(providerId, value)
            refreshSettings()
        }
    }

    /** 手动切换解析服务：立即用选中的那一家重新解析，不做自动回退。 */
    fun selectProvider(id: String) {
        if (_state.value.selectedProvider == id) return
        viewModelScope.launch {
            settings.setProvider(id)
            _state.update { it.copy(selectedProvider = id) }
            val meta = _state.value.meta
            if (meta != null && meta.hasGps) {
                resolveInternal(meta, force = true)
            } else {
                _state.update { it.copy(geoMessage = "已切换到 ${com.geostamp.watermark.geo.Providers.info(id)?.name ?: id}") }
            }
        }
    }

    /** 生成当前水印数据，UI 与导出共用。 */
    fun watermarkData(state: EditorUiState = _state.value): WatermarkData? {
        val meta = state.meta ?: return null
        val style = state.style ?: return null
        return WatermarkData(
            meta = meta,
            place = state.report?.best,
            report = state.report,
            style = style,
            weather = state.weather,
            temperature = state.temperature,
        )
    }

    fun export(share: Boolean) {
        val current = _state.value
        val uri = current.photoUri ?: return
        val template = current.template ?: return
        val style = current.style ?: return
        val meta = current.meta ?: return
        if (current.exporting) return
        val data = watermarkData(current) ?: return
        viewModelScope.launch {
            _state.update { it.copy(exporting = true) }
            val full = runCatching { PhotoLoader.full(getApplication<Application>(), uri) }.getOrNull()
            if (full == null) {
                _state.update { it.copy(exporting = false, message = "原图读取失败，无法导出") }
                return@launch
            }
            val name = "GeoStamp_" + SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date()) + ".jpg"
            val out = Exporter.render(full, template, data, style)
            val saved = Exporter.save(getApplication<Application>(), out, name, uri, meta)
            if (out !== full) out.recycle()
            full.recycle()
            _state.update {
                it.copy(
                    exporting = false,
                    lastExport = saved,
                    message = if (saved != null) "已保存到相册 · Pictures/GeoStamp" else "保存失败，请检查存储权限",
                )
            }
            if (saved != null && share) {
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/jpeg"
                    putExtra(Intent.EXTRA_STREAM, saved)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                runCatching {
                    getApplication<Application>().startActivity(
                        Intent.createChooser(intent, "分享水印照片").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }
            }
        }
    }
}