import CryptoKit
import Foundation
import Security
import SQLite3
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

        // Messaging 3.8: only the pushed message's own text is shown. A push without its id (an older server) or a
        // message this device has not decrypted yet keeps the generic text: never an older message's text.
        guard
            let messageId = userInfo["messageId"] as? String,
            isValidConversationId(messageId)
        else {
            contentHandler(mutable)
            return
        }

        if let resolved = resolveDecryptedPreview(conversationId: conversationId, messageId: messageId) {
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

    /// Acquires an exclusive non-blocking flock on the shared App Group lock file
    /// (bounded retry) so the NSE never races with the foreground Runner process
    /// on SQLite / MLS state, then decrypts the latest preview row using AES-256-GCM
    /// under the Keychain vault key. Falls back cleanly to nil ("New message") on
    /// lock contention, missing key, or undecryptable state.
    private func resolveDecryptedPreview(conversationId: String, messageId: String) -> DecryptedPreview? {
        guard
            let containerURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
            ),
            let vaultKeyData = readVaultKeyFromKeychain()
        else {
            return nil
        }

        let lockURL = containerURL.appendingPathComponent("vault.lock")
        let lockFd = open(lockURL.path, O_CREAT | O_RDWR, 0o600)
        guard lockFd >= 0 else { return nil }
        defer {
            flock(lockFd, LOCK_UN)
            close(lockFd)
        }

        // Bounded non-blocking lock acquisition (up to ~3 seconds).
        var locked = false
        for _ in 0..<60 {
            if flock(lockFd, LOCK_EX | LOCK_NB) == 0 {
                locked = true
                break
            }
            usleep(50_000) // 50 ms
        }
        guard locked else { return nil }

        let vaultDBURL = containerURL.appendingPathComponent("vault.sqlite")
        guard FileManager.default.fileExists(atPath: vaultDBURL.path) else {
            return nil
        }

        var db: OpaquePointer?
        guard sqlite3_open_v2(vaultDBURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let db = db else {
            if let db = db { sqlite3_close(db) }
            return nil
        }
        defer { sqlite3_close(db) }

        let sql = """
            SELECT message_id, content FROM vault_messages
            WHERE conversation_id = ? AND message_id = ? AND state = 'visible' AND deleted_for_me = 0
              AND control_kind = 0 AND content IS NOT NULL
            LIMIT 1
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt else {
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, (conversationId as NSString).utf8String, -1, nil)
        sqlite3_bind_text(stmt, 2, (messageId as NSString).utf8String, -1, nil)

        guard sqlite3_step(stmt) == SQLITE_ROW,
              let msgIdCStr = sqlite3_column_text(stmt, 0),
              let blobPtr = sqlite3_column_blob(stmt, 1) else {
            return nil
        }
        let messageId = String(cString: msgIdCStr)
        let blobLen = Int(sqlite3_column_bytes(stmt, 1))
        guard blobLen > 28 else { return nil } // 12B nonce + 16B tag minimum
        let sealed = Data(bytes: blobPtr, count: blobLen)

        // VaultCipher AAD: "vault_messages.content|<len:convId><len:msgId>"
        let rowKey = "\(conversationId.utf16.count):\(conversationId)\(messageId.utf16.count):\(messageId)"
        let aad = Data("vault_messages.content|\(rowKey)".utf8)
        let symmetricKey = SymmetricKey(data: vaultKeyData)

        do {
            let nonce = try AES.GCM.Nonce(data: sealed.prefix(12))
            let ciphertext = sealed.dropFirst(12).dropLast(16)
            let tag = sealed.suffix(16)
            let box = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
            let plaintext = try AES.GCM.open(box, using: symmetricKey, authenticating: aad)
            guard let fields = scanMessageContent(plaintext) else { return nil }
            let text = fields.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if fields.hasPhoto {
                // An encrypted photo (MessageContent.media, field 14): its caption, or "Photo".
                return DecryptedPreview(senderName: "", preview: "📷 " + (text.isEmpty ? "Photo" : text))
            }
            if !text.isEmpty {
                return DecryptedPreview(senderName: "", preview: text)
            }
        } catch {
            return nil
        }
        return nil
    }

    /// A zero-dependency scan of the top level of `MessageContent`: the text (field 1) and whether a photo (field 14)
    /// is present. Every wire type is skipped properly; nil on malformed bytes.
    private func scanMessageContent(_ data: Data) -> (text: String, hasPhoto: Bool)? {
        let bytes = [UInt8](data)
        var idx = 0
        func varint() -> UInt64? {
            var value: UInt64 = 0
            var shift: UInt64 = 0
            while idx < bytes.count && shift < 64 {
                let b = bytes[idx]
                idx += 1
                value |= UInt64(b & 0x7F) << shift
                if b < 0x80 { return value }
                shift += 7
            }
            return nil
        }
        var text = ""
        var hasPhoto = false
        while idx < bytes.count {
            guard let tag = varint() else { return nil }
            let field = tag >> 3
            switch tag & 0x07 {
            case 0:
                guard varint() != nil else { return nil }
            case 1:
                guard idx + 8 <= bytes.count else { return nil }
                idx += 8
            case 5:
                guard idx + 4 <= bytes.count else { return nil }
                idx += 4
            case 2:
                guard let len64 = varint(), len64 <= UInt64(bytes.count - idx) else { return nil }
                let len = Int(len64)
                if field == 1 {
                    text = String(decoding: bytes[idx..<(idx + len)], as: UTF8.self)
                } else if field == 14 {
                    hasPhoto = true
                }
                idx += len
            default:
                return nil
            }
        }
        return (text, hasPhoto)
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
