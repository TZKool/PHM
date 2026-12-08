package com.geostamp.watermark.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddPhotoAlternate
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material.icons.filled.LocationOn
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.SaveAlt
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.WarningAmber
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.geostamp.watermark.geo.Providers
import com.geostamp.watermark.model.CoordFormat
import com.geostamp.watermark.model.CoordSystem
import com.geostamp.watermark.model.ContentItems
import com.geostamp.watermark.model.GeoState
import com.geostamp.watermark.model.Template
import com.geostamp.watermark.render.PhotoWatermarkCanvas
import com.geostamp.watermark.render.TemplateThumb
import com.geostamp.watermark.util.Formatters

@Composable
fun EditorRoute(vm: EditorViewModel = viewModel()) {
    val state by vm.state.collectAsStateWithLifecycle()
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) vm.loadPhoto(uri)
    }
    val snackbar = remember { SnackbarHostState() }
    var editingNote by remember { mutableStateOf(false) }
    var editingCoords by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }

    LaunchedEffect(state.message) {
        state.message?.let {
            snackbar.showSnackbar(it)
            vm.dismissMessage()
        }
    }

    EditorScreen(
        state = state,
        snackbar = snackbar,
        onPickPhoto = {
            picker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        },
        onSelectTemplate = vm::selectTemplate,
        onTransform = vm::onTransform,
        onStyle = vm::updateStyle,
        onPanel = vm::setPanel,
        onLongPressWatermark = { editingNote = true },
        onResolve = { vm.resolve() },
        onReset = vm::resetPosition,
        onExport = { vm.export(false) },
        onShare = { vm.export(true) },
        onSettings = { showSettings = true },
        onWeather = vm::setWeather,
        onManualCoords = { editingCoords = true },
    )

    if (editingNote) {
        NoteDialog(
            initial = state.style?.note.orEmpty(),
            onDismiss = { editingNote = false },
            onConfirm = { vm.setNote(it); editingNote = false },
        )
    }
    if (showSettings) {
        SettingsDialog(
            state = state,
            onDismiss = { showSettings = false },
            onSaveKey = { id, value -> vm.saveKey(id, value) },
            onSelect = { id -> vm.selectProvider(id) },
        )
    }
    if (editingCoords) {
        CoordDialog(
            onDismiss = { editingCoords = false },
            onConfirm = { lat, lng -> vm.manualLocation(lat, lng); editingCoords = false },
        )
    }
}

