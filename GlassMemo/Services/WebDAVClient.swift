import CommonCrypto
import Foundation

struct RemoteFile {
    let name: String
    let etag: String?
    let lastModified: String?
    let size: Int?
}

enum WebDAVError: LocalizedError {
    case invalidURL
    case unauthorized(String)
    case http(Int, String)
    case preconditionFailed
    case transport(String)
    case parse(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "服务器地址无效，请检查是否以 http:// 或 https:// 开头"
        case .unauthorized(let msg): return msg
        case .http(let code, let msg): return "服务器返回 \(code)：\(msg)"
        case .preconditionFailed: return "远端文件已被其他设备修改，已保留冲突副本"
        case .transport(let msg): return "连接失败：\(msg)，请检查网络或服务器地址"
        case .parse(let msg): return "服务器响应解析失败：\(msg)"
        }
    }
}

/// 纯 Foundation WebDAV 客户端：PROPFIND / GET / PUT / DELETE / MKCOL，支持 Basic 与 Digest 认证
final class WebDAVClient {
    let config: WebDAVConfig
    private let session: URLSession
    private let sessionDelegate: TrustDelegate
    private var lastAuth: String?

    init(config: WebDAVConfig) {
        self.config = config
        self.sessionDelegate = TrustDelegate(allowSelfSigned: config.allowSelfSignedCert)
        self.session = URLSession(configuration: .default, delegate: sessionDelegate, delegateQueue: nil)
    }

    deinit { session.invalidateAndCancel() }

    // MARK: - 公开接口

    func testConnection() async throws -> [RemoteFile] {
        try await listFiles()
    }

    func listFiles() async throws -> [RemoteFile] {
        guard let url = Self.makeURL(config: config) else { throw WebDAVError.invalidURL }
        let body = Self.propfindBody.data(using: .utf8)
        do {
            let (data, response) = try await perform("PROPFIND", url: url, body: body, headers: [
                "Depth": "1",
                "Content-Type": "application/xml; charset=utf-8",
            ])
            guard (200...299).contains(response.statusCode) else {
                throw WebDAVError.http(response.statusCode, Self.statusText(response.statusCode))
            }
            let parser = PropfindParser()
            guard parser.parse(data: data) else { throw WebDAVError.parse("无法读取目录列表 XML") }
            return parser.files
        } catch WebDAVError.http(404, _) {
            let (_, mk) = try await perform("MKCOL", url: url)
            guard (200...299).contains(mk.statusCode) || mk.statusCode == 405 else {
                throw WebDAVError.http(mk.statusCode, "无法创建远程目录")
            }
            return []
        }
    }

    func fetch(name: String) async throws -> (Data, String?) {
        let url = try fileURL(name)
        let (data, response) = try await perform("GET", url: url)
        guard (200...299).contains(response.statusCode) else {
            throw WebDAVError.http(response.statusCode, Self.statusText(response.statusCode))
        }
        return (data, Self.etag(from: response))
    }

    func upload(name: String, data: Data, etag: String?) async throws -> String? {
        let url = try fileURL(name)
        var headers = ["Content-Type": "text/markdown; charset=utf-8"]
        if let etag, !etag.isEmpty {
            headers["If-Match"] = etag
        } else {
            headers["If-None-Match"] = "*"
        }
        let (_, response) = try await perform("PUT", url: url, body: data, headers: headers)
        if response.statusCode == 412 { throw WebDAVError.preconditionFailed }
        if response.statusCode == 404, etag != nil {
            return try await upload(name: name, data: data, etag: nil)
        }
        guard (200...299).contains(response.statusCode) else {
            throw WebDAVError.http(response.statusCode, Self.statusText(response.statusCode))
        }
        if let e = Self.etag(from: response) { return e }
        if let e = await fetchETag(name: name) { return e }
        return "\"local-\(data.count)-\(Int(Date().timeIntervalSince1970))\""
    }

    func delete(name: String, etag: String?) async throws {
        let url = try fileURL(name)
        var headers: [String: String] = [:]
        if let etag, !etag.isEmpty { headers["If-Match"] = etag }
        let (_, response) = try await perform("DELETE", url: url, headers: headers)
        if response.statusCode == 404 || (200...299).contains(response.statusCode) { return }
        if response.statusCode == 412 { throw WebDAVError.preconditionFailed }
        throw WebDAVError.http(response.statusCode, Self.statusText(response.statusCode))
    }

    // MARK: - URL 构造

    private func fileURL(_ name: String) throws -> URL {
        guard let url = Self.makeURL(config: config, file: name) else { throw WebDAVError.invalidURL }
        return url
    }

