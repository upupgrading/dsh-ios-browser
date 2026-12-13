import SwiftUI
import WebKit

struct BrowserView: View {
    @StateObject private var model = BrowserModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showAbout = false

    private let background = Color(red: 0.04, green: 0.06, blue: 0.11)
    private let accent = Color(red: 0.30, green: 0.55, blue: 1.0)

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if model.loading {
                ProgressView(value: model.progress)
                    .progressViewStyle(.linear)
                    .tint(accent)
                    .frame(height: 2)
            }
            ZStack {
                WebViewHost(model: model)
                if model.phase != .web {
                    overlay
                }
            }
        }
        .background(background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { newPhase in
            switch newPhase {
            case .active:
                model.becomeActive()
            case .background, .inactive:
                model.resignActive()
            @unknown default:
                break
            }
        }
        .alert("DSH 内网浏览器", isPresented: $showAbout) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("版本 1.0.0\n\nDSH：\(UrlPolicy.dshOrigin)\n登录入口：\(UrlPolicy.loginUrl)\n\n只允许访问 DSH 与登录入口；公网链接会用 Safari 打开。登录 cookie 由系统 WebView 保存。")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .font(.system(size: 10))
                .foregroundColor(Color(white: 0.55))
            Text(addressText)
                .font(.system(size: 12))
                .foregroundColor(Color(white: 0.6))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button {
                model.reloadPage()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(white: 0.72))
                    .frame(width: 36, height: 36)
            }
            Menu {
                Button("重新加载") { model.reloadPage() }
                Button("重新登录") { model.relogin() }
                Button("关于") { showAbout = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(Color(white: 0.72))
                    .frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(background)
    }

    private var addressText: String {
        guard let url = model.webView.url, let host = url.host else {
            return "192.168.3.53:3080"
        }
        if let port = url.port {
            return "\(host):\(port)"
        }
        return host
    }

    private var overlay: some View {
        ZStack {
            background.ignoresSafeArea()
            VStack(spacing: 14) {
                switch model.phase {
                case .connecting:
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                    Text("正在进入 DSH…")
                        .font(.system(size: 15))
                        .foregroundColor(Color(white: 0.85))
                case .offline:
                    Text("连接不上 DSH")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                    Text(model.errorText)
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.6))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    HStack(spacing: 12) {
                        overlayButton("重试", filled: true) { model.loadDirect() }
                        overlayButton("重新登录", filled: false) { model.relogin() }
                    }
                    .padding(.top, 6)
                case .loginNeeded:
                    Text("需要登录 DSH")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                    Text(model.errorText)
                        .font(.system(size: 13))
                        .foregroundColor(Color(white: 0.6))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    HStack(spacing: 12) {
                        overlayButton("打开登录入口", filled: true) { model.autoLogin() }
                        overlayButton("重试", filled: false) { model.loadDirect() }
                    }
                    .padding(.top, 6)
                case .web:
                    EmptyView()
                }
            }
        }
    }

    private func overlayButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(filled ? .white : Color(white: 0.75))
                .padding(.horizontal, 18)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(filled ? accent : Color(white: 0.13))
                )
        }
    }
}

struct WebViewHost: UIViewRepresentable {
    let model: BrowserModel

    func makeUIView(context: Context) -> WKWebView {
        model.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