@Composable
private fun EditorScreen(
    state: EditorUiState,
    snackbar: SnackbarHostState,
    onPickPhoto: () -> Unit,
    onSelectTemplate: (String) -> Unit,
    onTransform: (Float, Float, Float) -> Unit,
    onStyle: ((com.geostamp.watermark.model.WatermarkStyle) -> com.geostamp.watermark.model.WatermarkStyle) -> Unit,
    onPanel: (EditorPanel) -> Unit,
    onLongPressWatermark: () -> Unit,
    onResolve: () -> Unit,
    onReset: () -> Unit,
    onExport: () -> Unit,
    onShare: () -> Unit,
    onSettings: () -> Unit,
    onWeather: (String, String) -> Unit,
    onManualCoords: () -> Unit,
) {
    val data = remember(state.meta, state.report, state.style, state.weather, state.temperature) {
        state.let { s ->
            s.meta?.let { meta ->
                s.style?.let { style ->
                    com.geostamp.watermark.model.WatermarkData(
                        meta = meta, place = s.report?.best, report = s.report,
                        style = style, weather = s.weather, temperature = s.temperature,
                    )
                }
            }
        }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar, modifier = Modifier.navigationBarsPadding()) },
        containerColor = Ink,
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            EditorTopBar(
                title = state.template?.name ?: "经纬水印",
                canExport = state.canExport,
                exporting = state.exporting,
                onPickPhoto = onPickPhoto,
                onExport = onExport,
                onShare = onShare,
                onSettings = onSettings,
            )
        },
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .navigationBarsPadding(),
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp)
                    .background(Color(0xFF05070A), RoundedCornerShape(18.dp)),
            ) {
                if (state.preview != null && state.template != null && data != null) {
                    PhotoWatermarkCanvas(
                        bitmap = state.preview,
                        template = state.template,
                        data = data,
                        style = state.style,
                        selected = state.selected,
                        onTransform = onTransform,
                        onLongPress = onLongPressWatermark,
                        modifier = Modifier.fillMaxSize(),
                    )
                    GeoBadge(
                        state = state,
                        modifier = Modifier
                            .align(Alignment.TopCenter)
                            .padding(top = 10.dp),
                    )
                    Text(
                        text = "拖动调整位置 · 双指缩放 · 长按改备注",
                        color = Color(0x99FFFFFF),
                        fontSize = 11.sp,
                        modifier = Modifier
                            .align(Alignment.BottomCenter)
                            .padding(bottom = 8.dp)
                            .background(Color(0x66000000), RoundedCornerShape(20.dp))
                            .padding(horizontal = 10.dp, vertical = 3.dp),
                    )
                } else if (state.loadingPhoto) {
                    Column(
                        modifier = Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        CircularProgressIndicator(color = Accent, strokeWidth = 2.dp)
                        Spacer(Modifier.height(12.dp))
                        Text("正在读取照片…", color = TextDim, fontSize = 13.sp)
                    }
                } else {
                    EmptyState(onPickPhoto = onPickPhoto, onManualCoords = onManualCoords)
                }
            }

            Spacer(Modifier.height(10.dp))
            PanelTabs(state.panel, onPanel)
            Box(Modifier.height(250.dp)) {
                when (state.panel) {
                    EditorPanel.TEMPLATE -> TemplatePanel(state, data, onSelectTemplate)
                    EditorPanel.STYLE -> StylePanel(state, onStyle, onReset)
                    EditorPanel.CONTENT -> ContentPanel(state, onStyle, onResolve, onWeather, onManualCoords, onLongPressWatermark)
                }
            }
        }
    }
}