    static func makeURL(config: WebDAVConfig, file: String? = nil) -> URL? {
        let raw = config.serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let base = raw.hasSuffix("/") ? raw : raw + "/"
        let folder = config.remotePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var path = base
        if !folder.isEmpty {
            path += encodePath(folder) + "/"
        }
        if let file, !file.isEmpty {
            path += encodePath(file)
        }
        return URL(string: path)
    }

    private static func encodePath(_ s: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "%?#[ ]")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private static let propfindBody = """
    <?xml version="1.0" encoding="utf-8"?>
    <D:propfind xmlns:D="DAV:"><D:prop>
    <D:displayname/><D:getetag/><D:getlastmodified/><D:getcontentlength/><D:resourcetype/>
    </D:prop></D:propfind>
    """

    // MARK: - 请求与认证

    private func perform(_ method: String, url: URL, body: Data? = nil, headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        let (firstData, firstResponse) = try await sendOnce(method, url: url, body: body, headers: headers, auth: lastAuth)
        if firstResponse.statusCode == 401,
           let www = firstResponse.value(forHTTPHeaderField: "WWW-Authenticate"),
           !config.username.isEmpty {
            guard let auth = authHeader(for: method, url: url, challenge: www) else {
                throw WebDAVError.unauthorized("服务器要求登录，但认证方式暂不受支持")
            }
            lastAuth = auth
            let (retryData, retryResponse) = try await sendOnce(method, url: url, body: body, headers: headers, auth: auth)
            if retryResponse.statusCode == 401 {
                lastAuth = nil
                throw WebDAVError.unauthorized("用户名或应用密码不正确，请检查 WebDAV 设置")
            }
            return (retryData, retryResponse)
        }
        return (firstData, firstResponse)
    }

