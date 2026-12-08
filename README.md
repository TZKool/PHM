# 经纬水印 GeoStamp

安卓照片水印 App 的完整设计与工程源码：导入照片读取 EXIF，多源逆地理解析，8 套可扩展水印模板，实时预览与原图导出。

## 交付物

| 路径 | 内容 |
| --- | --- |
| `docs/产品设计与技术方案.md` | 产品定位、交互、模板体系、逆地理精度策略、架构、隐私、测试与路线 |
| `docs/templates-preview.png` | 8 套模板在示例照片上的真实渲染效果 |
| `prototype/index.html` | 可交互原型（无需安装，直接打开即可体验拖动/缩放/长按/导出） |
| `prototype/editor.html` | 模板可视化编辑器：拖元素、改字号/颜色/字段，保存“我的模板”、导出 JSON |
| `GeoStamp/` | Android 工程源码（Kotlin 2.0 + Jetpack Compose） |
| `GeoStamp-debug.apk` | 本机验证构建通过的 debug 包（18 MB，可直接安装体验） |
| `GeoStamp-release.apk` | 正式签名的 v1.0.0 包（12 MB，v2 签名，可直接分发安装） |
| `GeoStamp-Android-Source.zip` | 上述 Android 工程源码（含测试与 Gradle wrapper，不含签名密钥） |
| `GeoStamp-iOS/` | iOS 版 SwiftUI 工程（与安卓共用模板 JSON，xcodegen 生成工程） |
| `docs/iOS自签指南.md` | iOS 自签安装指南（Sideloadly / AltStore / Xcode 三条路线） |
| `GeoStamp-iOS/Tests/` | 导入链路回归测试（大图降采样、导出 EXIF 回写、8 套模板渲染） |
| `.github/workflows/build-ios.yml` | macOS 云端编译未签名 IPA 的流水线（Actions 页手动触发） |

参考素材 `Nipic_*.psd` 与 `yuandaojingweixiangji_39.apk` 保留在根目录。

## 先体验原型

直接双击 `prototype/index.html`（无需服务器）。可以：

- 拖动画面移动水印，滚轮 / 双指缩放；
- 点击水印出现黄色虚线边框，长按 0.5 秒改备注；
- 切换 8 套模板（缩略图用当前照片实时渲染）；
- 在“样式”里调大小 / 不透明度 / 字号 / 坐标格式；
- 在“内容”里改标题、天气、备注、地址来源；
- 点“导出”生成原尺寸 PNG。

原型中的地址与时间为示例数据，不读取新导入照片的 EXIF。

## 再进模板编辑器

双击 `prototype/editor.html`：

- 画布直接拖动元素改位置，左侧列表可增删/排序；
- 右侧改字号、字重、颜色（含 `#AARRGGBB` 透明度）、对齐、绑定字段；
- 模板级可改锚点、宽度比、底色/渐变、圆角、内边距与描边；
- 「另存」把修改保存为“我的模板”（浏览器 localStorage），「下载 JSON / 复制 JSON」可直接放进 `app/src/main/assets/templates/` 供 App 使用。

## 构建 Android App（本机已实测出包）

### 环境

| 组件 | 版本 |
| --- | --- |
| JDK | 17.0.13 |
| Android SDK | Platform 35 / Build-Tools 35.0.0 / Platform-Tools 37.0.3 |
| Gradle | 8.13（wrapper 已配置） |
| AGP / Kotlin | 8.6.1 / 2.0.20 |

### 命令

```bash
cd GeoStamp
echo "sdk.dir=/path/to/Android/Sdk" > local.properties   # 指向本机 SDK，不要提交
./gradlew assembleRelease        # 正式包（Windows 用 gradlew.bat）
./gradlew testDebugUnitTest      # 冒烟测试
```

### 本机构建结果（2026-12-07 实测）

- `assembleDebug`、`assembleRelease` 均 **BUILD SUCCESSFUL**；
- `testDebugUnitTest` 4 项测试 **全部通过**；
- release 包 12 MB，`apksigner` v2 签名校验通过，`zipalign -c 4` 对齐通过；
- 包名 `com.geostamp.watermark`，versionName `1.0.0`，minSdk 26，targetSdk 35；
- release APK SHA-256：`2bd54f239f880464bd7dd26037857ed8ec2bc89f3e9daea20e6602dea4c19530`。

### 安装

```bash
adb install -r GeoStamp-release.apk
```

或把 `GeoStamp-release.apk` 传到手机点击安装（需允许“安装未知来源应用”）。

### 签名

- keystore：`GeoStamp/keystore/geostamp-release.jks`，alias `geostamp`，RSA 2048，有效期 30 年；
- 密码在 `GeoStamp/keystore.properties`（已加入 `.gitignore`，不随源码包分发）；
- 证书 SHA-256：`24eaa6c68ed58f2e12e424abc217fbf79635cd21dedc4de5d4518b1259d1fd33`；
- 这是本项目的演示签名密钥，上架应用商店前请替换为你自己的正式密钥并妥善备份（换签名后无法覆盖安装旧包）。

### 冒烟测试覆盖

1. 启动 `MainActivity` 不崩溃，空状态与按钮文案可见；
2. 8 套模板从 assets 解析、顺序与数量正确；
3. 8 套模板各绘制到 1080×1920 画布，逐点校验水印像素确实被烧录；
4. 生成带 GPS / 拍摄时间 / 机型的 JPEG，验证 EXIF 解析、预览降采样、水印绘制全链路；
5. WGS84→GCJ-02→BD-09 偏移量在合理区间，境外坐标不做纠偏。

