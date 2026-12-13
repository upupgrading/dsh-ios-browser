import Foundation

/// 只允许访问 DSH 主界面与登录服务；公网链接交给系统 Safari 打开。
enum UrlPolicy {
    static let dshOrigin = "http://192.168.3.53:3080"
    static let loginOrigin = "http://192.168.3.53:8899"
    static let loginUrl = loginOrigin + "/dsh-login"
    static let staticLoginUrl = loginOrigin + "/_tools/dsh-login-53d3621f.html?inline=1"

    static func isHttp(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return scheme == "http" || scheme == "https"
    }

    static func origin(of url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased() else { return nil }
        let port = url.port ?? (scheme == "https" ? 443 : 80)
        return "\(scheme)://\(host):\(port)"
    }

    static func isAllowed(_ url: URL) -> Bool {
        let s = url.absoluteString.lowercased()
        if s == "about:blank" { return true }
        if s.hasPrefix("data:") || s.hasPrefix("blob:") { return true }
        guard isHttp(url) else { return false }
        let o = origin(of: url)
        return o == dshOrigin || o == loginOrigin
    }

    static func isDsh(_ url: URL) -> Bool { origin(of: url) == dshOrigin }
    static func isLogin(_ url: URL) -> Bool { origin(of: url) == loginOrigin }
    static func isLoginPage(_ url: URL) -> Bool { isLogin(url) }
}
