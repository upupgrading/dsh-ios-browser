import Foundation
import WebKit
import UIKit
import PhotosUI
import QuickLook
import UniformTypeIdentifiers

enum BrowserPhase {
    case connecting
    case web
    case offline
    case loginNeeded
}

/// iOS 版 DSH 内网浏览器核心：
///  - 只允许 DSH(3080) / 登录服务(8899)，公网链接交给系统 Safari；
///  - 401 自动走 /dsh-login 续 cookie，失败退到静态登录页；
///  - 页面脚本前注入兼容补丁（onLine / dsh-resource / Promise.try / AbortSignal.any / Iterator / PDF worker）；
///  - 文件选择：相册 / 拍照 / 文件管理器；
///  - PDF 无法内嵌时桥接原生下载并用 QuickLook 打开；
///  - 切后台回来不刷新，只补发 online 事件。
final class BrowserModel: NSObject, ObservableObject {

    @Published var phase: BrowserPhase = .connecting
    @Published var progress: Double = 0
    @Published var loading = false
    @Published var errorText = ""
    @Published var pageTitle = "DSH 内网浏览器"
    @Published var canGoBack = false

    let webView: WKWebView

    private var autoLoginTried = false
    private var staticLoginTried = false
    private var dshLoaded = false
    private var badCount = 0
    private var watchdog: Timer?
    private var timeoutTimer: Timer?
    private var downloadPaths: [ObjectIdentifier: URL] = [:]
    private var previewURL: URL?

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: BootScript.js,
                                              injectionTime: .atDocumentStart,
                                              forMainFrameOnly: true))
        configuration.userContentController = controller

        self.webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        controller.add(self, name: "dshBridge")
        controller.add(self, name: "dshFileBridge")
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        if #available(iOS 16.4, *) {
            webView.isInspectable = true
        }
        loadDirect()
    }

    // MARK: - 导航

    func loadDirect() {
        errorText = ""
        loading = true
        progress = 0.05
        phase = .connecting
        autoLoginTried = false
        staticLoginTried = false
        if let url = URL(string: UrlPolicy.dshOrigin + "/") {
            webView.load(URLRequest(url: url))
        }
        armTimeout(15)
    }

    func reloadPage() {
        if webView.url == nil {
            loadDirect()
        } else {
            webView.reload()
        }
    }

    func relogin() {
        autoLoginTried = false
        staticLoginTried = false
        autoLogin()
    }

    func goBack() -> Bool {
        if webView.canGoBack {
            webView.goBack()
            return true
        }
        return false
    }

    func autoLogin() {
        if autoLoginTried {
            fallbackLoginFailed("登录 cookie 续期失败")
            return
        }
        autoLoginTried = true
        loading = true
        progress = 0.05
        phase = .connecting
        if let url = URL(string: UrlPolicy.loginUrl) {
            webView.load(URLRequest(url: url))
        }
        armTimeout(20)
    }

    private func tryStaticLogin() {
        if staticLoginTried {
            fallbackLoginFailed("登录入口不可用")
            return
        }
        staticLoginTried = true
        loading = true
        progress = 0.05
        phase = .connecting
        if let url = URL(string: UrlPolicy.staticLoginUrl) {
            webView.load(URLRequest(url: url))
        }
        armTimeout(20)
    }

    private func fallbackLoginFailed(_ reason: String) {
        loading = false
        clearTimeout()
        phase = .loginNeeded
        errorText = reason + "：请确认树莓派 8899 登录服务正常，且手机与树莓派在同一局域网"
    }

    // MARK: - 连接看门狗 / 前后台

    func becomeActive() {
        guard phase == .web else { return }
        webView.evaluateJavaScript(BootScript.kickJS, completionHandler: nil)
        startWatchdog()
    }

    func resignActive() {
        stopWatchdog()
    }

    private func startWatchdog() {
        stopWatchdog()
        badCount = 0
        watchdog = Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { [weak self] _ in
            self?.checkConnection()
        }
    }

    private func stopWatchdog() {
        watchdog?.invalidate()
        watchdog = nil
    }

    private func checkConnection() {
        guard phase == .web else { return }
        let js = "(function(){try{var t=document.body?document.body.innerText:'';return t.indexOf('重新连接中')>=0||t.indexOf('连接异常')>=0||t.indexOf('Reconnecting')>=0||t.indexOf('Connection error')>=0||t.indexOf('Connection lost')>=0;}catch(e){return false;}})()"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self = self else { return }
            let bad = (result as? Bool) ?? false
            if bad {
                self.badCount += 1
                if self.badCount >= 4 {
                    self.stopWatchdog()
                    self.loading = false
                    self.phase = .offline
                    self.errorText = "DSH 连接异常，自动重连失败"
                }
            } else {
                self.badCount = 0
            }
        }
    }

    private func kickConnection() {
        webView.evaluateJavaScript(BootScript.kickJS, completionHandler: nil)
    }

    // MARK: - 超时

    private func armTimeout(_ seconds: TimeInterval) {
        clearTimeout()
        timeoutTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            guard let self = self, self.phase == .connecting else { return }
            self.loading = false
            self.phase = .offline
            self.errorText = "连接 DSH 超时"
        }
    }

    private func clearTimeout() {
        timeoutTimer?.invalidate()
        timeoutTimer = nil
    }

    // MARK: - 文件选择

    private func handlePickedURLs(_ urls: [URL]?) {
        guard let urls = urls, let first = urls.first else {
            clearPendingFileInput()
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self, let data = try? Data(contentsOf: first) else {
                DispatchQueue.main.async { self?.clearPendingFileInput() }
                return
            }
            let name = first.lastPathComponent.isEmpty ? "file" : first.lastPathComponent
            var mime = "application/octet-stream"
            if let type = UTType(filenameExtension: first.pathExtension),
               let preferred = type.preferredMIMEType {
                mime = preferred
            }
            let b64 = data.base64EncodedString()
            let js = "window.__dshFillFileInput(\(self.jsString(name)), \(self.jsString(mime)), \(self.jsString(b64)));"
            DispatchQueue.main.async {
                self.webView.evaluateJavaScript(js, completionHandler: nil)
            }
        }
    }

    private func clearPendingFileInput() {
        webView.evaluateJavaScript("window.__dshPendingFileInput=null;", completionHandler: nil)
    }

    private func jsString(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value]),
           let text = String(data: data, encoding: .utf8),
           text.count >= 2 {
            return String(text.dropFirst().dropLast())
        }
        return "\"\""
    }

    private func present(_ viewController: UIViewController) {
        guard let top = topViewController() else { return }
        if let popover = viewController.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        top.present(viewController, animated: true)
    }

    private func topViewController() -> UIViewController? {
        var root = webView.window?.rootViewController
        if root == nil {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            root = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
        }
        var top = root
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }

    private func presentPhotoPicker(multiple: Bool) {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = multiple ? 0 : 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker)
    }

    private func presentCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            toast("当前设备没有可用相机")
            clearPendingFileInput()
            return
        }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = self
        present(picker)
    }

    private func presentDocumentPicker(multiple: Bool) {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = multiple
        picker.delegate = self
        present(picker)
    }

    // MARK: - PDF 兜底

    private func promptPDFFallback(href: String) {
        let alert = UIAlertController(title: "PDF 预览不可用",
                                      message: "当前 WebView 无法内嵌预览 PDF，是否下载并用系统应用打开？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "下载并打开", style: .default) { [weak self] _ in
            self?.downloadAndPreview(href: href)
        })
        present(alert)
    }

    private func downloadAndPreview(href: String) {
        guard let url = URL(string: href), UrlPolicy.isHttp(url) else {
            toast("未找到下载链接")
            return
        }
        let store = webView.configuration.websiteDataStore.httpCookieStore
        store.getAllCookies { [weak self] cookies in
            guard let self = self else { return }
            var request = URLRequest(url: url)
            for (key, value) in HTTPCookie.requestHeaderFields(with: cookies) {
                request.setValue(value, forHTTPHeaderField: key)
            }
            let task = URLSession.shared.downloadTask(with: request) { [weak self] tempURL, _, error in
                guard let self = self else { return }
                guard let tempURL = tempURL, error == nil else {
                    DispatchQueue.main.async { self.toast("下载失败，请重试") }
                    return
                }
                let name = url.lastPathComponent.isEmpty ? "dsh-download.pdf" : url.lastPathComponent
                let dest = FileManager.default.temporaryDirectory.appendingPathComponent(name)
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.copyItem(at: tempURL, to: dest)
                DispatchQueue.main.async { self.previewFile(dest) }
            }
            task.resume()
        }
    }

    private func previewFile(_ url: URL) {
        previewURL = url
        let preview = QLPreviewController()
        preview.dataSource = self
        present(preview)
    }

    private func toast(_ message: String) {
        DispatchQueue.main.async {
            guard let top = self.topViewController() else { return }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            top.present(alert, animated: true)
        }
    }
}

