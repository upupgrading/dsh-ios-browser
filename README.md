# DSH 内网浏览器（iOS 版）

与 Android / 鸿蒙版对齐的 DSH 内网浏览器，基于 **SwiftUI + WKWebView**。

> ⚠️ 重要：iOS 应用必须在 **macOS + Xcode** 上编译、签名、安装。本仓库是在 Windows 上生成的源码工程，没有 iOS SDK，无法在 Windows 上直接产出 `.ipa`。请按下面的「构建」在 Mac 上或云 Mac 上完成最后一步。

![AppIcon](tools/icon_preview_ios.png)

## 功能（与 Android 版对齐）

- 只允许访问 **DSH 主界面** `http://192.168.3.53:3080` 与 **登录服务** `http://192.168.3.53:8899`；
- 启动直接打开 DSH；cookie 失效（401）自动走 `/dsh-login` 续 cookie（29 天），异常时退到静态登录页；
- 页面脚本执行前注入兼容补丁（`navigator.onLine`、`dsh-resource://` 解析、`Promise.try`、`AbortSignal.any`、`Iterator`、`Uint8Array.toHex`、PDF.js worker 补丁）；
- 文件选择：**手机相册 / 相机拍照 / 文件管理器 / 取消**（系统 ActionSheet）；
- PDF 无法内嵌预览时，自动提示「下载并打开」，用 QuickLook 预览或分享保存；
- 切后台/回前台**不刷新页面**，只补发 `online` 事件让 DSH 自己恢复 WebSocket；
- AI 回答里的公网链接用 **Safari** 打开，不把 WebView 带走；
- 禁止 `window.open` 弹窗；外部下载用系统下载处理。

## 目录结构

```
dsh-ios-browser/
├── DSHLanBrowser.xcodeproj/       # 可直接用 Xcode 打开的工程
├── project.yml                    # 备用：XcodeGen 配置
├── DSHLanBrowser/
│   ├── DSHLanBrowserApp.swift     # App 入口
│   ├── BrowserView.swift          # SwiftUI 界面（工具栏/进度/错误覆盖层）
│   ├── BrowserModel.swift         # WKWebView、白名单、自动登录、文件选择、下载、PDF 兜底
│   ├── BootScript.swift           # 页面脚本前注入的兼容补丁（JS）
│   ├── UrlPolicy.swift            # 地址白名单
│   ├── Info.plist                 # ATS 明文、本地网络/相机/相册权限说明
│   └── Assets.xcassets/           # AppIcon（小鲸鱼图标）
└── tools/                         # 图标与工程生成脚本（Windows 上用）
```

## 构建（需要 macOS）

环境：macOS 13+、Xcode 15+、一台 iPhone（iOS 15+）。

1. 打开 `DSHLanBrowser.xcodeproj`；
2. Xcode → 选中 `DSHLanBrowser` target → **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**；
   - **Team** 选择你的 Apple ID（免费账号会生成 Personal Team）；
   - 若 `com.dsh.lanbrowser` 冲突，改一个自己的 Bundle Identifier；
3. 用数据线连接 iPhone，Xcode 顶部选择你的设备，点 **Run**（▶）；
4. 首次安装后，iPhone 设置 → 通用 → VPN与设备管理 → 信任你的开发者证书；
   iOS 16+ 还需：设置 → 隐私与安全性 → **开发者模式** → 打开并重启；
5. App 启动后，系统会弹「允许访问本地网络」→ 允许（访问 192.168.3.53 必需）。

> 免费 Apple ID 签名的 App **7 天过期**，到期重新 Run 一次即可；也可用 AltStore / SideStore 自动续签。要长期分发需要付费开发者账号 + TestFlight。

### 没有 Mac 的替代方案

1. **GitHub Actions 云构建（推荐，零成本）**
   把本目录作为一个 GitHub 仓库推送，进入 Actions → **iOS Build (unsigned IPA)** → Run workflow。
   `macos-14` runner 会编译出未签名 `DSHLanBrowser-unsigned.ipa` 并作为 artifact 下载。
   然后在 Windows 上用 **AltStore / SideStore / Sideloadly**（配合 Apple ID）签名安装到 iPhone。
   免费 Apple ID 同样是 7 天有效期，AltStore/SideStore 可自动续签。
2. **借 Mac / 云 Mac**（MacInCloud、MacStadium 等）跑一次 Xcode；
3. **临时方案**：在 iPhone Safari 打开 `http://192.168.3.53:3080` → 分享 → **添加到主屏幕**，作为临时网页用（没有白名单/自动登录/原生文件选择）。

### 如果 xcodeproj 打不开

在 Mac 上安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 后执行：

```bash
cd dsh-ios-browser
xcodegen generate
open DSHLanBrowser.xcodeproj
```

## 修改 DSH 地址

改 `DSHLanBrowser/UrlPolicy.swift` 顶部常量：

```swift
static let dshOrigin = "http://192.168.3.53:3080"
static let loginOrigin = "http://192.168.3.53:8899"
```

## 已知限制

- iOS 的 WKWebView 无法像 Android 那样拦截**子资源**请求；这里主要拦截主框架导航，公网链接统一交给 Safari；
- ATS 已开启 `NSAllowsArbitraryLoads`（内网明文 HTTP 必需）；上架 App Store 需要说明原因或改用 HTTPS；
- PDF 内嵌预览取决于 iOS WebKit 版本；失败时会走「下载并打开」兜底；
- 下载文件保存在 App 临时目录，可通过 QuickLook 的分享按钮保存到「文件」App。

## 版本

- 1.0.0：首版，功能对齐 Android 1.0.16。
