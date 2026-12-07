# GeoStamp Android 工程

Kotlin 2.0 + Jetpack Compose（Material 3）实现的照片水印 App。

## 目录

```
app/src/main/
├─ AndroidManifest.xml
├─ assets/templates/          8 套水印模板 JSON
├─ java/com/geostamp/watermark/
│  ├─ MainActivity.kt
│  ├─ model/    Models.kt（模板/样式/元信息）、WatermarkData.kt（字段解析）
│  ├─ exif/     ExifReader.kt、PhotoLoader.kt
│  ├─ geo/      Coordinate.kt（坐标转换）、GeoProviders.kt（5 家客户端）、GeoResolver.kt（并发/评分/缓存）
│  ├─ render/   WatermarkRenderer.kt（唯一绘制入口）、WatermarkCanvas.kt（预览/缩略图）
│  ├─ ui/       EditorScreen.kt、EditorViewModel.kt、SettingsDialog.kt、Theme.kt
│  ├─ export/   Exporter.kt（原图重绘/写相册/EXIF 回写）
│  └─ data/     TemplateRepository.kt、SettingsStore.kt
└─ res/
```

## 关键实现

- **WYSIWYG**：`WatermarkRenderer.draw()` 同时服务预览（Compose Canvas）与导出（Bitmap Canvas），模板坐标统一从 1000 宽设计画布缩放。
- **坐标纠偏**：`Coordinate.wgs84ToGcj02` / `gcj02ToBd09`；百度直接使用 `coordtype=wgs84ll`。
- **多源融合**：`GeoResolver` 并发 5 家、4.5s 超时、粒度评分、字段补齐、坐标 LRU 缓存。
- **EXIF**：`ExifReader` 读取 GPS、拍摄时间、机型、镜头、`GPSHPositioningError`；`PhotoLoader` 做降采样与方向校正。
- **模板**：`TemplateRepository` 从 assets 加载 JSON，元素类型 `text / badge / line / rect`。
- **导出**：`Exporter` 按原图分辨率重绘，JPEG 95，写 `Pictures/GeoStamp`，并回写 GPS/时间/机型。

## Key 配置

设置页写入 DataStore（私有目录），不参与构建、不写入照片。也可在调试时改成 `BuildConfig` 注入，但不要把 Key 提交到仓库。

## 构建与测试

```bash
# JDK 17 + Android SDK 35
echo "sdk.dir=/path/to/Android/Sdk" > local.properties

./gradlew assembleDebug        # 调试包
./gradlew assembleRelease      # 正式包（keystore.properties 存在时自动签名）
./gradlew testDebugUnitTest    # Robolectric 冒烟测试
```

本机（JDK 17.0.13 / Gradle 8.13 / SDK 35 / Build-Tools 35.0.0）实测：两个构建任务均成功，4 项测试全部通过，release 包 v2 签名与 zipalign 校验通过。

测试位于 `app/src/test/java/com/geostamp/watermark/AppSmokeTest.kt`，覆盖：

- Activity 启动与空状态；
- 8 套模板 assets 解析与像素级绘制校验；
- 带 EXIF 的真实 JPEG 导入（GPS / 时间 / 机型 / 降采样 / 水印烧录）；
- WGS84 → GCJ-02 → BD-09 纠偏范围。

签名：`keystore/geostamp-release.jks`（alias `geostamp`），密码在 `keystore.properties`，两者都已加入 `.gitignore`。更换签名后无法覆盖安装旧包，上架前请替换为正式密钥。

## 全面屏适配

`MainActivity` 调用 `enableEdgeToEdge()` 并强制深色系统栏；`EditorScreen` 的顶栏使用 `statusBarsPadding()`、内容区使用 `navigationBarsPadding()`，避免 targetSdk 35 下被状态栏/手势条遮挡。

## 尚未实现（按设计文档路线）

- App 内模板编辑器（Web 版已在 `prototype/editor.html` 提供，拖拽/改属性/保存 JSON 可用）；
- 图片水印图层；
- 拍摄入口、相邻照片 GPS 推测、地图选点；
- 防伪签名 / C2PA。