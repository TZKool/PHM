package com.geostamp.watermark.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import com.geostamp.watermark.geo.Providers

/**
 * 设置页：手动选择逆地理服务与地图 Key。Key 保存在应用私有 DataStore，不写入照片、不上传。
 * 只调用选中的那一家，不做多源融合与自动回退；每行标明坐标系与免费配额。
 */
@Composable
fun SettingsDialog(
    state: EditorUiState,
    onDismiss: () -> Unit,
    onSaveKey: (String, String) -> Unit,
    onSelect: (String) -> Unit,
) {
    Dialog(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .background(Surface1, RoundedCornerShape(18.dp))
                .padding(18.dp)
                .heightIn(max = 560.dp),
        ) {
            Text("解析服务与 Key", color = TextMain, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            Text(
                "只调用你选中的这一家，不做多源融合、不做自动回退；地址准不准由你自己判断，这家不行就换一家。",
                color = TextDim, fontSize = 11.sp, modifier = Modifier.padding(top = 4.dp),
            )
            Spacer(Modifier.height(10.dp))
            Column(
                Modifier
                    .heightIn(max = 380.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Providers.ALL.forEach { info ->
                    ProviderRow(
                        id = info.id,
                        name = info.name,
                        coordSys = info.coordSys,
                        quota = info.quota,
                        note = info.note,
                        currentKey = state.keys[info.id].orEmpty(),
                        selected = state.selectedProvider == info.id,
                        requiresKey = info.requiresKey,
                        onSaveKey = { onSaveKey(info.id, it) },
                        onSelect = { onSelect(info.id) },
                    )
                }
                Text(
                    "隐私说明：照片与 EXIF 只在手机本地处理；仅经纬度会发送到上述逆地理服务。导出图会保留原片 EXIF。",
                    color = TextDim, fontSize = 10.sp, modifier = Modifier.padding(vertical = 6.dp),
                )
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = onDismiss) { Text("完成") }
            }
        }
    }
}

@Composable
private fun ProviderRow(
    id: String,
    name: String,
    coordSys: String,
    quota: String,
    note: String,
    currentKey: String,
    selected: Boolean,
    requiresKey: Boolean,
    onSaveKey: (String) -> Unit,
    onSelect: () -> Unit,
) {
    var draft by remember(id, currentKey) { mutableStateOf(currentKey) }
    var expanded by remember { mutableStateOf(false) }

    Column(
        Modifier
            .fillMaxWidth()
            .background(Surface2, RoundedCornerShape(12.dp))
            .padding(12.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier
                .fillMaxWidth()
                .clickable { onSelect() },
        ) {
            Column(Modifier.weight(1f)) {
                Text(name, color = TextMain, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                Text("$coordSys · $quota", color = TextDim, fontSize = 10.sp)
            }
            if (selected) {
                Text("使用中", color = Accent, fontSize = 10.sp, fontWeight = FontWeight.SemiBold)
            }
            RadioButton(selected = selected, onClick = onSelect, modifier = Modifier.padding(start = 6.dp))
        }
        Text(note, color = TextDim, fontSize = 10.sp, modifier = Modifier.padding(top = 2.dp))
        Spacer(Modifier.height(6.dp))
        if (!requiresKey) {
            Text("无需 Key", color = TextDim, fontSize = 10.sp)
        } else OutlinedTextField(
            value = draft,
            onValueChange = { draft = it },
            label = { Text(if (id == Providers.TIANDITU) "TK" else "Key", fontSize = 10.sp) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            textStyle = androidx.compose.ui.text.TextStyle(fontSize = 12.sp),
            trailingIcon = {
                TextButton(onClick = { onSaveKey(draft) }) {
                    Text("保存", fontSize = 11.sp)
                }
            },
        )
        TextButton(onClick = { expanded = !expanded }, contentPadding = androidx.compose.foundation.layout.PaddingValues(0.dp)) {
            Text(if (expanded) "收起申请指引" else "如何申请？", fontSize = 10.sp, color = AccentBlue)
        }
        if (expanded) {
            Text(
                when (id) {
                    Providers.AMAP -> "高德开放平台 → 控制台 → 应用管理 → 创建应用 → 添加 Web 服务 Key。"
                    Providers.TENCENT -> "腾讯位置服务 → 控制台 → 应用管理 → 创建应用 → 启用 WebService API。"
                    Providers.BAIDU -> "百度地图开放平台 → 控制台 → 应用管理 → 创建应用 → 勾选逆地理编码，Ak 类型选服务端。"
                    Providers.TIANDITU -> "天地图 → 控制台 → 创建应用 → 应用类型选「服务端」→ 勾选地理编码/逆地理编码。"
                    else -> "OSM 公共实例无需 Key，仅用于境外或兜底，请遵守 1 次/秒限速。"
                },
                color = TextDim, fontSize = 10.sp, modifier = Modifier.padding(bottom = 4.dp),
            )
        }
    }
}