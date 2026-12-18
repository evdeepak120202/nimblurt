import Foundation
import Security

extension ProviderClient {
    private struct Credential: Codable {
        var token: String
        var origin: String?

        static func origin(_ url: URL) -> String {
            let scheme = url.scheme?.lowercased() ?? ""
            let port = url.port ?? (scheme == "https" ? 443 : 80)
            return "\(scheme)://\(url.host()?.lowercased() ?? ""):\(port)"
        }
    }

    private static func query(_ id: UUID) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Nimblurt provider keys",
            kSecAttrAccount as String: id.uuidString,
        ]
    }

    private static func check(_ status: OSStatus) throws {
        guard status != errSecSuccess else { return }
        let detail = SecCopyErrorMessageString(status, nil) as String? ?? "Code \(status)"
        throw ProviderError("Keychain could not access the API key. \(detail)")
    }

    static func hasKey(_ id: UUID) -> Bool {
        SecItemCopyMatching(query(id) as CFDictionary, nil) == errSecSuccess
    }

    static func saveKey(_ key: String, for provider: Provider) throws {
        try saveKey(key, for: provider.id, origin: provider.validatedBaseURL())
    }

    static func saveKey(_ key: String, for id: UUID, origin: URL? = nil) throws {
        let token = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = query(id)
        if token.isEmpty {
            let status = SecItemDelete(item as CFDictionary)
            if status != errSecItemNotFound { try check(status) }
            return
        }

        let credential = Credential(token: token, origin: origin.map(Credential.origin))
        let data = try JSONEncoder().encode(credential)
        let attributes = [kSecValueData as String: data]
        let status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var newItem = item
            newItem[kSecValueData as String] = data
            newItem[kSecAttrLabel as String] = "Nimblurt API key"
            try check(SecItemAdd(newItem as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    static func readKey(for provider: Provider) throws -> String {
        var item = query(provider.id)
        item[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(item as CFDictionary, &result)
        if status == errSecItemNotFound { return "" }
        try check(status)
        guard let data = result as? Data,
            let credential = try? JSONDecoder().decode(Credential.self, from: data)
        else {
            throw ProviderError("Re-enter the API key for \(provider.name).")
        }
        if let origin = credential.origin, origin != Credential.origin(try provider.validatedBaseURL()) {
            throw ProviderError(
                "The server address changed. Re-enter the API key or remove the saved key.")
        }
        return credential.token
    }
}
