# messaging

Direct messages and group chats, mostly end-to-end encrypted with MLS. The server stores, orders and delivers messages it cannot read. **Read [crypto/README.md](../../../crypto/README.md) before changing anything here.**

| | |
|---|---|
| Service | `dzeroth.messaging.v1.MessagingService`, specified in [messaging.proto](../../../proto/dzeroth/messaging/v1/messaging.proto) |
| Owns (Firestore) | `conversations`, `conversations/{id}/messages`, `conversations/{id}/commits`, `users/{uid}/dmInbox`, `users/{uid}/dmRequests`, `users/{uid}/dmWelcomes`, `groups`, `groupMessages`, `groupCommits`, `groupWelcomes`, `groupWelcomeData`, `groupReads`, `messageArchives` |
| Feature flags named here | `messaging`, `e2ee_required`, `claim_live`, `groups`, `groups_large`, `groups_reset`, `groups_outbox`, `chat_media`, `chat_voice`, `chat_files`, `chat_video`, `message_forward`, `message_pin`, `timer_choices`, `dm_replies`, `dm_post_share`, `dm_share_check`, `android_push_preview`, `inbox_organize`, `history_transfer`, `encrypted_backup`, `dm_suggestions`, `local_voice_transcribe` (nothing here but its name: the app does it alone) |
| In the app | [messages](../../../app/lib/features/messages/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go`, `model.go`, `errors.go`, `repo.go` | Interfaces, documents, refusals, the storage seam |
| `server.go`, `service.go` | Handlers and the flag gate |
| `service_send.go`, `plan.go`, `permission.go`, `post_share.go`, `service_share_check.go` | Sending. `plan.go` decides, as pure code, what one send does. |
| `service_list.go`, `service_messages.go`, `service_accept_delete.go`, `service_message_controls.go`, `service_tombstone_own.go`, `chat_settings.go`, `suggestions.go` | Inbox, reading, requests, edits and timers, "delete for everyone", settings |
| `mls.go`, `mls_header.go`, `service_mls.go`, `service_sync.go`, `caps_after_cut.go` | Encryption for two people: commits, welcomes, catching up |
| `groups_*.go` | Group chats. The names mirror the ones above; `groups_repair.go` and `groups_rejoin.go` are recovery. |
| `chat_media.go`, `archives.go` | Encrypted files, moving history to a new device, encrypted backup |
| `service_realtime.go` | Tickets for the WebSocket (off) |
| `repo_*.go` | Storage |
| `report.go`, `retention.go`, `purge_plaintext.go`, `eraser.go`, `export.go` | Reports, blanking old ciphertext, erasure and export |

<details><summary>RPCs</summary>

- **MessagingService**: SendMessage, CheckPostShare, ListConversations, ListMessages, MarkConversationRead, AcceptMessageRequest, DeleteConversation, ListMessageSuggestions, CommitConversation, ListConversationCommits, ListEpochMessages, ListWelcomes, AckWelcomes, ListMessageTombstones, TombstoneOwnMessage, CreateRealtimeTicket, EditMessage, SetMessageTimer, UpdateChatSettings, CreateGroup, GetGroup, ListGroups, RenameGroup, AddGroupMembers, RemoveGroupMember, SetGroupAdmin, SendGroupMessage, ListGroupMessages, MarkGroupRead, EditGroupMessage, UnsendGroupMessage, CommitGroup, ListGroupCommits, ListGroupWelcomes, AckGroupWelcomes, RejoinGroup, ResetGroupEncryption, UpdateGroupSettings, CreateChatMediaUpload, GetChatMediaDownload, CreateArchiveUpload, OfferArchive, ListArchives, GetArchiveDownload, DeleteArchive, PutBackup, ListBackups

</details>

## Dependencies

- [graph](../graph/README.md): who may message whom
- [identity](../identity/README.md): profiles and message privacy
- [keys](../keys/README.md): which devices a person has
- [posts/text](../posts/README.md): the text rules for plain messages

## How to extend

- **A new per-chat setting:** `chat_settings.go` for one person's view, `groups_settings.go` for a whole group.
- **A new kind of encrypted content:** it lives inside the ciphertext, so it is an app change (`message_content_codec.dart`). The server needs nothing unless it carries a file.
- **Bigger groups:** the limit is `MaxGroupMembers` in `groups_model.go`, with a copy in the app. The cipher suite sets it, not the server.

## Watch out

- The server checks the size and shape of encrypted bytes, and never parses them.
- Where `e2ee_required` is on, plaintext is refused. No change may open another way in.
- Commits are strictly ordered. `STALE_EPOCH` is a normal answer that tells a device to catch up.
- The phase names in `eraser.go` are stored. Never rename or reuse one.
- Logs carry a hash of the conversation, never an id or a word of text.

## See also

- [group-encryption.md](../../../docs/runbooks/group-encryption.md): what each log line means
