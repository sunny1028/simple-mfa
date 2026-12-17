# 极简MFA — 鸿蒙原生元服务（HarmonyOS NEXT / API 12+）

基于 **HarmonyOS NEXT（API 12+ / 5.0+）ArkTS Stage 模型** 从零原生开发的 MFA（两步验证动态密码）元服务，零第三方依赖，支持手动/扫码录入、实时查看与一键复制验证码、**负一屏/桌面服务卡片直接展示自定义账号动态密码**，以及 AES-256-GCM 加密备份与多格式恢复。

## 核心功能

1. **MFA 密钥管理与查看**
   - 支持 **RFC 6238 (TOTP)** 与 **RFC 4226 (HOTP)**，支持 `SHA-1 / SHA-256 / SHA-512`、`6 / 8` 位密码、`30s / 60s` 刷新周期。
   - 首页每秒实时倒计时圆环、临期（≤5 秒）变红预警、点击卡片一键复制验证码、关键词实时检索。
2. **扫码添加 / 手动添加 / 链接导入**
   - 集成鸿蒙 `@kit.ScanKit`（`scanBarcode.startScanForResult`），支持相机扫描二维码或从系统相册选取二维码截图自动解析 `otpauth://` 参数。
   - 支持直接粘贴 `otpauth://` URI 或手动填写参数，录入界面提供实时验证码预览。
3. **负一屏 / 桌面服务卡片（FormExtensionAbility）**
   - 内置 **2×4 快捷卡**（展示前 2 个指定账号）与 **4×4 多账号卡**（展示前 4 个指定账号）。
   - 在元服务内通过「**负一屏**」设置页可自由勾选展示哪几个账号、调整展示顺序，保存后立即同步推送至所有已添加卡片。
   - 卡片直接明文显示动态密码及**有效截止时间点**（如 `有效至 17:20:30`）；受鸿蒙卡片后台功耗机制限制，卡片内置**「刷新」**按钮（通过 `postCardAction` `message` 触发 `EntryFormAbility` 原地重算并刷新最新密码）与**「设置」**直达按钮。
4. **本地硬件级加密存储（HUKS）**
   - 所有 MFA 密钥统一加密后存储在本地 Preferences 中，加密密钥由鸿蒙 **HUKS（`@kit.UniversalKeystoreKit`）** 生成并托管（AES-256-GCM），打开即用、免密无感解密。
5. **备份与恢复**
   - 通过系统文件选择器（`@kit.CoreFileKit` `DocumentViewPicker`）无权限弹窗安全导出与读取：
     - **加密备份（推荐）**：`PBKDF2-HMAC-SHA256`（100,000 次迭代）+ `AES-256-GCM` 认证加密 JSON。
     - **明文 JSON 备份**：标准结构化 JSON 文件。
     - **`otpauth://` URI 列表**：通用文本格式，也支持在页面直接粘贴批量导入。
   - 恢复导入时自动按 `secret + issuer + accountName` 去重合并，避免覆盖现有数据。

## 目录结构

```text
├── AppScope/app.json5                        # bundleType: "atomicService"
├── entry/src/main/module.json5               # installationFree: true, EntryAbility + EntryFormAbility
├── entry/src/main/resources/base/profile/
│   ├── main_pages.json                       # 4 个元服务页面路由
│   └── form_config.json                      # 2×4 & 4×4 负一屏服务卡片配置
├── entry/src/main/ets/
│   ├── core/                                 # 纯 ArkTS 核心算法（Base32 / SHA&HMAC / TOTP&HOTP / URI / 备份序列化）
│   ├── model/MfaModels.ets                   # 强类型数据模型
│   ├── service/                              # HUKS 本地加密 / 备份加解密 / 文件读写 / 扫码 / 保险库 / 卡片同步
│   ├── components/                           # 验证码卡片与空状态组件
│   ├── pages/                                # Index / AddAccountPage / WidgetConfigPage / BackupRestorePage
│   ├── entryability/EntryAbility.ets         # 主 UIAbility（处理卡片路由跳转）
│   ├── entryformability/EntryFormAbility.ets # 服务卡片后端（刷新/注册/HOTP 计数）
│   └── widget/pages/                         # WidgetCard2x4.ets & WidgetCard4x4.ets
└── tests/core.test.mjs                       # RFC 4226 / RFC 6238 / Base32 / URI / 备份格式自动化单测
```

## 在 DevEco Studio 中运行

1. 使用 **DevEco Studio 5.0+（HarmonyOS NEXT API 12+ SDK）** 打开本项目根目录。
2. 打开 [AppScope/app.json5](AppScope/app.json5)，将 `bundleName` 替换为你在华为 AppGallery Connect（AGC）创建的真实元服务 `com.atomicservice.<你的AppID>`。
3. 在 DevEco Studio 中打开 `File -> Project Structure -> Signing Configs` 配置自动签名（调试真机/模拟器）。
4. 运行到 HarmonyOS NEXT 真机或模拟器；在系统负一屏 / 桌面添加 **极简MFA 快捷卡 (2×4)** 或 **极简MFA 多账号卡 (4×4)** 即可体验负一屏直接查看动态密码。

## 运行核心算法单测（Node.js 24+）

```powershell
node tests/core.test.mjs
```