@Composable
private fun EditorTopBar(
    title: String,
    canExport: Boolean,
    exporting: Boolean,
    onPickPhoto: () -> Unit,
    onExport: () -> Unit,
    onShare: () -> Unit,
    onSettings: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(Ink)
            .statusBarsPadding()
            .padding(horizontal = 12.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text("经纬水印", color = TextMain, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
            Text(title, color = TextDim, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        IconButton(onClick = onPickPhoto) {
            Icon(Icons.Filled.AddPhotoAlternate, contentDescription = "更换照片", tint = TextMain)
        }
        IconButton(onClick = onSettings) {
            Icon(Icons.Filled.Settings, contentDescription = "设置", tint = TextMain)
        }
        IconButton(onClick = onShare, enabled = canExport) {
            Icon(Icons.Filled.Share, contentDescription = "分享", tint = if (canExport) TextMain else TextDim)
        }
        Button(
            onClick = onExport,
            enabled = canExport,
            shape = RoundedCornerShape(10.dp),
            colors = ButtonDefaults.buttonColors(containerColor = Accent, contentColor = Color(0xFF201A00)),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 14.dp, vertical = 6.dp),
        ) {
            if (exporting) {
                CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp, color = Color(0xFF201A00))
            } else {
                Icon(Icons.Filled.SaveAlt, contentDescription = null, Modifier.size(16.dp))
                Spacer(Modifier.width(4.dp))
                Text("导出", fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun GeoBadge(state: EditorUiState, modifier: Modifier = Modifier) {
    val (icon, text, color) = when (state.geoState) {
        GeoState.LOADING -> Triple(null, "正在解析地址…", AccentBlue)
        GeoState.DONE -> Triple(Icons.Filled.LocationOn, state.geoMessage, Color(0xFF7BE29B))
        GeoState.NO_GPS -> Triple(Icons.Filled.WarningAmber, "无 GPS 信息 · 可手动补录", Accent)
        GeoState.ERROR -> Triple(Icons.Filled.WarningAmber, state.geoMessage, Color(0xFFFF9F9F))
        GeoState.IDLE -> Triple(null, state.geoMessage, TextDim)
    }
    Row(
        modifier = modifier
            .background(Color(0xCC0B0E13), RoundedCornerShape(20.dp))
            .padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon == null) {
            CircularProgressIndicator(Modifier.size(12.dp), strokeWidth = 1.5.dp, color = color)
        } else {
            Icon(icon, contentDescription = null, tint = color, modifier = Modifier.size(14.dp))
        }
        Spacer(Modifier.width(6.dp))
        Text(text, color = color, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun EmptyState(onPickPhoto: () -> Unit, onManualCoords: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Box(
            modifier = Modifier
                .size(74.dp)
                .background(Color(0xFF161C26), RoundedCornerShape(22.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Filled.AddPhotoAlternate, contentDescription = null, tint = Accent, modifier = Modifier.size(34.dp))
        }
        Spacer(Modifier.height(16.dp))
        Text("导入照片，自动生成经纬度水印", color = TextMain, fontSize = 15.sp, fontWeight = FontWeight.Medium)
        Spacer(Modifier.height(6.dp))
        Text(
            "读取照片 EXIF 中的 GPS 与拍摄时间，\n多源逆地理解析后写入地址，全程本地处理。",
            color = TextDim, fontSize = 12.sp,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
        )
        Spacer(Modifier.height(18.dp))
        Button(onClick = onPickPhoto, shape = RoundedCornerShape(12.dp)) {
            Icon(Icons.Filled.AddPhotoAlternate, contentDescription = null, modifier = Modifier.size(16.dp))
            Spacer(Modifier.width(6.dp))
            Text("从相册选择")
        }
        Spacer(Modifier.height(6.dp))
        TextButton(onClick = onManualCoords) {
            Text("没有 GPS？手动输入坐标", color = AccentBlue, fontSize = 12.sp)
        }
    }
}

@Composable
private fun PanelTabs(panel: EditorPanel, onPanel: (EditorPanel) -> Unit) {
    val tabs = listOf(
        EditorPanel.TEMPLATE to "模板",
        EditorPanel.STYLE to "样式",
        EditorPanel.CONTENT to "内容",
    )
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        tabs.forEach { (id, label) ->
            val active = id == panel
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(34.dp)
                    .background(if (active) Surface2 else Color.Transparent, RoundedCornerShape(10.dp))
                    .clickable { onPanel(id) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    color = if (active) Accent else TextDim,
                    fontSize = 13.sp,
                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Normal,
                )
            }
        }
    }
}

@Composable
private fun TemplatePanel(
    state: EditorUiState,
    data: com.geostamp.watermark.model.WatermarkData?,
    onSelect: (String) -> Unit,
) {
    val grouped = remember(state.templates) { state.templates.groupBy { it.category } }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 8.dp),
    ) {
        grouped.forEach { (category, templates) ->
            Text(category, color = TextDim, fontSize = 10.sp, modifier = Modifier.padding(bottom = 6.dp, top = 2.dp))
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(templates, key = { it.id }) { template ->
                    TemplateItem(
                        template = template,
                        selected = template.id == state.template?.id,
                        data = data,
                        style = state.style,
                        bitmap = state.preview,
                        onClick = { onSelect(template.id) },
                    )
                }
            }
            Spacer(Modifier.height(8.dp))
        }
    }
}

@Composable
private fun TemplateItem(
    template: Template,
    selected: Boolean,
    data: com.geostamp.watermark.model.WatermarkData?,
    style: com.geostamp.watermark.model.WatermarkStyle?,
    bitmap: android.graphics.Bitmap?,
    onClick: () -> Unit,
) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Box(
            modifier = Modifier
                .size(width = 74.dp, height = 104.dp)
                .then(
                    if (selected) Modifier.border(2.dp, Accent, RoundedCornerShape(10.dp))
                    else Modifier.border(1.dp, Color(0xFF2A323F), RoundedCornerShape(10.dp))
                )
                .clickable(onClick = onClick)
                .padding(2.dp),
        ) {
            TemplateThumb(
                bitmap = bitmap,
                template = template,
                data = data,
                style = style,
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color(0xFF1B2029), RoundedCornerShape(8.dp)),
            )
            if (selected) {
                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(3.dp)
                        .size(14.dp)
                        .background(Accent, RoundedCornerShape(7.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(Icons.Filled.Check, null, tint = Color(0xFF201A00), modifier = Modifier.size(9.dp))
                }
            }
        }
        Spacer(Modifier.height(4.dp))
        Text(template.name, color = if (selected) TextMain else TextDim, fontSize = 10.sp, maxLines = 1)
    }
}