    private func sendOnce(_ method: String, url: URL, body: Data?, headers: [String: String], auth: String?) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 25
        request.setValue("GlassMemo/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        if let auth { request.setValue(auth, forHTTPHeaderField: "Authorization") }
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        request.httpBody = body
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw WebDAVError.transport("响应不是 HTTP")
            }
            return (data, http)
        } catch let e as WebDAVError {
            throw e
        } catch {
            throw WebDAVError.transport(error.localizedDescription)
        }
    }

    private func authHeader(for method: String, url: URL, challenge: String) -> String? {
        let lower = challenge.lowercased()
        if lower.hasPrefix("basic") {
            let raw = "\(config.username):\(config.password)"
            return "Basic " + Data(raw.utf8).base64EncodedString()
        }
        guard let d = DigestChallenge.parse(challenge) else { return nil }
        let uri = url.path + (url.query.map { "?" + $0 } ?? "")
        let ha1 = md5Hex("\(config.username):\(d.realm):\(config.password)")
        let ha2 = md5Hex("\(method):\(uri)")
        let nc = "00000001"
        let cnonce = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16))
        if !d.qop.isEmpty {
            let response = md5Hex("\(ha1):\(d.nonce):\(nc):\(cnonce):\(d.qop):\(ha2)")
            var h = "Digest username=\"\(escape(config.username))\", realm=\"\(escape(d.realm))\", nonce=\"\(escape(d.nonce))\", uri=\"\(escape(uri))\", qop=\(d.qop), nc=\(nc), cnonce=\"\(cnonce)\", response=\"\(response)\""
            if let opaque = d.opaque { h += ", opaque=\"\(escape(opaque))\"" }
            return h
        } else {
            let response = md5Hex("\(ha1):\(d.nonce):\(ha2)")
            return "Digest username=\"\(escape(config.username))\", realm=\"\(escape(d.realm))\", nonce=\"\(escape(d.nonce))\", uri=\"\(escape(uri))\", response=\"\(response)\""
        }
    }

    private func escape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func md5Hex(_ s: String) -> String {
        let data = Data(s.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes { buf in
            _ = CC_MD5(buf.baseAddress, CC_LONG(data.count), &digest)
        }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func fetchETag(name: String) async -> String? {
        let url = (try? fileURL(name))
        if let url, let (_, resp) = try? await perform("HEAD", url: url), let e = Self.etag(from: resp) {
            return e
        }
        if let files = try? await listFiles(), let f = files.first(where: { $0.name == name }) {
            return f.etag
        }
        return nil
    }

    private static func etag(from response: HTTPURLResponse) -> String? {
        for (k, v) in response.allHeaderFields {
            if (k as? String)?.lowercased() == "etag", let value = v as? String, !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static func statusText(_ code: Int) -> String {
        switch code {
        case 401: return "认证失败，请检查应用密码"
        case 403: return "没有权限访问该目录"
        case 404: return "目录或文件不存在"
        case 405: return "服务器不支持该操作"
        case 412: return "远端已被修改"
        case 500...599: return "服务器暂时不可用"
        default: return "请稍后重试"
        }
    }

    // MARK: - Digest Challenge 解析

    private struct DigestChallenge {
        var realm = ""
        var nonce = ""
        var qop = ""
        var opaque: String?
        var algorithm = "MD5"

        static func parse(_ header: String) -> DigestChallenge? {
            guard header.lowercased().hasPrefix("digest") else { return nil }
            var c = DigestChallenge()
            let body = String(header.dropFirst(6))
            for part in splitChallenge(body) {
                guard let eq = part.firstIndex(of: "=") else { continue }
                let key = part[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
                var val = part[part.index(after: eq)...].trimmingCharacters(in: .whitespaces)
                if val.hasPrefix("\""), val.hasSuffix("\""), val.count >= 2 {
                    val = String(val.dropFirst().dropLast())
                }
                switch key {
                case "realm": c.realm = val
                case "nonce": c.nonce = val
                case "qop": c.qop = val.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.first { $0 == "auth" } ?? ""
                case "opaque": c.opaque = val
                case "algorithm": c.algorithm = val
                default: break
                }
            }
            return c.nonce.isEmpty ? nil : c
        }

        private static func splitChallenge(_ s: String) -> [String] {
            var parts: [String] = []
            var current = ""
            var quoted = false
            for ch in s {
                if ch == "\"" { quoted.toggle() }
                if ch == ",", !quoted {
                    parts.append(current)
                    current = ""
                } else {
                    current.append(ch)
                }
            }
            if !current.isEmpty { parts.append(current) }
            return parts
        }
    }

    // MARK: - URLSession 自签名证书处理

    private final class TrustDelegate: NSObject, URLSessionDelegate {
        let allowSelfSigned: Bool
        init(allowSelfSigned: Bool) { self.allowSelfSigned = allowSelfSigned }

        func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            if allowSelfSigned, challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
               let trust = challenge.protectionSpace.serverTrust {
                completionHandler(.useCredential, URLCredential(trust: trust))
            } else {
                completionHandler(.performDefaultHandling, nil)
            }
        }
    }

    // MARK: - PROPFIND XML 解析

    private final class PropfindParser: NSObject, XMLParserDelegate {
        var files: [RemoteFile] = []
        private var inResponse = false
        private var inResourceType = false
        private var isCollection = false
        private var currentElement = ""
        private var currentHref = ""
        private var currentETag = ""
        private var currentModified = ""
        private var currentLength: Int?

        func parse(data: Data) -> Bool {
            let parser = XMLParser(data: data)
            parser.delegate = self
            return parser.parse()
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let n = elementName.lowercased()
            currentElement = n
            if n == "response" || n.hasSuffix(":response") {
                inResponse = true
                currentHref = ""; currentETag = ""; currentModified = ""; currentLength = nil; isCollection = false
            } else if inResponse && (n == "resourcetype" || n.hasSuffix(":resourcetype")) {
                inResourceType = true
            } else if inResourceType && (n == "collection" || n.hasSuffix(":collection")) {
                isCollection = true
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard inResponse else { return }
            if currentElement == "href" || currentElement.hasSuffix(":href") { currentHref += string }
            else if currentElement == "getetag" || currentElement.hasSuffix(":getetag") { currentETag += string }
            else if currentElement == "getlastmodified" || currentElement.hasSuffix(":getlastmodified") { currentModified += string }
            else if currentElement == "getcontentlength" || currentElement.hasSuffix(":getcontentlength") {
                currentLength = Int(string.trimmingCharacters(in: .whitespacesAndNewlines)) ?? currentLength
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let n = elementName.lowercased()
            if n == "resourcetype" || n.hasSuffix(":resourcetype") { inResourceType = false }
            if n == "response" || n.hasSuffix(":response") {
                if !isCollection, let fileName = Self.fileName(fromHref: currentHref) {
                    let etag = currentETag.trimmingCharacters(in: .whitespacesAndNewlines)
                    let mod = currentModified.trimmingCharacters(in: .whitespacesAndNewlines)
                    let fallback = mod.isEmpty ? nil : "lm:\(mod):\(currentLength ?? 0)"
                    files.append(RemoteFile(name: fileName, etag: etag.isEmpty ? fallback : etag,
                                            lastModified: mod.isEmpty ? nil : mod, size: currentLength))
                }
                inResponse = false
            }
        }

        private static func fileName(fromHref href: String) -> String? {
            let decoded = href.trimmingCharacters(in: .whitespacesAndNewlines).removingPercentEncoding ?? href
            guard let last = decoded.split(separator: "/").last else { return nil }
            let name = String(last)
            return name.lowercased().hasSuffix(".md") ? name : nil
        }
    }
}
