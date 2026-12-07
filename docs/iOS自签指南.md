# GeoStamp iOS 自签安装指南

iOS 应用必须由苹果的工具链编译，且安装到 iPhone 需要「签名」。**自签** = 用你自己的 Apple ID 免费签名，把应用装到自己的手机上，不需要 99 美元/年的开发者账号。

本仓库提供两条路拿到 IPA：

- **路 A（推荐，无需 Mac）**：GitHub Actions 云端自动编译出**未签名 IPA**，你在 Windows 上用 Sideloadly 一键签名安装；
- **路 B（有 Mac）**：用 Xcode 打开工程直接运行，免费证书自动签名。

> 未签名 IPA 无法直接安装，也请不要从不明渠道下载签名包——用你自己的 Apple ID 签名最安全。

---

## 路 A：GitHub Actions 云端出包（Windows 友好）

### 1. 触发云端构建

仓库已包含 `.github/workflows/build-ios.yml`（macOS 云主机编译）：

1. 打开 https://github.com/TZKool/PHM/actions ；
2. 左侧选 **Build iOS IPA**；
3. 右上角 **Run workflow** → **Run workflow**；
4. 等 8~15 分钟，运行完成后进入该次运行页面，在 **Artifacts** 下载 `GeoStamp-unsigned-ipa`（zip，解压得到 `GeoStamp-unsigned.ipa`）。

> 每次 push 修改 `GeoStamp-iOS/**` 的提交也会自动触发构建。

### 2. 用 Sideloadly 自签安装（Windows）

1. 下载安装 Sideloadly：https://sideloadly.io （Windows 版，需 iTunes 及其组件，安装包会提示安装 Apple 驱动）；
2. iPhone 用数据线连接电脑，手机上点「信任」；
3. 打开 Sideloadly：拖入 `GeoStamp-unsigned.ipa`；
4. 填 Apple ID（iCloud 邮箱即可）→ **Start**；
5. 输入 Apple ID 密码（6 位验证码若开启了两步验证也会提示）；
6. 等待完成，手机上出现「经纬水印」。

### 3. 首次启动前必须信任开发者

iOS 不会直接运行自签应用：

**设置 → 通用 → VPN 与设备管理** → 找到你的 Apple ID（开发者 App）→ **信任**。

之后即可正常打开。

### 4. 免费自签的限制（重要）

| 限制 | 免费 Apple ID |
| --- | --- |
| 签名有效期 | **7 天**，过期应用无法打开，需重新用 Sideloadly 签一次 |
| 同时安装 | 最多 3 个自签应用 |
| App ID 注册 | 每 7 天最多 10 个 |
| 需要 | 每次 7 天内至少连一次电脑重签 |

**自动续签方案**：改用 **AltStore**（https://altstore.io ）——电脑装 AltServer、手机装 AltStore，手机和电脑在同一 Wi-Fi 时会自动后台续签，7 天限制基本无感。首次安装 AltStore 本身也走 Sideloadly 流程。

### 5. 常见问题

- **Sideloadly 报 `Provisioning Profile` 错误**：Apple ID 当周注册 App ID 名额用完（10 个），删除手机上旧的自签应用或等下一周；
- **提示 `You are using a development certificate` 但打不开**：回到第 3 步信任开发者；
- **应用闪退**：确认 iOS 版本 ≥ 16.0（`设置 → 通用 → 关于本机`）；
- **逆地理全是失败**：去 App 右上角设置填高德/腾讯 Key；国内直连 OSM 大概率超时。

---

## 路 B：Mac + Xcode（有 Mac 时最省心）

1. `git clone https://github.com/TZKool/PHM.git`；
2. 安装 xcodegen：`brew install xcodegen`；
3. 生成工程并打开：
   ```bash
   cd PHM/GeoStamp-iOS
   xcodegen generate
   open GeoStamp.xcodeproj
   ```
4. Xcode → Settings → Accounts → 登录 Apple ID（免费即可）；
5. 选中 GeoStamp target → Signing & Capabilities → Team 选你的个人团队，Bundle Identifier 保持 `com.geostamp.watermark.ios`（与他人冲突时随意改后缀）；
6. iPhone 连接 Mac，选择设备 → Run；
7. 手机上信任开发者（同上第 3 步）。

免费账号同样有 7 天有效期，Xcode 里点一下 Run 即可重签。

---

## 路 C：付费开发者账号（可选）

99 美元/年的 Apple Developer Program：

- 自签有效期从 7 天延长到 1 年；
- 可以用 TestFlight 分发给任何人（无需连电脑）；
- 可上架 App Store（需按苹果审核规则调整：导出照片的隐私说明、地图 Key 使用说明等）。

对个人自用，路 A/B 已经完全够用。

---

## 与安卓端的功能对齐

| 功能 | iOS 状态 |
| --- | --- |
| EXIF 读取（GPS/时间/机型/镜头/精度） | ✅ ImageIO |
| WGS84 → GCJ-02 / BD-09 纠偏 | ✅ 与安卓同一公式 |
| 高德/腾讯/百度/天地图/OSM 五源并发 + 评分融合 | ✅ |
| 8 套模板（JSON 与安卓共用） | ✅ |
| 实时预览、拖动、双指缩放、长按备注 | ✅ SwiftUI 手势 |
| 原图分辨率导出 + EXIF 回写 | ✅ CGImageDestination |
| 保存相册 / 系统分享 | ✅ PHPhotoLibrary / UIActivityViewController |
| 图片水印图层、拍摄入口、相邻照片推测 | 规划中（与安卓路线一致） |

模板 JSON 直接复用安卓端文件，两端渲染几何一致；样式差异主要来自系统字体（PingFang vs MiSans/思源），布局相同。
