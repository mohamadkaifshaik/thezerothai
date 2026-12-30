# messages

Direct messages and group chats, encrypted on the device. This is the largest feature. **Read [crypto/README.md](../../../../crypto/README.md) first;** it explains how a message travels and what must never happen.

| | |
|---|---|
| Backend | [messaging](../../../../backend/internal/messaging/README.md), [keys](../../../../backend/internal/keys/README.md) |
| Feature flags named here | `android_push_preview`, `chat_files`, `chat_media`, `chat_video`, `chat_voice`, `claim_live`, `dm_post_share`, `dm_replies`, `dm_share_check`, `dm_suggestions`, `e2ee_dm`, `e2ee_required`, `encrypted_backup`, `groups`, `groups_large`, `groups_outbox`, `groups_reset`, `history_transfer`, `inbox_organize`, `key_prune`, `local_video_captions`, `local_voice_transcribe`, `message_forward`, `message_pin`, `message_search`, `messaging`, `timer_choices` |
| Uses features | [graph](../graph/README.md), [onboarding](../onboarding/README.md), [media](../media/README.md), [beacons](../beacons/README.md), [keys](../keys/README.md), [posts](../posts/README.md), [notifications](../notifications/README.md), [profile](../profile/README.md), [auth](../auth/README.md), [moderation](../moderation/README.md) |
| Used by | [settings](../settings/README.md), [beacons](../beacons/README.md), [notifications](../notifications/README.md), [auth](../auth/README.md), [engagement](../engagement/README.md), [profile](../profile/README.md), [communities](../communities/README.md), [lists](../lists/README.md), `lib/app`, `lib/core` |
| Tests | `app/test/features/messages/` |

## Key files

| Path | Role |
|---|---|
| `data` | `MessagingRepository` (every plain messaging RPC), `MessagingStore` (the local copy), the outbox, polling |
| `data/files`, `data/video`, `data/voice` | Files, video and voice messages, one version per platform |
| `domain` | Rules and models without UI: replies, pins, search, media, flags |
| `domain/e2ee/pipeline` | The entry point of encryption. `encrypted_messaging.dart` is what the screens see; `e2ee_pipeline.dart` runs the parts below. |
| `domain/e2ee/sender`, `domain/e2ee/receiver` | Encrypting and sending; receiving, decrypting, trying again |
| `domain/e2ee/conversation`, `domain/e2ee/group_starter` | The state of one encrypted chat, and starting or resetting it |
| `domain/e2ee/membership`, `domain/e2ee/device` | Which devices belong to a chat, and removing one |
| `domain/e2ee/sync` | When to catch up, and the daily budget for it |
| `domain/e2ee/drafts`, `domain/e2ee/search`, `domain/e2ee` | Drafts and search over encrypted messages, the text in a notification |
| `domain/chat_transcripts.dart`, `data/vault_transcript_store.dart` | Voice messages and videos as text: the work under way, and what is kept in the vault ([how](../../../../docs/design/ON_DEVICE_SPEECH.md)) |
| `domain/history` | Moving messages to a new device, and the encrypted backup |
| `groups` | Group chats, with their own `data/`, `domain/` and `presentation/`. The flag names are in `groups/domain/groups_feature_flag.dart`. |
| `presentation/*.dart`, `presentation/bloc` | The inbox, a conversation, choosing people, sharing a post |
| `presentation/thread`, `presentation/widgets` | The parts of a conversation: rows, bubbles, composer, menus |
| `presentation/e2ee`, `presentation/history` | Encryption status and its wording; the history and backup sheets |

<details><summary>RPCs it calls</summary>

- **MessagingService**: acceptMessageRequest, ackGroupWelcomes, ackWelcomes, addGroupMembers, checkPostShare, commitConversation, commitGroup, createArchiveUpload, createChatMediaUpload, createGroup, deleteArchive, deleteConversation, editGroupMessage, editMessage, getArchiveDownload, getChatMediaDownload, getGroup, listArchives, listBackups, listConversationCommits, listConversations, listEpochMessages, listGroupCommits, listGroupMessages, listGroupWelcomes, listGroups, listMessageSuggestions, listMessageTombstones, listMessages, listWelcomes, markConversationRead, markGroupRead, offerArchive, putBackup, rejoinGroup, removeGroupMember, renameGroup, resetGroupEncryption, sendGroupMessage, sendMessage, setGroupAdmin, setMessageTimer, tombstoneOwnMessage, unsendGroupMessage, updateChatSettings, updateGroupSettings

</details>

## How to extend

- **A new kind of message:** its content in `message_content_codec.dart`, its row in `presentation/thread/`, and what old apps show for it. The server sees only bytes.
- **A new setting of a chat:** `chat_settings.dart`, and `groups_repository.dart` for groups.
- **Text for another kind of attachment:** a `SpeechFlow` from `ChatTranscripts`, and its store takes care of deletion and search.
- **A new RPC:** `MessagingRepository` for two people, `GroupsRepository` for groups.

## Watch out

- Tests in `app/test/guards/` read paths in this folder. If you move a file, check that they still cover it.
- No log, error, address or `toString` may contain message text, ids or keys. A transcript is message text.
- Wording about encryption is approved text (`encryption_copy.dart`). A guard test refuses new claims.
- Two files are named `messages_list_detail.dart`: the rules in `domain/`, the widget in `presentation/`.

## See also

- [group-encryption.md](../../../../docs/runbooks/group-encryption.md)
- `make e2ee-smoke`: two people, three devices, the real API