@Composable
private fun StylePanel(
    state: EditorUiState,
    onStyle: ((com.geostamp.watermark.model.WatermarkStyle) -> com.geostamp.watermark.model.WatermarkStyle) -> Unit,
    onReset: () -> Unit,
) {
    val style = state.style ?: return
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 6.dp),
    ) {
        SliderRow("大小", String.format(java.util.Locale.US, "%.0f%%", style.scale * 100)) {
            Slider(
                value = style.scale, onValueChange = { v -> onStyle { it.copy(scale = v) } },
                valueRange = 0.45f..2.2f,
            )
        }
        SliderRow("不透明度", String.format(java.util.Locale.US, "%.0f%%", style.opacity * 100)) {
            Slider(
                value = style.opacity, onValueChange = { v -> onStyle { it.copy(opacity = v) } },
                valueRange = 0.2f..1f,
            )
        }
        SliderRow("字号", String.format(java.util.Locale.US, "%.0f%%", style.fontScale * 100)) {
            Slider(
                value = style.fontScale, onValueChange = { v -> onStyle { it.copy(fontScale = v) } },
                valueRange = 0.7f..1.6f,
            )
        }
        Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SegChip("十进制", style.coordFormat == CoordFormat.DECIMAL) { onStyle { it.copy(coordFormat = CoordFormat.DECIMAL) } }
            SegChip("度分秒", style.coordFormat == CoordFormat.DMS) { onStyle { it.copy(coordFormat = CoordFormat.DMS) } }
            Spacer(Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("秒", color = TextDim, fontSize = 12.sp)
                Spacer(Modifier.width(4.dp))
                Switch(checked = style.showSeconds, onCheckedChange = { v -> onStyle { it.copy(showSeconds = v) } })
            }
        }
        Spacer(Modifier.height(10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = onReset, modifier = Modifier.weight(1f)) {
                Icon(Icons.Filled.Refresh, null, Modifier.size(14.dp))
                Spacer(Modifier.width(4.dp))
                Text("复位位置", fontSize = 12.sp)
            }
            OutlinedButton(
                onClick = { onStyle { it.copy(scale = 1f, offsetX = 0f, offsetY = 0f, fontScale = 1f, opacity = 1f) } },
                modifier = Modifier.weight(1f),
            ) {
                Icon(Icons.Filled.ExpandMore, null, Modifier.size(14.dp))
                Spacer(Modifier.width(4.dp))
                Text("恢复默认", fontSize = 12.sp)
            }
        }
        Text(
            "提示：拖动画面移动水印，双指缩放整体大小；黄色虚线框为水印边界。",
            color = TextDim, fontSize = 10.sp, modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun SliderRow(label: String, value: String, content: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = TextDim, fontSize = 12.sp, modifier = Modifier.width(52.dp))
        Box(Modifier.weight(1f)) { content() }
        Text(value, color = TextMain, fontSize = 11.sp, modifier = Modifier.width(44.dp))
    }
}

@Composable
private fun SegChip(label: String, selected: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .background(if (selected) Accent.copy(alpha = 0.16f) else Color(0xFF1D2430), RoundedCornerShape(8.dp))
            .border(1.dp, if (selected) Accent else Color(0xFF2A323F), RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 5.dp),
    ) {
        Text(label, color = if (selected) Accent else TextDim, fontSize = 11.sp)
    }
}