// MARK: - WKNavigationDelegate

extension BrowserModel: WKNavigationDelegate {

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        if UrlPolicy.isAllowed(url) {
            decisionHandler(.allow)
            return
        }
        if UrlPolicy.isHttp(url) {
            // iOS 版不限制公网：AI 回答里的公网链接用系统 Safari 打开
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if let http = navigationResponse.response as? HTTPURLResponse {
            let responseURL = http.url ?? webView.url
            if navigationResponse.isForMainFrame, http.statusCode == 401,
               let url = responseURL, UrlPolicy.isDsh(url) {
                decisionHandler(.cancel)
                autoLogin()
                return
            }
            if isAttachment(http) {
                if #available(iOS 14.5, *) {
                    decisionHandler(.download)
                    return
                }
            }
        }
        decisionHandler(.allow)
    }

    private func isAttachment(_ response: HTTPURLResponse) -> Bool {
        if let disposition = response.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().contains("attachment") {
            return true
        }
        return false
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loading = true
        progress = 0.1
        stopWatchdog()
        if phase != .connecting {
            phase = .connecting
        }
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        loading = true
        progress = 0.5
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading = false
        progress = 1.0
        clearTimeout()
        canGoBack = webView.canGoBack
        if let title = webView.title, !title.isEmpty {
            pageTitle = title
        }
        guard let url = webView.url else { return }
        if UrlPolicy.isDsh(url) {
            dshLoaded = true
            autoLoginTried = false
            staticLoginTried = false
            phase = .web
            kickConnection()
            startWatchdog()
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleMainFrameFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleMainFrameFailure(error)
    }

    private func handleMainFrameFailure(_ error: Error) {
        let nsError = error as NSError
        // -999 是被取消的导航（例如 401 后主动跳登录页），忽略
        if nsError.code == NSURLErrorCancelled { return }
        loading = false
        clearTimeout()
        canGoBack = webView.canGoBack
        if let url = webView.url, UrlPolicy.isLogin(url) {
            tryStaticLogin()
            return
        }
        phase = .offline
        errorText = "错误码 \(nsError.code)：\(nsError.localizedDescription)"
    }

    // MARK: WKDownloadDelegate

    @available(iOS 14.5, *)
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    @available(iOS 14.5, *)
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }
}

