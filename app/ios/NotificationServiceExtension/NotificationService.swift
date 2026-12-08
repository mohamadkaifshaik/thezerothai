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

    /// Acquires an exclusive non-blocking flock on the shared App Group lock file
    /// (bounded retry) so the NSE never races with the foreground Runner process
    /// on SQLite / MLS state, then decrypts the latest preview row using AES-256-GCM
    /// under the Keychain vault key. Falls back cleanly to nil ("New message") on
    /// lock contention, missing key, or undecryptable state.
    private func resolveDecryptedPreview(conversationId: String) -> DecryptedPreview? {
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
            WHERE conversation_id = ? AND state = 'visible' AND deleted_for_me = 0
              AND control_kind = 0 AND content IS NOT NULL
            ORDER BY sort_key DESC LIMIT 1
            """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt else {
            return nil
        }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, (conversationId as NSString).utf8String, -1, nil)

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
            if let text = extractProtoTextField1(from: plaintext), !text.isEmpty {
                return DecryptedPreview(senderName: "", preview: text)
            }
        } catch {
            return nil
        }
        return nil
    }

    /// Minimal zero-dependency proto3 extractor for `MessageContent.text` (field 1, wire type 2).
    private func extractProtoTextField1(from data: Data) -> String? {
        var idx = 0
        let bytes = [UInt8](data)
        while idx < bytes.count {
            let tag = bytes[idx]
            idx += 1
            let fieldNumber = tag >> 3
            let wireType = tag & 0x07
            if wireType == 2 {
                var len = 0
                var shift = 0
                while idx < bytes.count {
                    let b = bytes[idx]
                    idx += 1
                    len |= Int(b & 0x7F) << shift
                    if b < 0x80 { break }
                    shift += 7
                }
                guard idx + len <= bytes.count else { return nil }
                if fieldNumber == 1 {
                    return String(bytes: bytes[idx..<(idx + len)], encoding: .utf8)
                }
                idx += len
            } else {
                // Stop if non-length-delimited field appears before field 1.
                return nil
            }
        }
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