@Composable
private fun ContentPanel(
    state: EditorUiState,
    onStyle: ((com.geostamp.watermark.model.WatermarkStyle) -> com.geostamp.watermark.model.WatermarkStyle) -> Unit,
    onResolve: () -> Unit,
    onWeather: (String, String) -> Unit,
    onManualCoords: () -> Unit,
    onEditNote: () -> Unit,
) {
    var title by remember(state.style?.title) { mutableStateOf(state.style?.title.orEmpty()) }
    var weather by remember(state.weather) { mutableStateOf(state.weather) }
    var temp by remember(state.temperature) { mutableStateOf(state.temperature) }
    var customDraft by remember { mutableStateOf("") }
    val style = state.style ?: return

    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 16.dp, vertical = 4.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = title, onValueChange = { title = it; onStyle { s -> s.copy(title = it) } },
                label = { Text("项目/标题（红色标签）", fontSize = 11.sp) },
                singleLine = true, modifier = Modifier.weight(1f),
                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 13.sp),
            )
        }
        Spacer(Modifier.height(10.dp))
        Text("坐标系", color = TextMain, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(6.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CoordSystem.entries.forEach { sys ->
                FilterChip(
                    selected = style.coordSystem == sys,
                    onClick = {
                        onStyle { s ->
                            s.copy(
                                coordSystem = sys,
                                hiddenKeys = s.hiddenKeys - "coordSys" - "latitude" - "longitude",
                            )
                        }
                    },
                    label = { Text(sys.label, fontSize = 11.sp) },
                )
            }
        }
        Text(style.coordSystem.note, color = TextDim, fontSize = 10.sp)
        Text("只改变水印显示值，导出 EXIF 仍写 WGS84。", color = TextDim, fontSize = 10.sp)
        Spacer(Modifier.height(12.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("显示哪些信息", color = TextMain, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.weight(1f))
            Text("已选 ${ContentItems.all.count { it.id !in style.hiddenKeys }} 项", color = TextDim, fontSize = 10.sp)
        }
        Spacer(Modifier.height(4.dp))
        ContentItems.all.forEach { item ->
            val checked = item.id !in style.hiddenKeys
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable {
                        onStyle { s ->
                            s.copy(hiddenKeys = if (item.id in s.hiddenKeys) s.hiddenKeys - item.id else s.hiddenKeys + item.id)
                        }
                    }
                    .padding(vertical = 2.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(checked = checked, onCheckedChange = null, modifier = Modifier.size(20.dp))
                Column(Modifier.padding(start = 6.dp)) {
                    Text(item.title, color = TextMain, fontSize = 12.sp)
                    Text(item.subtitle, color = TextDim, fontSize = 9.sp)
                }
            }
        }
        TextButton(
            onClick = {
                val allOn = ContentItems.all.all { it.id !in style.hiddenKeys }
                onStyle { s ->
                    s.copy(hiddenKeys = if (allOn) ContentItems.all.map { it.id }.toSet() else emptySet())
                }
            },
            contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp),
        ) {
            Text(
                if (ContentItems.all.all { it.id !in style.hiddenKeys }) "全不选" else "全选",
                color = AccentBlue, fontSize = 11.sp,
            )
        }
        Spacer(Modifier.height(12.dp))
        Text("自定义行", color = TextMain, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        Spacer(Modifier.height(4.dp))
        style.customLines.forEachIndexed { idx, line ->
            Row(
                Modifier.fillMaxWidth().padding(vertical = 2.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(line, color = TextMain, fontSize = 13.sp, modifier = Modifier.weight(1f))
                Text(
                    "删除", color = TextDim, fontSize = 12.sp,
                    modifier = Modifier.clickable {
                        onStyle { s -> s.copy(customLines = s.customLines.filterIndexed { i, _ -> i != idx }) }
                    },
                )
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = customDraft, onValueChange = { customDraft = it },
                label = { Text("例如：项目名称 / 巡检人", fontSize = 11.sp) },
                singleLine = true, modifier = Modifier.weight(1f),
                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 13.sp),
            )
            Text(
                "添加", color = Accent, fontSize = 13.sp, fontWeight = FontWeight.Medium,
                modifier = Modifier.clickable {
                    val t = customDraft.trim()
                    if (t.isNotEmpty()) {
                        onStyle { s -> s.copy(customLines = s.customLines + t) }
                        customDraft = ""
                    }
                },
            )
        }
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = weather, onValueChange = { weather = it; onWeather(it, temp) },
                label = { Text("天气", fontSize = 11.sp) },
                singleLine = true, modifier = Modifier.weight(1f),
                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 13.sp),
            )
            OutlinedTextField(
                value = temp, onValueChange = { temp = it; onWeather(weather, it) },
                label = { Text("气温℃", fontSize = 11.sp) },
                singleLine = true, modifier = Modifier.width(100.dp),
                textStyle = androidx.compose.ui.text.TextStyle(fontSize = 13.sp),
            )
        }
        Spacer(Modifier.height(8.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = onEditNote, modifier = Modifier.weight(1f)) {
                Text(if (style.note.isBlank()) "添加备注" else "编辑备注", fontSize = 12.sp)
            }
            OutlinedButton(onClick = onResolve, modifier = Modifier.weight(1f)) {
                Icon(Icons.Filled.Refresh, null, Modifier.size(14.dp))
                Spacer(Modifier.width(4.dp))
                Text("重新解析", fontSize = 12.sp)
            }
        }
        Spacer(Modifier.height(8.dp))
        GeoDetailCard(state, onManualCoords)
    }
}