// MARK: - WKUIDelegate

extension BrowserModel: WKUIDelegate {

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // 禁止弹窗；同源 target=_blank 直接在本地打开
        if let url = navigationAction.request.url, UrlPolicy.isAllowed(url) {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    /// 文件选择走 JS 桥接（见 BootScript），不依赖 WKOpenPanelParameters。
    func presentFileSourceSheet(multiple: Bool) {
        let sheet = UIAlertController(title: "上传方式选择", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "手机相册", style: .default) { [weak self] _ in
            self?.presentPhotoPicker(multiple: multiple)
        })
        sheet.addAction(UIAlertAction(title: "相机拍照", style: .default) { [weak self] _ in
            self?.presentCamera()
        })
        sheet.addAction(UIAlertAction(title: "文件管理器", style: .default) { [weak self] _ in
            self?.presentDocumentPicker(multiple: multiple)
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.clearPendingFileInput()
        })
        present(sheet)
    }
}

// MARK: - PHPickerViewControllerDelegate

extension BrowserModel: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard !results.isEmpty else {
            clearPendingFileInput()
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var urls: [URL] = []
            let group = DispatchGroup()
            for result in results {
                let provider = result.itemProvider
                let typeIdentifier = provider.registeredTypeIdentifiers.first ?? UTType.image.identifier
                group.enter()
                provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { url, _ in
                    guard let url = url else {
                        DispatchQueue.main.async { group.leave() }
                        return
                    }
                    let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension
                    let dest = FileManager.default.temporaryDirectory
                        .appendingPathComponent("dsh-\(UUID().uuidString).\(ext)")
                    do {
                        try FileManager.default.copyItem(at: url, to: dest)
                        DispatchQueue.main.async {
                            urls.append(dest)
                            group.leave()
                        }
                    } catch {
                        // 忽略单个失败
                        DispatchQueue.main.async { group.leave() }
                    }
                }
            }
            group.notify(queue: .main) {
                self?.handlePickedURLs(urls)
            }
        }
    }
}

// MARK: - UIImagePickerControllerDelegate

extension BrowserModel: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)
        guard let image = info[.originalImage] as? UIImage,
              let data = image.jpegData(compressionQuality: 0.9) else {
            clearPendingFileInput()
            return
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("dsh-camera-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url)
            handlePickedURLs([url])
        } catch {
            clearPendingFileInput()
        }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
        clearPendingFileInput()
    }
}

// MARK: - UIDocumentPickerDelegate

extension BrowserModel: UIDocumentPickerDelegate {

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        handlePickedURLs(urls)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        clearPendingFileInput()
    }
}

// MARK: - WKScriptMessageHandler

extension BrowserModel: WKScriptMessageHandler {

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        if message.name == "dshFileBridge" {
            guard let body = message.body as? [String: Any],
                  (body["type"] as? String) == "pickFile" else { return }
            let multiple = (body["multiple"] as? Bool) ?? false
            presentFileSourceSheet(multiple: multiple)
            return
        }
        guard message.name == "dshBridge",
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        if type == "pdfFailed" {
            let href = (body["href"] as? String) ?? ""
            promptPDFFallback(href: href)
        }
    }
}

// MARK: - WKDownloadDelegate

extension BrowserModel: WKDownloadDelegate {

    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let name = suggestedFilename.isEmpty ? "dsh-download" : suggestedFilename
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent("dsh-\(UUID().uuidString.prefix(8))-\(name)")
        downloadPaths[ObjectIdentifier(download)] = dest
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        if let path = downloadPaths.removeValue(forKey: ObjectIdentifier(download)) {
            previewFile(path)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadPaths.removeValue(forKey: ObjectIdentifier(download))
        toast("下载失败")
    }
}

// MARK: - QuickLook

extension BrowserModel: QLPreviewControllerDataSource {

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int {
        previewURL == nil ? 0 : 1
    }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        (previewURL ?? URL(fileURLWithPath: "/dev/null")) as NSURL
    }
}
