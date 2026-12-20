import Foundation
import Observation
import Security

/// The phone's pairing with one AISO server. The token lives in the Keychain, never in plain settings.
@MainActor
@Observable
final class Session {
    private(set) var server: URL?
    private(set) var me: Me?
    var pairingError: String?
    var isPairing = false

    private var token: String?

    init() {
        if let saved = Keychain.read(), let url = URL(string: saved.server) {
            server = url
            token = saved.token
        }
    }

    var isPaired: Bool { server != nil && token != nil }

    var api: APIClient? {
        guard let server, let token else { return nil }
        return APIClient(server: server, token: token)
    }

    var canEdit: Bool { me?.canEdit ?? false }

    /// Pairs from a link such as `aiso://pair?server=https://…&token=aiso_…`.
    func pair(link: String) async {
        guard let components = URLComponents(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme == "aiso", components.host == "pair",
              let server = components.queryItems?.first(where: { $0.name == "server" })?.value,
              let token = components.queryItems?.first(where: { $0.name == "token" })?.value
        else {
            pairingError = "That isn't an AISO pairing link. It starts with aiso://pair."
            return
        }

        await pair(server: server, token: token)
    }

    func pair(server text: String, token: String) async {
        pairingError = nil
        var address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !address.contains("://") { address = "https://" + address }
        while address.hasSuffix("/") { address.removeLast() }
        guard let url = URL(string: address), let scheme = url.scheme, ["https", "http"].contains(scheme), url.host() != nil else {
            pairingError = "Enter the AISO address, e.g. https://aiso.example.com."
            return
        }

        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.hasPrefix("aiso_") else {
            pairingError = "The token starts with aiso_. Copy it again from the Security tab."
            return
        }

        isPairing = true
        defer { isPairing = false }
        do {
            let me: Me = try await APIClient(server: url, token: token).get("/me")
            if !Keychain.save(server: url.absoluteString, token: token) {
                pairingError = "Paired, but the phone's Keychain refused to keep the token, so you'll need to pair again next time."
            }
            self.server = url
            self.token = token
            self.me = me
        } catch {
            pairingError = Self.describe(error)
        }
    }

    func refreshMe() async {
        guard let api else { return }
        do {
            me = try await api.get("/me")
        } catch APIError.signedOut {
            signOut()
        } catch {
            // Offline or the server is restarting: keep the pairing, the screens show their own errors.
        }
    }

    func signOut() {
        Keychain.delete()
        server = nil
        token = nil
        me = nil
    }

    static func describe(_ error: Error) -> String {
        if let error = error as? LocalizedError, let text = error.errorDescription { return text }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch ns.code {
            case NSURLErrorNotConnectedToInternet: return "The phone is offline."
            case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost: return "AISO can't be reached. Is the server (or the demo link) running?"
            case NSURLErrorTimedOut: return "AISO took too long to answer."
            case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasUnknownRoot: return "AISO's certificate isn't trusted by this phone."
            default: break
            }
        }

        return ns.localizedDescription
    }
}

/// One generic-password Keychain item holding the server address and token.
enum Keychain {
    private static let service = "com.aiso.mobile.pairing"

    private struct Saved: Codable {
        let server: String
        let token: String
    }

    @discardableResult
    static func save(server: String, token: String) -> Bool {
        delete()
        guard let data = try? JSONEncoder().encode(Saved(server: server, token: token)) else { return false }
        return SecItemAdd([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData: data,
        ] as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> (server: String, token: String)? {
        var item: CFTypeRef?
        let status = SecItemCopyMatching([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecReturnData: true,
        ] as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        return (saved.server, saved.token)
    }

    static func delete() {
        SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: service] as CFDictionary)
    }
}
