import Foundation

struct WebDAVConfig: Codable, Equatable {
    var serverURL: String = ""
    var remotePath: String = "GlassMemo"
    var username: String = ""
    var password: String = ""
    var autoSync: Bool = true
    var syncIntervalMinutes: Int = 3
    var allowSelfSignedCert: Bool = true
    var lastSyncAt: Date?

    var isConfigured: Bool {
        let url = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return !url.isEmpty && URL(string: url.hasSuffix("/") ? url : url + "/") != nil
    }

    var displayHost: String {
        guard let url = URL(string: serverURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host else { return "未连接" }
        return host
    }
}

enum KeychainStore {
    private static let service = "com.workbuddy.glassmemo.webdav"
    private static let account = "webdav-password"

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func save(_ password: String) {
        let data = Data(password.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard !password.isEmpty else { return }
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(item as CFDictionary, nil)
    }
}

final class SyncConfigStore {
    private static let key = "glassmemo.webdav.config.v1"

    static func load() -> WebDAVConfig {
        guard let data = UserDefaults.standard.data(forKey: key),
              var cfg = try? JSONDecoder().decode(WebDAVConfig.self, from: data) else {
            return WebDAVConfig()
        }
        cfg.password = KeychainStore.read()
        return cfg
    }

    static func save(_ config: WebDAVConfig) {
        var clean = config
        clean.password = ""
        if let data = try? JSONEncoder().encode(clean) {
            UserDefaults.standard.set(data, forKey: key)
        }
        KeychainStore.save(config.password)
    }
}