> 若 IDE 里遇到 Kotlin 增量缓存报错（`PersistentHashMap` / `ResizeableMappedFile`），执行 `./gradlew clean` 后重编即可。

### 首次使用

未填任何地图 Key 时，App 用 OpenStreetMap 兜底（无需 Key，精度一般、公共实例限 1 次/秒）；在国内想要门牌/POI 级精度，请在右上角“设置”里填入高德或腾讯的 Key（高德个人 5000 次/日、腾讯个人 6000–10000 次/日；百度个人逆地理仅 300 次/日，建议只作补充）。Key 只保存在本机 DataStore。


## iOS 版与自签安装

iOS 工程在 `GeoStamp-iOS/`：SwiftUI 实现，与安卓端共用同一套水印模板 JSON 和渲染几何规则，功能对齐清单见 `docs/iOS自签指南.md` 末尾。

Windows 用户推荐流程（无需 Mac、无需付费开发者账号）：

1. GitHub Actions 的 **Build iOS IPA** 一键出**未签名 IPA**（macOS 云主机编译 + 模拟器跑导入链路测试，产物见 [Releases · v1.1.8](https://github.com/TZKool/PHM/releases/tag/v1.2.1)）；
2. Windows 上用 [Sideloadly](https://sideloadly.io) 拖入 IPA + 填 Apple ID → 自动签名安装到 iPhone；
3. 手机「设置 → 通用 → VPN 与设备管理」里信任你的 Apple ID；
4. 免费自签 7 天有效，可用 AltStore 自动续签，详见 `docs/iOS自签指南.md`。

有 Mac 时直接 `xcodegen generate` 生成 Xcode 工程运行即可（iOS 16.0+，iPhone 竖版）。

## 水印模板

模板是 `app/src/main/assets/templates/*.json`，新增样式无需改代码。核心字段：

```json
{
  "id": "coords_panel",
  "name": "经纬面板",
  "category": "经纬地址",
  "anchor": "BOTTOM_LEFT",
  "design": { "w": 820, "h": 340 },
  "widthRatio": 0.66,
  "margin": 0.03,
  "bg": { "fill": "#0B1220B3", "radius": 18, "padding": 26, "stroke": "#FFFFFF33" },
  "elements": [
    { "type": "text", "field": "latValue", "x": 0, "y": 44, "size": 38 },
    { "type": "text", "field": "address", "x": 0, "y": 160, "w": 716, "size": 32, "maxLines": 2, "autoShrink": true }
  ]
}
```

- 元素类型：`text` / `badge` / `line` / `rect`；
- 字段：`timeShort`、`date`、`weekdayWeather`、`address`、`latValue`、`lngValue`、`coords`、`datetime`、`title`、`note`、`verify` 等；
- 坐标基于 `design.w` 逻辑画布，预览与导出等比一致；
- `anchor` 统一 `BOTTOM_LEFT`（左下角），`widthRatio` 建议 0.46~0.72，避免遮挡画面主体。

## 地址解析：你自己选，不做智能判断

1. EXIF 的 GPS 是 WGS84，先转 GCJ-02 / BD-09（百度直接传 `wgs84ll`），避免 300~700m 偏移；
2. **只调用你在设置里选中的那一家**：不再多源并发、不评分融合、不自动回退；
3. 编辑页「内容 → 解析服务」有「更换」按钮，不离开编辑页即可切换，切换后立即重解析；
4. 需要 Key 而没填时，明确提示「缺少地图 Key」，绝不偷偷换别家；
5. 结果按坐标（5 位小数）缓存，界面标注精度与来源（例：`精确到 POI/楼栋 · 腾讯位置服务 · 722m`）。

## 更新记录

| 版本 | 平台 | 内容 |
| --- | --- | --- |
| v1.1.9 | 双端 | 坐标系选择（WGS84/GCJ-02/BD-09，仅影响显示）；内容勾选面板（21 项，可全选/全不选）；补读品牌/光圈/快门/ISO/焦距/GPS 时间/软件；坐标小数位与南北东西半球；手动地址覆盖 |
| v1.2.1 | iOS | 水印统一左下角并收小；解析服务手动单选（编辑页可一键更换）；补齐 App 图标（1024 + asset catalog，CI 硬校验） |
| v1.0.2 | Android | 与 iOS 对齐：模板左下角收小、逆地理单选 |
| v1.1.5 | iOS | 画布水印层改 UIView 同步绘制，修复「只有选中框没水印」 |
| v1.1.2 | iOS | 修复导入照片闪退（文字属性传 CGColor 导致 `__NSCFType set` 崩溃） |
| v1.1.1 | iOS | 修复启动闪退（补 `UIApplicationSceneManifest`） |

## 已知边界

- 导出使用原图分辨率 JPEG 95，超大图（>6000px）在低内存设备上可能 OOM，后续可加分块解码；
- 防伪码仅为信息一致性校验，不是密码学签名；
- PSD 与 APK 仅作设计参考，未将其中任何素材打包进 App。

内容由AI生成

---
AIGC:
  Label: "1"
  ContentProducer: 001191340100MA8QP9WJ5400000
  ProduceID: 4db7d57e-b447-49e1-83a8-066b7b87dd8e:5801a423-3ca1-49fe-b0f7-ee3c130c7062
  ReservedCode1: ""
  ContentPropagator: 001191340100MA8QP9WJ5400000
  PropagateID: 4db7d57e-b447-49e1-83a8-066b7b87dd8e:5801a423-3ca1-49fe-b0f7-ee3c130c7062
  ReservedCode2: ""
---
