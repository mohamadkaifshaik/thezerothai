import Foundation
import Security
import UserNotifications

/// iOS Notification Service Extension for locally decrypted E2EE direct-message notifications.
///
/// Invoked by iOS when APNs delivers a `TypeMessage` push with `mutable-content: 1`
/// (`backend/internal/notifications/fcm.go`). Shares the App Group container
/// (`group.com.dzeroth.dzeroth`) and Keychain access group (`com.dzeroth.dzeroth.vault`)
/// with the main Runner app so it can access the encrypted local vault while locked
/// (after first unlock: `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
final class NotificationService: UNNotificationServiceExtension {

    private static let appGroupIdentifier = "group.com.dzeroth.dzeroth"
    private static let vaultKeychainService = "com.dzeroth.dzeroth.vault"
    private static let vaultKeychainAccount = "vault_data_key"
    private static let conversationIdRegex = try! NSRegularExpression(pattern: "^[0-9a-f]{32}$")

    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var bestAttemptContent: UNMutableNotificationContent?

    override func didReceive(
        _ request: UNNotificationRequest,
        withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
    ) {
        self.contentHandler = contentHandler
        guard let mutable = request.content.mutableCopy() as? UNMutableNotificationContent else {
            contentHandler(request.content)
            return
        }
        self.bestAttemptContent = mutable

        let userInfo = request.content.userInfo
        guard
            let type = userInfo["type"] as? String,
            type == "message",
            let conversationId = userInfo["conversationId"] as? String,
            isValidConversationId(conversationId)
        else {
            contentHandler(mutable)
            return
        }

        // Group notifications per conversation in Notification Center.
        mutable.threadIdentifier = conversationId

        if let resolved = resolveDecryptedPreview(conversationId: conversationId) {
            if !resolved.senderName.isEmpty {
                mutable.title = resolved.senderName
            }
            if !resolved.preview.isEmpty {
                mutable.body = resolved.preview
            }
        }

        contentHandler(mutable)
    }

    override func serviceExtensionTimeWillExpire() {
        // Always deliver the best attempt (falls back cleanly to "New message").
        if let contentHandler = contentHandler, let bestAttemptContent = bestAttemptContent {
            contentHandler(bestAttemptContent)
        }
    }

    private func isValidConversationId(_ id: String) -> Bool {
        let range = NSRange(location: 0, length: id.utf16.count)
        return Self.conversationIdRegex.firstMatch(in: id, options: [], range: range) != nil
    }

    private struct DecryptedPreview {
        let senderName: String
        let preview: String
    }

    /// Reads the shared App Group container and Keychain vault key to decrypt the latest
    /// message preview for [conversationId]. Returns nil (safe fallback to "New message")
    /// when the App Group vault or iOS `dzmls` staticlib is not yet available.
    private func resolveDecryptedPreview(conversationId: String) -> DecryptedPreview? {
        guard
            let containerURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
            ),
            let _ = readVaultKeyFromKeychain()
        else {
            return nil
        }

        let vaultDBURL = containerURL.appendingPathComponent("vault.sqlite")
        guard FileManager.default.fileExists(atPath: vaultDBURL.path) else {
            return nil
        }

        // Once `app/rust` is compiled as an iOS staticlib (`aarch64-apple-ios`),
        // invoke `dzmls` FFI here to open the latest sealed message row for
        // `conversationId` and return `DecryptedPreview(senderName:preview:)`.
        return nil
    }

    private func readVaultKeyFromKeychain() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.vaultKeychainService,
            kSecAttrAccount as String: Self.vaultKeychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, data.count == 32 else {
            return nil
        }
        return data
    }
}