@Composable
private fun GeoDetailCard(state: EditorUiState, onManualCoords: () -> Unit) {
    val meta = state.meta
    Column(
        Modifier
            .fillMaxWidth()
            .background(Surface1, RoundedCornerShape(12.dp))
            .padding(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("定位与地址", color = TextMain, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.weight(1f))
            Text(state.geoMessage, color = TextDim, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.height(6.dp))
        if (meta != null && meta.hasGps) {
            Text(
                "纬度 ${Formatters.decimal(meta.lat)}  经度 ${Formatters.decimal(meta.lng)}",
                color = TextDim, fontSize = 11.sp,
            )
        } else {
            Text("照片无 GPS 坐标", color = TextDim, fontSize = 11.sp)
        }
        val merged = state.report?.mergedAddress
        if (!merged.isNullOrBlank()) {
            Text(merged, color = TextMain, fontSize = 12.sp, modifier = Modifier.padding(top = 3.dp))
        }
        Spacer(Modifier.height(6.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            TextButton(onClick = onManualCoords, contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) {
                Text("手动输入坐标", color = AccentBlue, fontSize = 11.sp)
            }
            if (state.report?.hasResult == true) {
                Text("来源：${state.report?.best?.providerName}", color = TextDim, fontSize = 10.sp,
                    modifier = Modifier.align(Alignment.CenterVertically))
            }
        }
    }
}

@Composable
private fun NoteDialog(initial: String, onDismiss: () -> Unit, onConfirm: (String) -> Unit) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("水印备注", fontSize = 16.sp) },
        text = {
            OutlinedTextField(
                value = text, onValueChange = { if (it.length <= 60) text = it },
                label = { Text("例如：3 号楼钢筋验收") },
                supportingText = { Text("${text.length}/60", fontSize = 10.sp) },
            )
        },
        confirmButton = { TextButton(onClick = { onConfirm(text) }) { Text("确定") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}

@Composable
private fun CoordDialog(onDismiss: () -> Unit, onConfirm: (Double, Double) -> Unit) {
    var lat by remember { mutableStateOf("") }
    var lng by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("手动输入坐标", fontSize = 16.sp) },
        text = {
            Column {
                Text("WGS84 十进制度，例如 46.272395 / 124.860416", color = TextDim, fontSize = 11.sp)
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(value = lat, onValueChange = { lat = it }, label = { Text("纬度") }, singleLine = true)
                Spacer(Modifier.height(6.dp))
                OutlinedTextField(value = lng, onValueChange = { lng = it }, label = { Text("经度") }, singleLine = true)
            }
        },
        confirmButton = {
            TextButton(onClick = {
                val la = lat.toDoubleOrNull()
                val ln = lng.toDoubleOrNull()
                if (la != null && ln != null && la in -90.0..90.0 && ln in -180.0..180.0) onConfirm(la, ln)
            }) { Text("确定") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } },
    )
}