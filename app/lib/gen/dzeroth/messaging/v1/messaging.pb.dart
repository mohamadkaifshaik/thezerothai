// This is a generated file - do not edit.
//
// Generated from dzeroth/messaging/v1/messaging.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as $0;

import '../../beacons/v1/beacons.pbenum.dart' as $3;
import '../../common/v1/common.pb.dart' as $1;
import '../../posts/v1/posts.pb.dart' as $2;
import 'messaging.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'messaging.pbenum.dart';

/// The caller's own settings of a chat (UpdateChatSettings). Unset on a row = not reported ("inbox_organize" is off for
/// the caller, or the answer does not carry it): keep what is cached.
class ChatSettings extends $pb.GeneratedMessage {
  factory ChatSettings({
    $core.bool? pinned,
    $core.bool? archived,
    $core.bool? muted,
    $0.Timestamp? mutedUntil,
  }) {
    final result = ChatSettings._();
    if (pinned != null) result.pinned = pinned;
    if (archived != null) result.archived = archived;
    if (muted != null) result.muted = muted;
    if (mutedUntil != null) result.mutedUntil = mutedUntil;
    return result;
  }

  ChatSettings._();

  factory ChatSettings.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChatSettings()..mergeFromBuffer(data, registry);
  factory ChatSettings.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChatSettings()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChatSettings',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ChatSettings.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'pinned')
    ..aOB(2, _omitFieldNames ? '' : 'archived')
    ..aOB(3, _omitFieldNames ? '' : 'muted')
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'mutedUntil',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChatSettings clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChatSettings copyWith(void Function(ChatSettings) updates) =>
      super.copyWith((message) => updates(message as ChatSettings))
          as ChatSettings;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ChatSettings() / ChatSettings.new instead')
  static ChatSettings create() => ChatSettings._();
  static $pb.GeneratedMessage $_createMessage() => ChatSettings._();
  @$core.override
  ChatSettings createEmptyInstance() => ChatSettings._();
  @$core.pragma('dart2js:noInline')
  static ChatSettings getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ChatSettings>(
          ChatSettings.$_createMessage);
  static ChatSettings? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get pinned => $_getBF(0);
  @$pb.TagNumber(1)
  set pinned($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPinned() => $_has(0);
  @$pb.TagNumber(1)
  void clearPinned() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get archived => $_getBF(1);
  @$pb.TagNumber(2)
  set archived($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasArchived() => $_has(1);
  @$pb.TagNumber(2)
  void clearArchived() => $_clearField(2);

  /// Muted by the caller. With muted_until set it ends by itself then; without it, only when the caller ends it.
  @$pb.TagNumber(3)
  $core.bool get muted => $_getBF(2);
  @$pb.TagNumber(3)
  set muted($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMuted() => $_has(2);
  @$pb.TagNumber(3)
  void clearMuted() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get mutedUntil => $_getN(3);
  @$pb.TagNumber(4)
  set mutedUntil($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMutedUntil() => $_has(3);
  @$pb.TagNumber(4)
  void clearMutedUntil() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureMutedUntil() => $_ensure(3);
}

class Conversation extends $pb.GeneratedMessage {
  factory Conversation({
    $core.String? id,
    ConversationKind? kind,
    $1.AuthorSnapshot? peer,
    ConversationState? state,
    Folder? folder,
    MessagePreview? lastMessage,
    $fixnum.Int64? unreadCount,
    $core.bool? canReply,
    $core.bool? silent,
    $0.Timestamp? updatedAt,
    $0.Timestamp? peerReadAt,
    ConversationEncryption? encryption,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $fixnum.Int64? messageTtlSeconds,
    ChatSettings? settings,
  }) {
    final result = Conversation._();
    if (id != null) result.id = id;
    if (kind != null) result.kind = kind;
    if (peer != null) result.peer = peer;
    if (state != null) result.state = state;
    if (folder != null) result.folder = folder;
    if (lastMessage != null) result.lastMessage = lastMessage;
    if (unreadCount != null) result.unreadCount = unreadCount;
    if (canReply != null) result.canReply = canReply;
    if (silent != null) result.silent = silent;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (peerReadAt != null) result.peerReadAt = peerReadAt;
    if (encryption != null) result.encryption = encryption;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (messageTtlSeconds != null) result.messageTtlSeconds = messageTtlSeconds;
    if (settings != null) result.settings = settings;
    return result;
  }

  Conversation._();

  factory Conversation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Conversation()..mergeFromBuffer(data, registry);
  factory Conversation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Conversation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Conversation',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Conversation.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<ConversationKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: ConversationKind.values)
    ..aOM<$1.AuthorSnapshot>(3, _omitFieldNames ? '' : 'peer',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aE<ConversationState>(4, _omitFieldNames ? '' : 'state',
        enumValues: ConversationState.values)
    ..aE<Folder>(5, _omitFieldNames ? '' : 'folder', enumValues: Folder.values)
    ..aOM<MessagePreview>(6, _omitFieldNames ? '' : 'lastMessage',
        subBuilder: MessagePreview.$_createMessage)
    ..aInt64(7, _omitFieldNames ? '' : 'unreadCount')
    ..aOB(8, _omitFieldNames ? '' : 'canReply')
    ..aOB(9, _omitFieldNames ? '' : 'silent')
    ..aOM<$0.Timestamp>(10, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(11, _omitFieldNames ? '' : 'peerReadAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<ConversationEncryption>(12, _omitFieldNames ? '' : 'encryption',
        enumValues: ConversationEncryption.values)
    ..a<$fixnum.Int64>(
        13, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        14, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(15, _omitFieldNames ? '' : 'messageTtlSeconds')
    ..aOM<ChatSettings>(16, _omitFieldNames ? '' : 'settings',
        subBuilder: ChatSettings.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Conversation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Conversation copyWith(void Function(Conversation) updates) =>
      super.copyWith((message) => updates(message as Conversation))
          as Conversation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Conversation() / Conversation.new instead')
  static Conversation create() => Conversation._();
  static $pb.GeneratedMessage $_createMessage() => Conversation._();
  @$core.override
  Conversation createEmptyInstance() => Conversation._();
  @$core.pragma('dart2js:noInline')
  static Conversation getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Conversation>(
          Conversation.$_createMessage);
  static Conversation? _defaultInstance;

  /// 32 lower-case hex, opaque.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  ConversationKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(ConversationKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// The other participant. From the caller's entry (refreshed on every message either way) in ListConversations, and
  /// live from the identity directory (60 s) in ListMessages, except that a peer who blocked the caller is the entry's
  /// frozen snapshot there. A peer who deleted the account reads "Deleted account".
  @$pb.TagNumber(3)
  $1.AuthorSnapshot get peer => $_getN(2);
  @$pb.TagNumber(3)
  set peer($1.AuthorSnapshot value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPeer() => $_has(2);
  @$pb.TagNumber(3)
  void clearPeer() => $_clearField(3);
  @$pb.TagNumber(3)
  $1.AuthorSnapshot ensurePeer() => $_ensure(2);

  /// ListConversations: from the caller's entry. A REQUESTS row is REQUEST; an INBOX row is REQUEST for a request the caller sent
  /// that the peer has not accepted yet, else ACCEPTED. SendMessage and ListMessages: from the
  /// conversation (ListMessages through the 60 s instance copy, so up to 60 s behind an accept made on another instance).
  @$pb.TagNumber(4)
  ConversationState get state => $_getN(3);
  @$pb.TagNumber(4)
  set state(ConversationState value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasState() => $_has(3);
  @$pb.TagNumber(4)
  void clearState() => $_clearField(4);

  /// The folder of the caller's entry.
  @$pb.TagNumber(5)
  Folder get folder => $_getN(4);
  @$pb.TagNumber(5)
  set folder(Folder value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasFolder() => $_has(4);
  @$pb.TagNumber(5)
  void clearFolder() => $_clearField(5);

  @$pb.TagNumber(6)
  MessagePreview get lastMessage => $_getN(5);
  @$pb.TagNumber(6)
  set lastMessage(MessagePreview value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasLastMessage() => $_has(5);
  @$pb.TagNumber(6)
  void clearLastMessage() => $_clearField(6);
  @$pb.TagNumber(6)
  MessagePreview ensureLastMessage() => $_ensure(5);

  /// Unread messages for the caller. Does not grow while silent. In ListMessages it is filled on the first page only
  /// (not on a since or older page), from the caller's own entry; 0 is authoritative there (read elsewhere, or no entry),
  /// except for up to 60 s after a request was accepted on another server instance: its cached copy of the conversation
  /// can still point at the Requests entry, the read misses and answers 0.
  @$pb.TagNumber(7)
  $fixnum.Int64 get unreadCount => $_getI64(6);
  @$pb.TagNumber(7)
  set unreadCount($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasUnreadCount() => $_has(6);
  @$pb.TagNumber(7)
  void clearUnreadCount() => $_clearField(7);

  /// False when either side blocks the other or the peer deleted the account: the thread is read-only but can still be
  /// reported. Show no composer.
  @$pb.TagNumber(8)
  $core.bool get canReply => $_getBF(7);
  @$pb.TagNumber(8)
  set canReply($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasCanReply() => $_has(7);
  @$pb.TagNumber(8)
  void clearCanReply() => $_clearField(8);

  /// True when the caller muted the peer: messages arrive without a push or an unread increment (F9). In ListMessages
  /// it is filled on the first page only, from the caller's own entry.
  @$pb.TagNumber(9)
  $core.bool get silent => $_getBF(8);
  @$pb.TagNumber(9)
  set silent($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasSilent() => $_has(8);
  @$pb.TagNumber(9)
  void clearSilent() => $_clearField(9);

  /// Last activity on the caller's entry; the ListConversations sort key.
  @$pb.TagNumber(10)
  $0.Timestamp get updatedAt => $_getN(9);
  @$pb.TagNumber(10)
  set updatedAt($0.Timestamp value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasUpdatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearUpdatedAt() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.Timestamp ensureUpdatedAt() => $_ensure(9);

  /// When the peer last marked this conversation read, if both of you have read receipts on (F3); unset otherwise.
  /// Messages with created_at at or before it are seen. ListMessages first page only (one extra read of the peer's own
  /// entry; a since or older page and every ListConversations row leave it unset, so polls stay free): re-open or
  /// refresh the thread to update it. Unset when FEATURE_READ_RECEIPTS is off for the caller, when either side has the
  /// setting off (reciprocal: your own off hides it at once on the serving instance, the peer's within the 60 s profile
  /// cache), when the peer never read with receipts on, when either side blocks the other, when the peer is gone, and
  /// while the conversation is a request the peer has not accepted.
  @$pb.TagNumber(11)
  $0.Timestamp get peerReadAt => $_getN(10);
  @$pb.TagNumber(11)
  set peerReadAt($0.Timestamp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasPeerReadAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearPeerReadAt() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Timestamp ensurePeerReadAt() => $_ensure(10);

  /// NONE for a plaintext conversation, MLS for an encrypted one: on every SendMessage response (a plaintext send
  /// included) and on a ListMessages first or older page (from the conversation; ListMessages through the 60 s instance
  /// copy). UNSPECIFIED where the conversation's own value is not read: every ListConversations row and a ListMessages
  /// since response (conversation unset there). MLS => send only ciphertext.
  @$pb.TagNumber(12)
  ConversationEncryption get encryption => $_getN(11);
  @$pb.TagNumber(12)
  set encryption(ConversationEncryption value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasEncryption() => $_has(11);
  @$pb.TagNumber(12)
  void clearEncryption() => $_clearField(12);

  /// MLS only (0 otherwise), set where encryption is set: the current pair as of this response. It can be up to 60 s
  /// behind on ListMessages; the authoritative current pair is ListConversationCommits (or a STALE_EPOCH answer).
  @$pb.TagNumber(13)
  $fixnum.Int64 get mlsGeneration => $_getI64(12);
  @$pb.TagNumber(13)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasMlsGeneration() => $_has(12);
  @$pb.TagNumber(13)
  void clearMlsGeneration() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get mlsEpoch => $_getI64(13);
  @$pb.TagNumber(14)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasMlsEpoch() => $_has(13);
  @$pb.TagNumber(14)
  void clearMlsEpoch() => $_clearField(14);

  /// The disappearing-messages timer of a plaintext conversation in seconds (SetMessageTimer), 0 when off. Set where
  /// encryption is set (a SendMessage response, a ListMessages first or older page); always 0 for an encrypted
  /// conversation, whose timer lives inside the encryption.
  @$pb.TagNumber(15)
  $fixnum.Int64 get messageTtlSeconds => $_getI64(14);
  @$pb.TagNumber(15)
  set messageTtlSeconds($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasMessageTtlSeconds() => $_has(14);
  @$pb.TagNumber(15)
  void clearMessageTtlSeconds() => $_clearField(15);

  /// On every ListConversations row and a ListMessages first page.
  @$pb.TagNumber(16)
  ChatSettings get settings => $_getN(15);
  @$pb.TagNumber(16)
  set settings(ChatSettings value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasSettings() => $_has(15);
  @$pb.TagNumber(16)
  void clearSettings() => $_clearField(16);
  @$pb.TagNumber(16)
  ChatSettings ensureSettings() => $_ensure(15);
}

/// The last message of a conversation as shown in the list.
class MessagePreview extends $pb.GeneratedMessage {
  factory MessagePreview({
    $core.String? snippet,
    $core.bool? fromSelf,
    MessageState? state,
    $0.Timestamp? createdAt,
    $core.bool? sharedPost,
    $core.bool? encrypted,
  }) {
    final result = MessagePreview._();
    if (snippet != null) result.snippet = snippet;
    if (fromSelf != null) result.fromSelf = fromSelf;
    if (state != null) result.state = state;
    if (createdAt != null) result.createdAt = createdAt;
    if (sharedPost != null) result.sharedPost = sharedPost;
    if (encrypted != null) result.encrypted = encrypted;
    return result;
  }

  MessagePreview._();

  factory MessagePreview.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessagePreview()..mergeFromBuffer(data, registry);
  factory MessagePreview.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessagePreview()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessagePreview',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessagePreview.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'snippet')
    ..aOB(2, _omitFieldNames ? '' : 'fromSelf')
    ..aE<MessageState>(3, _omitFieldNames ? '' : 'state',
        enumValues: MessageState.values)
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(5, _omitFieldNames ? '' : 'sharedPost')
    ..aOB(6, _omitFieldNames ? '' : 'encrypted')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessagePreview clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessagePreview copyWith(void Function(MessagePreview) updates) =>
      super.copyWith((message) => updates(message as MessagePreview))
          as MessagePreview;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessagePreview() / MessagePreview.new instead')
  static MessagePreview create() => MessagePreview._();
  static $pb.GeneratedMessage $_createMessage() => MessagePreview._();
  @$core.override
  MessagePreview createEmptyInstance() => MessagePreview._();
  @$core.pragma('dart2js:noInline')
  static MessagePreview getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessagePreview>(
          MessagePreview.$_createMessage);
  static MessagePreview? _defaultInstance;

  /// At most 100 code points of the text; empty for a tombstone.
  @$pb.TagNumber(1)
  $core.String get snippet => $_getSZ(0);
  @$pb.TagNumber(1)
  set snippet($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSnippet() => $_has(0);
  @$pb.TagNumber(1)
  void clearSnippet() => $_clearField(1);

  /// True when the caller sent it (render "You: ").
  @$pb.TagNumber(2)
  $core.bool get fromSelf => $_getBF(1);
  @$pb.TagNumber(2)
  set fromSelf($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFromSelf() => $_has(1);
  @$pb.TagNumber(2)
  void clearFromSelf() => $_clearField(2);

  @$pb.TagNumber(3)
  MessageState get state => $_getN(2);
  @$pb.TagNumber(3)
  set state(MessageState value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasState() => $_has(2);
  @$pb.TagNumber(3)
  void clearState() => $_clearField(3);

  @$pb.TagNumber(4)
  $0.Timestamp get createdAt => $_getN(3);
  @$pb.TagNumber(4)
  set createdAt($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasCreatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearCreatedAt() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureCreatedAt() => $_ensure(3);

  /// True when the message shares a post. The snippet is then the sender's text (the caption or the post URL), never
  /// the post's own text: the preview is frozen on the entry and must not outlive a delete, a takedown or a protect.
  /// Render "Shared a post" when the snippet is the post URL.
  @$pb.TagNumber(5)
  $core.bool get sharedPost => $_getBF(4);
  @$pb.TagNumber(5)
  set sharedPost($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSharedPost() => $_has(4);
  @$pb.TagNumber(5)
  void clearSharedPost() => $_clearField(5);

  /// True when the message is end-to-end encrypted: the snippet is then empty (the server cannot read it) and
  /// shared_post is false. Build the preview from the device's own copy; for a message request the device has not
  /// opened yet, show a generic preview.
  @$pb.TagNumber(6)
  $core.bool get encrypted => $_getBF(5);
  @$pb.TagNumber(6)
  set encrypted($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEncrypted() => $_has(5);
  @$pb.TagNumber(6)
  void clearEncrypted() => $_clearField(6);
}

class Message extends $pb.GeneratedMessage {
  factory Message({
    $core.String? id,
    $core.String? conversationId,
    $core.bool? fromSelf,
    $core.String? text,
    MessageState? state,
    $0.Timestamp? createdAt,
    $2.EmbeddedPost? sharedPost,
    $core.List<$core.int>? ciphertext,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? reportCommitment,
    $core.bool? ciphertextRemoved,
    $core.bool? textRemoved,
    $0.Timestamp? editedAt,
    $0.Timestamp? expiresAt,
    $core.bool? unsent,
    $core.bool? controlMessage,
  }) {
    final result = Message._();
    if (id != null) result.id = id;
    if (conversationId != null) result.conversationId = conversationId;
    if (fromSelf != null) result.fromSelf = fromSelf;
    if (text != null) result.text = text;
    if (state != null) result.state = state;
    if (createdAt != null) result.createdAt = createdAt;
    if (sharedPost != null) result.sharedPost = sharedPost;
    if (ciphertext != null) result.ciphertext = ciphertext;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (reportCommitment != null) result.reportCommitment = reportCommitment;
    if (ciphertextRemoved != null) result.ciphertextRemoved = ciphertextRemoved;
    if (textRemoved != null) result.textRemoved = textRemoved;
    if (editedAt != null) result.editedAt = editedAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    if (unsent != null) result.unsent = unsent;
    if (controlMessage != null) result.controlMessage = controlMessage;
    return result;
  }

  Message._();

  factory Message.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Message()..mergeFromBuffer(data, registry);
  factory Message.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Message()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Message',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Message.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOB(3, _omitFieldNames ? '' : 'fromSelf')
    ..aOS(4, _omitFieldNames ? '' : 'text')
    ..aE<MessageState>(5, _omitFieldNames ? '' : 'state',
        enumValues: MessageState.values)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$2.EmbeddedPost>(8, _omitFieldNames ? '' : 'sharedPost',
        subBuilder: $2.EmbeddedPost.$_createMessage)
    ..a<$core.List<$core.int>>(
        9, _omitFieldNames ? '' : 'ciphertext', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        10, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        11, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        12, _omitFieldNames ? '' : 'reportCommitment', $pb.PbFieldType.OY)
    ..aOB(13, _omitFieldNames ? '' : 'ciphertextRemoved')
    ..aOB(14, _omitFieldNames ? '' : 'textRemoved')
    ..aOM<$0.Timestamp>(15, _omitFieldNames ? '' : 'editedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(16, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(17, _omitFieldNames ? '' : 'unsent')
    ..aOB(18, _omitFieldNames ? '' : 'controlMessage')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Message clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Message copyWith(void Function(Message) updates) =>
      super.copyWith((message) => updates(message as Message)) as Message;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Message() / Message.new instead')
  static Message create() => Message._();
  static $pb.GeneratedMessage $_createMessage() => Message._();
  @$core.override
  Message createEmptyInstance() => Message._();
  @$core.pragma('dart2js:noInline')
  static Message getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Message>(Message.$_createMessage);
  static Message? _defaultInstance;

  /// 32 lower-case hex. The first 32 hex characters of SHA-256(sender auth uid || "|SendMessage|" || idempotency_key)
  /// (ASCII, lower-case hex). Idempotency keys must carry at least 128 random bits. Dedupe by it.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  /// True when the caller sent it. There is deliberately no sender uid: the peer is Conversation.peer.
  @$pb.TagNumber(3)
  $core.bool get fromSelf => $_getBF(2);
  @$pb.TagNumber(3)
  set fromSelf($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFromSelf() => $_has(2);
  @$pb.TagNumber(3)
  void clearFromSelf() => $_clearField(3);

  /// NFC, the post grammar. Empty unless state is VISIBLE.
  @$pb.TagNumber(4)
  $core.String get text => $_getSZ(3);
  @$pb.TagNumber(4)
  set text($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasText() => $_has(3);
  @$pb.TagNumber(4)
  void clearText() => $_clearField(4);

  @$pb.TagNumber(5)
  MessageState get state => $_getN(4);
  @$pb.TagNumber(5)
  set state(MessageState value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasState() => $_has(4);
  @$pb.TagNumber(5)
  void clearState() => $_clearField(5);

  /// Server time of the send; the sort key (newest first).
  @$pb.TagNumber(6)
  $0.Timestamp get createdAt => $_getN(5);
  @$pb.TagNumber(6)
  set createdAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureCreatedAt() => $_ensure(5);

  /// The post this message shares (SendMessageRequest.shared_post_id), decided for the reader of THIS response, live
  /// (never a copy frozen at send time). When the reader may see the post by the GetPost rules every field is its
  /// current value; otherwise only post_id and unavailable = true are set ("Post unavailable"), one form for every
  /// cause: deleted, hidden by a moderator, author suspended or deleting, a block in either direction between the
  /// reader and the author (or a QUOTE's embedded author), a protected author the reader does not follow. A mute is not
  /// a block: the card is shown. Unset when the message shares no post and on a tombstone (state DELETED_ACCOUNT or
  /// REMOVED). EmbeddedPost.author is a frozen-copy AuthorSnapshot (is_private false). A tap opens /post/:id
  /// (PostService.GetPost decides again).
  @$pb.TagNumber(8)
  $2.EmbeddedPost get sharedPost => $_getN(6);
  @$pb.TagNumber(8)
  set sharedPost($2.EmbeddedPost value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasSharedPost() => $_has(6);
  @$pb.TagNumber(8)
  void clearSharedPost() => $_clearField(8);
  @$pb.TagNumber(8)
  $2.EmbeddedPost ensureSharedPost() => $_ensure(6);

  /// Encrypted messages only: an MLS application message whose plaintext is a serialized MessageContent. Opaque to the
  /// server. Empty for a plaintext message, a tombstone (DELETED_ACCOUNT, REMOVED) and once removed
  /// (ciphertext_removed). text is empty and shared_post unset whenever the message is encrypted.
  @$pb.TagNumber(9)
  $core.List<$core.int> get ciphertext => $_getN(7);
  @$pb.TagNumber(9)
  set ciphertext($core.List<$core.int> value) => $_setBytes(7, value);
  @$pb.TagNumber(9)
  $core.bool hasCiphertext() => $_has(7);
  @$pb.TagNumber(9)
  void clearCiphertext() => $_clearField(9);

  /// The (generation, epoch) the message was encrypted in; 0 for a plaintext message. Kept after the ciphertext is
  /// removed.
  @$pb.TagNumber(10)
  $fixnum.Int64 get mlsGeneration => $_getI64(8);
  @$pb.TagNumber(10)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(10)
  $core.bool hasMlsGeneration() => $_has(8);
  @$pb.TagNumber(10)
  void clearMlsGeneration() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get mlsEpoch => $_getI64(9);
  @$pb.TagNumber(11)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(11)
  $core.bool hasMlsEpoch() => $_has(9);
  @$pb.TagNumber(11)
  void clearMlsEpoch() => $_clearField(11);

  /// 32 bytes while the ciphertext is present, empty otherwise: SHA-256 over the ASCII bytes "dz-report-v1" followed by
  /// the exact MessageContent bytes inside the ciphertext. The receiving device MUST verify it against the decrypted
  /// MessageContent before showing the message: on a mismatch, or when report_key is not 32 bytes, it shows a "This
  /// message couldn't be verified" placeholder instead of the content and still offers Report (such a report is marked
  /// unverified). A report sends the content and the server recomputes it (moderation.v1
  /// ReportContentRequest.message_payload).
  @$pb.TagNumber(12)
  $core.List<$core.int> get reportCommitment => $_getN(10);
  @$pb.TagNumber(12)
  set reportCommitment($core.List<$core.int> value) => $_setBytes(10, value);
  @$pb.TagNumber(12)
  $core.bool hasReportCommitment() => $_has(10);
  @$pb.TagNumber(12)
  void clearReportCommitment() => $_clearField(12);

  /// True once the ciphertext was removed: by the 30-day sweep (state stays VISIBLE; the device's own copy is the only
  /// one left, else show "Couldn't decrypt this message"), by a takedown (state REMOVED) or by the sender's account
  /// deletion (state DELETED_ACCOUNT). ciphertext and report_commitment are then empty.
  @$pb.TagNumber(13)
  $core.bool get ciphertextRemoved => $_getBF(11);
  @$pb.TagNumber(13)
  set ciphertextRemoved($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(13)
  $core.bool hasCiphertextRemoved() => $_has(11);
  @$pb.TagNumber(13)
  void clearCiphertextRemoved() => $_clearField(13);

  /// True when the server deleted this plaintext message's text (and its shared post id) at the plaintext cut-over
  /// (`opsctl messages purge-plaintext`). The record, its state and its times stay; text and shared_post are empty.
  /// A device that still holds the text locally keeps showing it; otherwise show "This message is no longer stored".
  /// Never true for an encrypted message (see ciphertext_removed). Absent on older servers: read as false.
  @$pb.TagNumber(14)
  $core.bool get textRemoved => $_getBF(12);
  @$pb.TagNumber(14)
  set textRemoved($core.bool value) => $_setBool(12, value);
  @$pb.TagNumber(14)
  $core.bool hasTextRemoved() => $_has(12);
  @$pb.TagNumber(14)
  void clearTextRemoved() => $_clearField(14);

  /// When the sender last edited this plaintext message (EditMessage); unset when never edited. Render "Edited".
  /// Encrypted edits travel inside the encryption (MessageContent.edit) and never set it.
  @$pb.TagNumber(15)
  $0.Timestamp get editedAt => $_getN(13);
  @$pb.TagNumber(15)
  set editedAt($0.Timestamp value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasEditedAt() => $_has(13);
  @$pb.TagNumber(15)
  void clearEditedAt() => $_clearField(15);
  @$pb.TagNumber(15)
  $0.Timestamp ensureEditedAt() => $_ensure(13);

  /// When this plaintext message disappears (the conversation's timer when it was sent; SetMessageTimer); unset when it
  /// never does. A client hides the message once this time has passed, even from a cached copy. ListMessages no longer
  /// returns it after that time.
  @$pb.TagNumber(16)
  $0.Timestamp get expiresAt => $_getN(14);
  @$pb.TagNumber(16)
  set expiresAt($0.Timestamp value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasExpiresAt() => $_has(14);
  @$pb.TagNumber(16)
  void clearExpiresAt() => $_clearField(16);
  @$pb.TagNumber(16)
  $0.Timestamp ensureExpiresAt() => $_ensure(14);

  /// True when the sender deleted this message for everyone (TombstoneOwnMessage), as opposed to a moderator takedown;
  /// state is then REMOVED. Render "This message was deleted" ("You deleted this message" when from_self).
  @$pb.TagNumber(17)
  $core.bool get unsent => $_getBF(15);
  @$pb.TagNumber(17)
  set unsent($core.bool value) => $_setBool(15, value);
  @$pb.TagNumber(17)
  $core.bool hasUnsent() => $_has(15);
  @$pb.TagNumber(17)
  void clearUnsent() => $_clearField(17);

  /// Encrypted messages only: the sender sent it as a control message (SendMessageRequest.control_message), so it moved
  /// no preview, unread count, request count or daily send cap. The server cannot read the content: a client MUST NOT
  /// show a message that carries this mark and whose MessageContent is not a control payload (delete, receipt, ttl
  /// update, edit, reaction, pin). False on a message stored before this field existed.
  @$pb.TagNumber(18)
  $core.bool get controlMessage => $_getBF(16);
  @$pb.TagNumber(18)
  set controlMessage($core.bool value) => $_setBool(16, value);
  @$pb.TagNumber(18)
  $core.bool hasControlMessage() => $_has(16);
  @$pb.TagNumber(18)
  void clearControlMessage() => $_clearField(18);
}

/// What a device encrypts as the plaintext of one encrypted message (Message.ciphertext). Never sent to the server in
/// the clear, except by a reporter: ModerationService.ReportContent message_payload carries these exact bytes. Any
/// padding is added by the encryption layer, outside these bytes. The report commitment is
/// SHA-256(ASCII "dz-report-v1" || the serialized MessageContent), computed by the sender over the very bytes it
/// encrypts; a receiver keeps the decrypted bytes as received (protobuf encoding is not canonical) so a report can
/// reproduce them.
class MessageContent extends $pb.GeneratedMessage {
  factory MessageContent({
    $core.String? text,
    $core.String? sharedPostId,
    $core.List<$core.int>? reportKey,
    $core.String? replyToMessageId,
    MessageReaction? reaction,
    MessageEdit? edit,
    MessageDelete? delete,
    $core.int? schemaVersion,
    MessageContentType? type,
    $fixnum.Int64? ttlSeconds,
    $fixnum.Int64? expiresAtUnixMs,
    MessageReceipt? receipt,
    MessageTtlUpdate? ttlUpdate,
    MessageMedia? media,
    $core.bool? forwarded,
    MessagePin? pin,
    $core.Iterable<MessageAttachment>? attachments,
  }) {
    final result = MessageContent._();
    if (text != null) result.text = text;
    if (sharedPostId != null) result.sharedPostId = sharedPostId;
    if (reportKey != null) result.reportKey = reportKey;
    if (replyToMessageId != null) result.replyToMessageId = replyToMessageId;
    if (reaction != null) result.reaction = reaction;
    if (edit != null) result.edit = edit;
    if (delete != null) result.delete = delete;
    if (schemaVersion != null) result.schemaVersion = schemaVersion;
    if (type != null) result.type = type;
    if (ttlSeconds != null) result.ttlSeconds = ttlSeconds;
    if (expiresAtUnixMs != null) result.expiresAtUnixMs = expiresAtUnixMs;
    if (receipt != null) result.receipt = receipt;
    if (ttlUpdate != null) result.ttlUpdate = ttlUpdate;
    if (media != null) result.media = media;
    if (forwarded != null) result.forwarded = forwarded;
    if (pin != null) result.pin = pin;
    if (attachments != null) result.attachments.addAll(attachments);
    return result;
  }

  MessageContent._();

  factory MessageContent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageContent()..mergeFromBuffer(data, registry);
  factory MessageContent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageContent()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageContent',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageContent.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'text')
    ..aOS(2, _omitFieldNames ? '' : 'sharedPostId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'reportKey', $pb.PbFieldType.OY)
    ..aOS(4, _omitFieldNames ? '' : 'replyToMessageId')
    ..aOM<MessageReaction>(5, _omitFieldNames ? '' : 'reaction',
        subBuilder: MessageReaction.$_createMessage)
    ..aOM<MessageEdit>(6, _omitFieldNames ? '' : 'edit',
        subBuilder: MessageEdit.$_createMessage)
    ..aOM<MessageDelete>(7, _omitFieldNames ? '' : 'delete',
        subBuilder: MessageDelete.$_createMessage)
    ..aI(8, _omitFieldNames ? '' : 'schemaVersion',
        fieldType: $pb.PbFieldType.OU3)
    ..aE<MessageContentType>(9, _omitFieldNames ? '' : 'type',
        enumValues: MessageContentType.values)
    ..aInt64(10, _omitFieldNames ? '' : 'ttlSeconds')
    ..aInt64(11, _omitFieldNames ? '' : 'expiresAtUnixMs')
    ..aOM<MessageReceipt>(12, _omitFieldNames ? '' : 'receipt',
        subBuilder: MessageReceipt.$_createMessage)
    ..aOM<MessageTtlUpdate>(13, _omitFieldNames ? '' : 'ttlUpdate',
        subBuilder: MessageTtlUpdate.$_createMessage)
    ..aOM<MessageMedia>(14, _omitFieldNames ? '' : 'media',
        subBuilder: MessageMedia.$_createMessage)
    ..aOB(15, _omitFieldNames ? '' : 'forwarded')
    ..aOM<MessagePin>(16, _omitFieldNames ? '' : 'pin',
        subBuilder: MessagePin.$_createMessage)
    ..pPM<MessageAttachment>(17, _omitFieldNames ? '' : 'attachments',
        subBuilder: MessageAttachment.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageContent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageContent copyWith(void Function(MessageContent) updates) =>
      super.copyWith((message) => updates(message as MessageContent))
          as MessageContent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageContent() / MessageContent.new instead')
  static MessageContent create() => MessageContent._();
  static $pb.GeneratedMessage $_createMessage() => MessageContent._();
  @$core.override
  MessageContent createEmptyInstance() => MessageContent._();
  @$core.pragma('dart2js:noInline')
  static MessageContent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageContent>(
          MessageContent.$_createMessage);
  static MessageContent? _defaultInstance;

  /// The message text: the post grammar (NFC, <= 280 code points, <= 10 lines), enforced by the sending app. Required;
  /// for a post share without a caption, the canonical post URL (as for plaintext).
  @$pb.TagNumber(1)
  $core.String get text => $_getSZ(0);
  @$pb.TagNumber(1)
  set text($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);

  /// Optional: a shared post (19-digit id, the original for a REPOST), or empty. The reader's app loads it through
  /// PostService.GetPost, which applies every visibility rule for the reader.
  @$pb.TagNumber(2)
  $core.String get sharedPostId => $_getSZ(1);
  @$pb.TagNumber(2)
  set sharedPostId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSharedPostId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSharedPostId() => $_clearField(2);

  /// 32 fresh random bytes per message. They make the commitment hiding (the server cannot confirm a guessed text
  /// against it). Never stored by the server, also not from a report.
  @$pb.TagNumber(3)
  $core.List<$core.int> get reportKey => $_getN(2);
  @$pb.TagNumber(3)
  set reportKey($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReportKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearReportKey() => $_clearField(3);

  /// Optional: message id this message replies to (in-thread quote/reply), or empty.
  @$pb.TagNumber(4)
  $core.String get replyToMessageId => $_getSZ(3);
  @$pb.TagNumber(4)
  set replyToMessageId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasReplyToMessageId() => $_has(3);
  @$pb.TagNumber(4)
  void clearReplyToMessageId() => $_clearField(4);

  /// Optional: emoji reaction to another message in this conversation.
  @$pb.TagNumber(5)
  MessageReaction get reaction => $_getN(4);
  @$pb.TagNumber(5)
  set reaction(MessageReaction value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasReaction() => $_has(4);
  @$pb.TagNumber(5)
  void clearReaction() => $_clearField(5);
  @$pb.TagNumber(5)
  MessageReaction ensureReaction() => $_ensure(4);

  /// Optional: edited replacement text for a previously sent message.
  @$pb.TagNumber(6)
  MessageEdit get edit => $_getN(5);
  @$pb.TagNumber(6)
  set edit(MessageEdit value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasEdit() => $_has(5);
  @$pb.TagNumber(6)
  void clearEdit() => $_clearField(6);
  @$pb.TagNumber(6)
  MessageEdit ensureEdit() => $_ensure(5);

  /// Optional: delete-for-everyone tombstone for a previously sent message.
  @$pb.TagNumber(7)
  MessageDelete get delete => $_getN(6);
  @$pb.TagNumber(7)
  set delete(MessageDelete value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasDelete() => $_has(6);
  @$pb.TagNumber(7)
  void clearDelete() => $_clearField(7);
  @$pb.TagNumber(7)
  MessageDelete ensureDelete() => $_ensure(6);

  /// Envelope schema version. 0 = legacy v1 (inferred from populated fields), 2 = explicit versioned envelope.
  @$pb.TagNumber(8)
  $core.int get schemaVersion => $_getIZ(7);
  @$pb.TagNumber(8)
  set schemaVersion($core.int value) => $_setUnsignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSchemaVersion() => $_has(7);
  @$pb.TagNumber(8)
  void clearSchemaVersion() => $_clearField(8);

  /// Explicit payload discriminator for v2+ envelopes; UNSPECIFIED falls back to legacy field inference.
  @$pb.TagNumber(9)
  MessageContentType get type => $_getN(8);
  @$pb.TagNumber(9)
  set type(MessageContentType value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasType() => $_has(8);
  @$pb.TagNumber(9)
  void clearType() => $_clearField(9);

  /// Optional disappearing-message duration in seconds (0 = does not expire).
  @$pb.TagNumber(10)
  $fixnum.Int64 get ttlSeconds => $_getI64(9);
  @$pb.TagNumber(10)
  set ttlSeconds($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasTtlSeconds() => $_has(9);
  @$pb.TagNumber(10)
  void clearTtlSeconds() => $_clearField(10);

  /// Optional absolute expiration timestamp in Unix milliseconds (0 = does not expire).
  @$pb.TagNumber(11)
  $fixnum.Int64 get expiresAtUnixMs => $_getI64(10);
  @$pb.TagNumber(11)
  set expiresAtUnixMs($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasExpiresAtUnixMs() => $_has(10);
  @$pb.TagNumber(11)
  void clearExpiresAtUnixMs() => $_clearField(11);

  /// Optional batched delivery/read receipt control payload (when type == RECEIPT).
  @$pb.TagNumber(12)
  MessageReceipt get receipt => $_getN(11);
  @$pb.TagNumber(12)
  set receipt(MessageReceipt value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasReceipt() => $_has(11);
  @$pb.TagNumber(12)
  void clearReceipt() => $_clearField(12);
  @$pb.TagNumber(12)
  MessageReceipt ensureReceipt() => $_ensure(11);

  /// Optional conversation disappearing-timer update control payload (when type == TTL_UPDATE).
  @$pb.TagNumber(13)
  MessageTtlUpdate get ttlUpdate => $_getN(12);
  @$pb.TagNumber(13)
  set ttlUpdate(MessageTtlUpdate value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasTtlUpdate() => $_has(12);
  @$pb.TagNumber(13)
  void clearTtlUpdate() => $_clearField(13);
  @$pb.TagNumber(13)
  MessageTtlUpdate ensureTtlUpdate() => $_ensure(12);

  /// Optional encrypted media attachment descriptor (when type == MEDIA).
  @$pb.TagNumber(14)
  MessageMedia get media => $_getN(13);
  @$pb.TagNumber(14)
  set media(MessageMedia value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasMedia() => $_has(13);
  @$pb.TagNumber(14)
  void clearMedia() => $_clearField(14);
  @$pb.TagNumber(14)
  MessageMedia ensureMedia() => $_ensure(13);

  /// It was forwarded from another chat. Who wrote it first, and where, is not said anywhere.
  @$pb.TagNumber(15)
  $core.bool get forwarded => $_getBF(14);
  @$pb.TagNumber(15)
  set forwarded($core.bool value) => $_setBool(14, value);
  @$pb.TagNumber(15)
  $core.bool hasForwarded() => $_has(14);
  @$pb.TagNumber(15)
  void clearForwarded() => $_clearField(15);

  /// Optional: pins or unpins a message for everyone in the chat (when type == PIN).
  @$pb.TagNumber(16)
  MessagePin get pin => $_getN(15);
  @$pb.TagNumber(16)
  set pin(MessagePin value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasPin() => $_has(15);
  @$pb.TagNumber(16)
  void clearPin() => $_clearField(16);
  @$pb.TagNumber(16)
  MessagePin ensurePin() => $_ensure(15);

  /// Encrypted attachments of the newer kinds (when type == ATTACHMENTS). One per message today; an app shows the first
  /// it knows. A photo is still sent as MEDIA, which every app can show.
  @$pb.TagNumber(17)
  $pb.PbList<MessageAttachment> get attachments => $_getList(16);
}

/// The newest one about a message wins, by the server's time and then by message id, whatever order they arrive in.
class MessagePin extends $pb.GeneratedMessage {
  factory MessagePin({
    $core.String? targetMessageId,
    $core.bool? pinned,
  }) {
    final result = MessagePin._();
    if (targetMessageId != null) result.targetMessageId = targetMessageId;
    if (pinned != null) result.pinned = pinned;
    return result;
  }

  MessagePin._();

  factory MessagePin.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessagePin()..mergeFromBuffer(data, registry);
  factory MessagePin.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessagePin()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessagePin',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessagePin.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'targetMessageId')
    ..aOB(2, _omitFieldNames ? '' : 'pinned')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessagePin clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessagePin copyWith(void Function(MessagePin) updates) =>
      super.copyWith((message) => updates(message as MessagePin)) as MessagePin;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessagePin() / MessagePin.new instead')
  static MessagePin create() => MessagePin._();
  static $pb.GeneratedMessage $_createMessage() => MessagePin._();
  @$core.override
  MessagePin createEmptyInstance() => MessagePin._();
  @$core.pragma('dart2js:noInline')
  static MessagePin getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MessagePin>(MessagePin.$_createMessage);
  static MessagePin? _defaultInstance;

  /// Target message id within the same conversation.
  @$pb.TagNumber(1)
  $core.String get targetMessageId => $_getSZ(0);
  @$pb.TagNumber(1)
  set targetMessageId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetMessageId() => $_clearField(1);

  /// False: it is pinned no longer.
  @$pb.TagNumber(2)
  $core.bool get pinned => $_getBF(1);
  @$pb.TagNumber(2)
  set pinned($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPinned() => $_has(1);
  @$pb.TagNumber(2)
  void clearPinned() => $_clearField(2);
}

class MessageAttachment extends $pb.GeneratedMessage {
  factory MessageAttachment({
    MessageAttachmentKind? kind,
    MessageMedia? media,
    $core.String? fileName,
    $core.int? durationMs,
    $core.List<$core.int>? waveform,
    $core.int? posterBytes,
  }) {
    final result = MessageAttachment._();
    if (kind != null) result.kind = kind;
    if (media != null) result.media = media;
    if (fileName != null) result.fileName = fileName;
    if (durationMs != null) result.durationMs = durationMs;
    if (waveform != null) result.waveform = waveform;
    if (posterBytes != null) result.posterBytes = posterBytes;
    return result;
  }

  MessageAttachment._();

  factory MessageAttachment.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageAttachment()..mergeFromBuffer(data, registry);
  factory MessageAttachment.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageAttachment()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageAttachment',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageAttachment.$_createMessage)
    ..aE<MessageAttachmentKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: MessageAttachmentKind.values)
    ..aOM<MessageMedia>(2, _omitFieldNames ? '' : 'media',
        subBuilder: MessageMedia.$_createMessage)
    ..aOS(3, _omitFieldNames ? '' : 'fileName')
    ..aI(4, _omitFieldNames ? '' : 'durationMs', fieldType: $pb.PbFieldType.OU3)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'waveform', $pb.PbFieldType.OY)
    ..aI(6, _omitFieldNames ? '' : 'posterBytes',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageAttachment clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageAttachment copyWith(void Function(MessageAttachment) updates) =>
      super.copyWith((message) => updates(message as MessageAttachment))
          as MessageAttachment;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageAttachment() / MessageAttachment.new instead')
  static MessageAttachment create() => MessageAttachment._();
  static $pb.GeneratedMessage $_createMessage() => MessageAttachment._();
  @$core.override
  MessageAttachment createEmptyInstance() => MessageAttachment._();
  @$core.pragma('dart2js:noInline')
  static MessageAttachment getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageAttachment>(
          MessageAttachment.$_createMessage);
  static MessageAttachment? _defaultInstance;

  @$pb.TagNumber(1)
  MessageAttachmentKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(MessageAttachmentKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// The encrypted file itself.
  @$pb.TagNumber(2)
  MessageMedia get media => $_getN(1);
  @$pb.TagNumber(2)
  set media(MessageMedia value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasMedia() => $_has(1);
  @$pb.TagNumber(2)
  void clearMedia() => $_clearField(2);
  @$pb.TagNumber(2)
  MessageMedia ensureMedia() => $_ensure(1);

  /// The name a file is offered under, at most 255 bytes, without a path (FILE).
  @$pb.TagNumber(3)
  $core.String get fileName => $_getSZ(2);
  @$pb.TagNumber(3)
  set fileName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFileName() => $_has(2);
  @$pb.TagNumber(3)
  void clearFileName() => $_clearField(3);

  /// How long it plays, in milliseconds (VOICE, VIDEO).
  @$pb.TagNumber(4)
  $core.int get durationMs => $_getIZ(3);
  @$pb.TagNumber(4)
  set durationMs($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDurationMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearDurationMs() => $_clearField(4);

  /// How loud it is over its length: at most 64 bars of 0-255 (VOICE).
  @$pb.TagNumber(5)
  $core.List<$core.int> get waveform => $_getN(4);
  @$pb.TagNumber(5)
  set waveform($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasWaveform() => $_has(4);
  @$pb.TagNumber(5)
  void clearWaveform() => $_clearField(5);

  /// How many bytes at the start of the file are a JPEG still of the video; the video follows them (VIDEO).
  @$pb.TagNumber(6)
  $core.int get posterBytes => $_getIZ(5);
  @$pb.TagNumber(6)
  set posterBytes($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPosterBytes() => $_has(5);
  @$pb.TagNumber(6)
  void clearPosterBytes() => $_clearField(6);
}

class MessageReceipt extends $pb.GeneratedMessage {
  factory MessageReceipt({
    MessageReceiptKind? kind,
    $core.Iterable<$core.String>? messageIds,
    $fixnum.Int64? watermarkUnixMs,
  }) {
    final result = MessageReceipt._();
    if (kind != null) result.kind = kind;
    if (messageIds != null) result.messageIds.addAll(messageIds);
    if (watermarkUnixMs != null) result.watermarkUnixMs = watermarkUnixMs;
    return result;
  }

  MessageReceipt._();

  factory MessageReceipt.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageReceipt()..mergeFromBuffer(data, registry);
  factory MessageReceipt.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageReceipt()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageReceipt',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageReceipt.$_createMessage)
    ..aE<MessageReceiptKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: MessageReceiptKind.values)
    ..pPS(2, _omitFieldNames ? '' : 'messageIds')
    ..aInt64(3, _omitFieldNames ? '' : 'watermarkUnixMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageReceipt clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageReceipt copyWith(void Function(MessageReceipt) updates) =>
      super.copyWith((message) => updates(message as MessageReceipt))
          as MessageReceipt;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageReceipt() / MessageReceipt.new instead')
  static MessageReceipt create() => MessageReceipt._();
  static $pb.GeneratedMessage $_createMessage() => MessageReceipt._();
  @$core.override
  MessageReceipt createEmptyInstance() => MessageReceipt._();
  @$core.pragma('dart2js:noInline')
  static MessageReceipt getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageReceipt>(
          MessageReceipt.$_createMessage);
  static MessageReceipt? _defaultInstance;

  /// Whether this receipt signals delivery (peer decrypted) or read (peer viewed).
  @$pb.TagNumber(1)
  MessageReceiptKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(MessageReceiptKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Explicit message ids covered by this receipt batch (optional if watermark_unix_ms is set).
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get messageIds => $_getList(1);

  /// Inclusive watermark in Unix milliseconds: all prior messages from the peer up to this time are covered.
  @$pb.TagNumber(3)
  $fixnum.Int64 get watermarkUnixMs => $_getI64(2);
  @$pb.TagNumber(3)
  set watermarkUnixMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasWatermarkUnixMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearWatermarkUnixMs() => $_clearField(3);
}

/// The newest change wins, by the server's time and then by message id, whatever order they arrive in.
class MessageTtlUpdate extends $pb.GeneratedMessage {
  factory MessageTtlUpdate({
    $fixnum.Int64? ttlSeconds,
  }) {
    final result = MessageTtlUpdate._();
    if (ttlSeconds != null) result.ttlSeconds = ttlSeconds;
    return result;
  }

  MessageTtlUpdate._();

  factory MessageTtlUpdate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageTtlUpdate()..mergeFromBuffer(data, registry);
  factory MessageTtlUpdate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageTtlUpdate()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageTtlUpdate',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageTtlUpdate.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'ttlSeconds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageTtlUpdate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageTtlUpdate copyWith(void Function(MessageTtlUpdate) updates) =>
      super.copyWith((message) => updates(message as MessageTtlUpdate))
          as MessageTtlUpdate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageTtlUpdate() / MessageTtlUpdate.new instead')
  static MessageTtlUpdate create() => MessageTtlUpdate._();
  static $pb.GeneratedMessage $_createMessage() => MessageTtlUpdate._();
  @$core.override
  MessageTtlUpdate createEmptyInstance() => MessageTtlUpdate._();
  @$core.pragma('dart2js:noInline')
  static MessageTtlUpdate getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageTtlUpdate>(
          MessageTtlUpdate.$_createMessage);
  static MessageTtlUpdate? _defaultInstance;

  /// New per-conversation disappearing message TTL in seconds. 0 disables disappearing messages.
  @$pb.TagNumber(1)
  $fixnum.Int64 get ttlSeconds => $_getI64(0);
  @$pb.TagNumber(1)
  set ttlSeconds($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTtlSeconds() => $_has(0);
  @$pb.TagNumber(1)
  void clearTtlSeconds() => $_clearField(1);
}

class MessageMedia extends $pb.GeneratedMessage {
  factory MessageMedia({
    $core.String? objectId,
    $core.List<$core.int>? mediaKey,
    $core.List<$core.int>? nonce,
    $core.String? mimeType,
    $fixnum.Int64? sizeBytes,
    $core.String? blurhash,
    $core.int? width,
    $core.int? height,
  }) {
    final result = MessageMedia._();
    if (objectId != null) result.objectId = objectId;
    if (mediaKey != null) result.mediaKey = mediaKey;
    if (nonce != null) result.nonce = nonce;
    if (mimeType != null) result.mimeType = mimeType;
    if (sizeBytes != null) result.sizeBytes = sizeBytes;
    if (blurhash != null) result.blurhash = blurhash;
    if (width != null) result.width = width;
    if (height != null) result.height = height;
    return result;
  }

  MessageMedia._();

  factory MessageMedia.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageMedia()..mergeFromBuffer(data, registry);
  factory MessageMedia.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageMedia()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageMedia',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageMedia.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'objectId')
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'mediaKey', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'nonce', $pb.PbFieldType.OY)
    ..aOS(4, _omitFieldNames ? '' : 'mimeType')
    ..aInt64(5, _omitFieldNames ? '' : 'sizeBytes')
    ..aOS(6, _omitFieldNames ? '' : 'blurhash')
    ..aI(7, _omitFieldNames ? '' : 'width', fieldType: $pb.PbFieldType.OU3)
    ..aI(8, _omitFieldNames ? '' : 'height', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageMedia clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageMedia copyWith(void Function(MessageMedia) updates) =>
      super.copyWith((message) => updates(message as MessageMedia))
          as MessageMedia;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageMedia() / MessageMedia.new instead')
  static MessageMedia create() => MessageMedia._();
  static $pb.GeneratedMessage $_createMessage() => MessageMedia._();
  @$core.override
  MessageMedia createEmptyInstance() => MessageMedia._();
  @$core.pragma('dart2js:noInline')
  static MessageMedia getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageMedia>(
          MessageMedia.$_createMessage);
  static MessageMedia? _defaultInstance;

  /// Opaque encrypted media blob identifier in object storage.
  @$pb.TagNumber(1)
  $core.String get objectId => $_getSZ(0);
  @$pb.TagNumber(1)
  set objectId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasObjectId() => $_has(0);
  @$pb.TagNumber(1)
  void clearObjectId() => $_clearField(1);

  /// 32-byte symmetric AEAD key for decrypting the media blob.
  @$pb.TagNumber(2)
  $core.List<$core.int> get mediaKey => $_getN(1);
  @$pb.TagNumber(2)
  set mediaKey($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMediaKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearMediaKey() => $_clearField(2);

  /// AEAD nonce used to encrypt the media blob.
  @$pb.TagNumber(3)
  $core.List<$core.int> get nonce => $_getN(2);
  @$pb.TagNumber(3)
  set nonce($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNonce() => $_has(2);
  @$pb.TagNumber(3)
  void clearNonce() => $_clearField(3);

  /// MIME type (e.g. "image/webp", "video/mp4").
  @$pb.TagNumber(4)
  $core.String get mimeType => $_getSZ(3);
  @$pb.TagNumber(4)
  set mimeType($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMimeType() => $_has(3);
  @$pb.TagNumber(4)
  void clearMimeType() => $_clearField(4);

  /// Ciphertext size in bytes.
  @$pb.TagNumber(5)
  $fixnum.Int64 get sizeBytes => $_getI64(4);
  @$pb.TagNumber(5)
  set sizeBytes($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSizeBytes() => $_has(4);
  @$pb.TagNumber(5)
  void clearSizeBytes() => $_clearField(5);

  /// Optional BlurHash placeholder string.
  @$pb.TagNumber(6)
  $core.String get blurhash => $_getSZ(5);
  @$pb.TagNumber(6)
  set blurhash($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasBlurhash() => $_has(5);
  @$pb.TagNumber(6)
  void clearBlurhash() => $_clearField(6);

  /// Optional media dimensions in pixels.
  @$pb.TagNumber(7)
  $core.int get width => $_getIZ(6);
  @$pb.TagNumber(7)
  set width($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasWidth() => $_has(6);
  @$pb.TagNumber(7)
  void clearWidth() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.int get height => $_getIZ(7);
  @$pb.TagNumber(8)
  set height($core.int value) => $_setUnsignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasHeight() => $_has(7);
  @$pb.TagNumber(8)
  void clearHeight() => $_clearField(8);
}

class MessageReaction extends $pb.GeneratedMessage {
  factory MessageReaction({
    $core.String? targetMessageId,
    $core.String? emoji,
    $core.bool? remove,
  }) {
    final result = MessageReaction._();
    if (targetMessageId != null) result.targetMessageId = targetMessageId;
    if (emoji != null) result.emoji = emoji;
    if (remove != null) result.remove = remove;
    return result;
  }

  MessageReaction._();

  factory MessageReaction.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageReaction()..mergeFromBuffer(data, registry);
  factory MessageReaction.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageReaction()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageReaction',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageReaction.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'targetMessageId')
    ..aOS(2, _omitFieldNames ? '' : 'emoji')
    ..aOB(3, _omitFieldNames ? '' : 'remove')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageReaction clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageReaction copyWith(void Function(MessageReaction) updates) =>
      super.copyWith((message) => updates(message as MessageReaction))
          as MessageReaction;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageReaction() / MessageReaction.new instead')
  static MessageReaction create() => MessageReaction._();
  static $pb.GeneratedMessage $_createMessage() => MessageReaction._();
  @$core.override
  MessageReaction createEmptyInstance() => MessageReaction._();
  @$core.pragma('dart2js:noInline')
  static MessageReaction getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageReaction>(
          MessageReaction.$_createMessage);
  static MessageReaction? _defaultInstance;

  /// Target message id within the same conversation.
  @$pb.TagNumber(1)
  $core.String get targetMessageId => $_getSZ(0);
  @$pb.TagNumber(1)
  set targetMessageId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetMessageId() => $_clearField(1);

  /// Single emoji grapheme cluster (e.g. "👍").
  @$pb.TagNumber(2)
  $core.String get emoji => $_getSZ(1);
  @$pb.TagNumber(2)
  set emoji($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEmoji() => $_has(1);
  @$pb.TagNumber(2)
  void clearEmoji() => $_clearField(2);

  /// True to remove a previously added reaction.
  @$pb.TagNumber(3)
  $core.bool get remove => $_getBF(2);
  @$pb.TagNumber(3)
  set remove($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRemove() => $_has(2);
  @$pb.TagNumber(3)
  void clearRemove() => $_clearField(3);
}

/// At most 5 edits of one message apply: the first five by the server's time, then by message id. Apps keep the message
/// as first sent beside them, so a report can disclose every version.
class MessageEdit extends $pb.GeneratedMessage {
  factory MessageEdit({
    $core.String? targetMessageId,
    $core.String? newText,
  }) {
    final result = MessageEdit._();
    if (targetMessageId != null) result.targetMessageId = targetMessageId;
    if (newText != null) result.newText = newText;
    return result;
  }

  MessageEdit._();

  factory MessageEdit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEdit()..mergeFromBuffer(data, registry);
  factory MessageEdit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageEdit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageEdit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageEdit.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'targetMessageId')
    ..aOS(2, _omitFieldNames ? '' : 'newText')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEdit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageEdit copyWith(void Function(MessageEdit) updates) =>
      super.copyWith((message) => updates(message as MessageEdit))
          as MessageEdit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageEdit() / MessageEdit.new instead')
  static MessageEdit create() => MessageEdit._();
  static $pb.GeneratedMessage $_createMessage() => MessageEdit._();
  @$core.override
  MessageEdit createEmptyInstance() => MessageEdit._();
  @$core.pragma('dart2js:noInline')
  static MessageEdit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageEdit>(
          MessageEdit.$_createMessage);
  static MessageEdit? _defaultInstance;

  /// Target message id within the same conversation.
  @$pb.TagNumber(1)
  $core.String get targetMessageId => $_getSZ(0);
  @$pb.TagNumber(1)
  set targetMessageId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetMessageId() => $_clearField(1);

  /// Replacement text (same grammar as MessageContent.text).
  @$pb.TagNumber(2)
  $core.String get newText => $_getSZ(1);
  @$pb.TagNumber(2)
  set newText($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNewText() => $_has(1);
  @$pb.TagNumber(2)
  void clearNewText() => $_clearField(2);
}

class MessageDelete extends $pb.GeneratedMessage {
  factory MessageDelete({
    $core.String? targetMessageId,
  }) {
    final result = MessageDelete._();
    if (targetMessageId != null) result.targetMessageId = targetMessageId;
    return result;
  }

  MessageDelete._();

  factory MessageDelete.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageDelete()..mergeFromBuffer(data, registry);
  factory MessageDelete.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageDelete()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageDelete',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageDelete.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'targetMessageId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageDelete clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageDelete copyWith(void Function(MessageDelete) updates) =>
      super.copyWith((message) => updates(message as MessageDelete))
          as MessageDelete;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageDelete() / MessageDelete.new instead')
  static MessageDelete create() => MessageDelete._();
  static $pb.GeneratedMessage $_createMessage() => MessageDelete._();
  @$core.override
  MessageDelete createEmptyInstance() => MessageDelete._();
  @$core.pragma('dart2js:noInline')
  static MessageDelete getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageDelete>(
          MessageDelete.$_createMessage);
  static MessageDelete? _defaultInstance;

  /// Target message id within the same conversation to tombstone locally.
  @$pb.TagNumber(1)
  $core.String get targetMessageId => $_getSZ(0);
  @$pb.TagNumber(1)
  set targetMessageId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTargetMessageId() => $_has(0);
  @$pb.TagNumber(1)
  void clearTargetMessageId() => $_clearField(1);
}

enum SendMessageRequest_Target { conversationId, recipientUserId, notSet }

class SendMessageRequest extends $pb.GeneratedMessage {
  factory SendMessageRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $core.String? recipientUserId,
    $core.String? text,
    $core.String? sharedPostId,
    $core.List<$core.int>? ciphertext,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? reportCommitment,
    MlsInit? mlsInit,
    $core.bool? controlMessage,
    $fixnum.Int64? ttlSeconds,
  }) {
    final result = SendMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (recipientUserId != null) result.recipientUserId = recipientUserId;
    if (text != null) result.text = text;
    if (sharedPostId != null) result.sharedPostId = sharedPostId;
    if (ciphertext != null) result.ciphertext = ciphertext;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (reportCommitment != null) result.reportCommitment = reportCommitment;
    if (mlsInit != null) result.mlsInit = mlsInit;
    if (controlMessage != null) result.controlMessage = controlMessage;
    if (ttlSeconds != null) result.ttlSeconds = ttlSeconds;
    return result;
  }

  SendMessageRequest._();

  factory SendMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendMessageRequest()..mergeFromBuffer(data, registry);
  factory SendMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendMessageRequest()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, SendMessageRequest_Target>
      _SendMessageRequest_TargetByTag = {
    2: SendMessageRequest_Target.conversationId,
    3: SendMessageRequest_Target.recipientUserId,
    0: SendMessageRequest_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SendMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SendMessageRequest.$_createMessage)
    ..oo(0, [2, 3])
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOS(3, _omitFieldNames ? '' : 'recipientUserId')
    ..aOS(4, _omitFieldNames ? '' : 'text')
    ..aOS(5, _omitFieldNames ? '' : 'sharedPostId')
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'ciphertext', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        7, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        8, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        9, _omitFieldNames ? '' : 'reportCommitment', $pb.PbFieldType.OY)
    ..aOM<MlsInit>(10, _omitFieldNames ? '' : 'mlsInit',
        subBuilder: MlsInit.$_createMessage)
    ..aOB(11, _omitFieldNames ? '' : 'controlMessage')
    ..aInt64(12, _omitFieldNames ? '' : 'ttlSeconds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendMessageRequest copyWith(void Function(SendMessageRequest) updates) =>
      super.copyWith((message) => updates(message as SendMessageRequest))
          as SendMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SendMessageRequest() / SendMessageRequest.new instead')
  static SendMessageRequest create() => SendMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() => SendMessageRequest._();
  @$core.override
  SendMessageRequest createEmptyInstance() => SendMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static SendMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SendMessageRequest>(
          SendMessageRequest.$_createMessage);
  static SendMessageRequest? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  SendMessageRequest_Target whichTarget() =>
      _SendMessageRequest_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// An existing conversation (32 lower-case hex) the caller is a participant of.
  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  /// Open or continue the 1:1 conversation with this user. [A-Za-z0-9-]{1,128}; not the caller.
  @$pb.TagNumber(3)
  $core.String get recipientUserId => $_getSZ(2);
  @$pb.TagNumber(3)
  set recipientUserId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRecipientUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearRecipientUserId() => $_clearField(3);

  /// NFC, <= 280 code points, <= 10 lines (the post grammar). Required for a plaintext message, also when
  /// shared_post_id is set: the caption, or the canonical post URL when the user typed none. Empty for an encrypted
  /// message (the text is MessageContent.text inside the ciphertext).
  @$pb.TagNumber(4)
  $core.String get text => $_getSZ(3);
  @$pb.TagNumber(4)
  set text($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasText() => $_has(3);
  @$pb.TagNumber(4)
  void clearText() => $_clearField(4);

  /// Optional: share this post in the message (FEATURE_DM_POST_SHARE). 19-digit post id; a REPOST id shares its
  /// original. Rules in the SendMessage comment. Empty for an encrypted message (MessageContent.shared_post_id).
  @$pb.TagNumber(5)
  $core.String get sharedPostId => $_getSZ(4);
  @$pb.TagNumber(5)
  set sharedPostId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSharedPostId() => $_has(4);
  @$pb.TagNumber(5)
  void clearSharedPostId() => $_clearField(5);

  /// Encrypted messages (SendMessage comment): the MLS application message, 1-8192 bytes. Setting it (or any field
  /// below) makes the request encrypted: text and shared_post_id must then be empty.
  @$pb.TagNumber(6)
  $core.List<$core.int> get ciphertext => $_getN(5);
  @$pb.TagNumber(6)
  set ciphertext($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCiphertext() => $_has(5);
  @$pb.TagNumber(6)
  void clearCiphertext() => $_clearField(6);

  /// The (generation, epoch) the ciphertext was built in: the conversation's current pair, or (1, 1) with mls_init.
  @$pb.TagNumber(7)
  $fixnum.Int64 get mlsGeneration => $_getI64(6);
  @$pb.TagNumber(7)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMlsGeneration() => $_has(6);
  @$pb.TagNumber(7)
  void clearMlsGeneration() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get mlsEpoch => $_getI64(7);
  @$pb.TagNumber(8)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasMlsEpoch() => $_has(7);
  @$pb.TagNumber(8)
  void clearMlsEpoch() => $_clearField(8);

  /// Exactly 32 bytes: SHA-256(ASCII "dz-report-v1" || the MessageContent bytes inside the ciphertext). Stored; the
  /// server cannot check it on send.
  @$pb.TagNumber(9)
  $core.List<$core.int> get reportCommitment => $_getN(8);
  @$pb.TagNumber(9)
  set reportCommitment($core.List<$core.int> value) => $_setBytes(8, value);
  @$pb.TagNumber(9)
  $core.bool hasReportCommitment() => $_has(8);
  @$pb.TagNumber(9)
  void clearReportCommitment() => $_clearField(9);

  /// Only to start encryption: a new conversation, or the first encrypted send of a plaintext one. Needs e2ee_dm on
  /// for the caller and the recipient.
  @$pb.TagNumber(10)
  MlsInit get mlsInit => $_getN(9);
  @$pb.TagNumber(10)
  set mlsInit(MlsInit value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasMlsInit() => $_has(9);
  @$pb.TagNumber(10)
  void clearMlsInit() => $_clearField(10);
  @$pb.TagNumber(10)
  MlsInit ensureMlsInit() => $_ensure(9);

  /// When true (encrypted sends only), this ciphertext carries an MLS control payload (delete, receipt, ttl update,
  /// edit, reaction): the server skips unreadCount increment, skips dmInbox.last preview overwrite, and emits a silent
  /// TypeMessageSync nudge instead of an audible TypeMessage push. Stored and returned as Message.control_message. On a
  /// plaintext send: VALIDATION "control_message".
  @$pb.TagNumber(11)
  $core.bool get controlMessage => $_getBF(10);
  @$pb.TagNumber(11)
  set controlMessage($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasControlMessage() => $_has(10);
  @$pb.TagNumber(11)
  void clearControlMessage() => $_clearField(11);

  /// Optional coarse disappearing-message TTL hint in seconds (encrypted sends only, clamped to [60s, 30d]). When set,
  /// server sets ciphertext expiration to min(now + ttl_seconds, now + 30d) so undelivered ciphertexts expire promptly.
  @$pb.TagNumber(12)
  $fixnum.Int64 get ttlSeconds => $_getI64(11);
  @$pb.TagNumber(12)
  set ttlSeconds($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasTtlSeconds() => $_has(11);
  @$pb.TagNumber(12)
  void clearTtlSeconds() => $_clearField(12);
}

class EditMessageRequest extends $pb.GeneratedMessage {
  factory EditMessageRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $core.String? messageId,
    $core.String? text,
  }) {
    final result = EditMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (messageId != null) result.messageId = messageId;
    if (text != null) result.text = text;
    return result;
  }

  EditMessageRequest._();

  factory EditMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditMessageRequest()..mergeFromBuffer(data, registry);
  factory EditMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditMessageRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EditMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: EditMessageRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOS(3, _omitFieldNames ? '' : 'messageId')
    ..aOS(4, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditMessageRequest copyWith(void Function(EditMessageRequest) updates) =>
      super.copyWith((message) => updates(message as EditMessageRequest))
          as EditMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use EditMessageRequest() / EditMessageRequest.new instead')
  static EditMessageRequest create() => EditMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() => EditMessageRequest._();
  @$core.override
  EditMessageRequest createEmptyInstance() => EditMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static EditMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EditMessageRequest>(
          EditMessageRequest.$_createMessage);
  static EditMessageRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get messageId => $_getSZ(2);
  @$pb.TagNumber(3)
  set messageId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);

  /// The new text: the post grammar (NFC, <= 280 code points, <= 10 lines).
  @$pb.TagNumber(4)
  $core.String get text => $_getSZ(3);
  @$pb.TagNumber(4)
  set text($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasText() => $_has(3);
  @$pb.TagNumber(4)
  void clearText() => $_clearField(4);
}

class EditMessageResponse extends $pb.GeneratedMessage {
  factory EditMessageResponse({
    Message? message,
  }) {
    final result = EditMessageResponse._();
    if (message != null) result.message = message;
    return result;
  }

  EditMessageResponse._();

  factory EditMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditMessageResponse()..mergeFromBuffer(data, registry);
  factory EditMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EditMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: EditMessageResponse.$_createMessage)
    ..aOM<Message>(1, _omitFieldNames ? '' : 'message',
        subBuilder: Message.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditMessageResponse copyWith(void Function(EditMessageResponse) updates) =>
      super.copyWith((message) => updates(message as EditMessageResponse))
          as EditMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use EditMessageResponse() / EditMessageResponse.new instead')
  static EditMessageResponse create() => EditMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() => EditMessageResponse._();
  @$core.override
  EditMessageResponse createEmptyInstance() => EditMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static EditMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EditMessageResponse>(
          EditMessageResponse.$_createMessage);
  static EditMessageResponse? _defaultInstance;

  /// The message as stored after the edit (edited_at set).
  @$pb.TagNumber(1)
  Message get message => $_getN(0);
  @$pb.TagNumber(1)
  set message(Message value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessage() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessage() => $_clearField(1);
  @$pb.TagNumber(1)
  Message ensureMessage() => $_ensure(0);
}

class SetMessageTimerRequest extends $pb.GeneratedMessage {
  factory SetMessageTimerRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $fixnum.Int64? ttlSeconds,
  }) {
    final result = SetMessageTimerRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (ttlSeconds != null) result.ttlSeconds = ttlSeconds;
    return result;
  }

  SetMessageTimerRequest._();

  factory SetMessageTimerRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetMessageTimerRequest()..mergeFromBuffer(data, registry);
  factory SetMessageTimerRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetMessageTimerRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetMessageTimerRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SetMessageTimerRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aInt64(3, _omitFieldNames ? '' : 'ttlSeconds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMessageTimerRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMessageTimerRequest copyWith(
          void Function(SetMessageTimerRequest) updates) =>
      super.copyWith((message) => updates(message as SetMessageTimerRequest))
          as SetMessageTimerRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetMessageTimerRequest() / SetMessageTimerRequest.new instead')
  static SetMessageTimerRequest create() => SetMessageTimerRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetMessageTimerRequest._();
  @$core.override
  SetMessageTimerRequest createEmptyInstance() => SetMessageTimerRequest._();
  @$core.pragma('dart2js:noInline')
  static SetMessageTimerRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetMessageTimerRequest>(
          SetMessageTimerRequest.$_createMessage);
  static SetMessageTimerRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  /// 0, 86400, 604800 or 7776000.
  @$pb.TagNumber(3)
  $fixnum.Int64 get ttlSeconds => $_getI64(2);
  @$pb.TagNumber(3)
  set ttlSeconds($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTtlSeconds() => $_has(2);
  @$pb.TagNumber(3)
  void clearTtlSeconds() => $_clearField(3);
}

class SetMessageTimerResponse extends $pb.GeneratedMessage {
  factory SetMessageTimerResponse({
    $fixnum.Int64? ttlSeconds,
  }) {
    final result = SetMessageTimerResponse._();
    if (ttlSeconds != null) result.ttlSeconds = ttlSeconds;
    return result;
  }

  SetMessageTimerResponse._();

  factory SetMessageTimerResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetMessageTimerResponse()..mergeFromBuffer(data, registry);
  factory SetMessageTimerResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetMessageTimerResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetMessageTimerResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SetMessageTimerResponse.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'ttlSeconds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMessageTimerResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMessageTimerResponse copyWith(
          void Function(SetMessageTimerResponse) updates) =>
      super.copyWith((message) => updates(message as SetMessageTimerResponse))
          as SetMessageTimerResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetMessageTimerResponse() / SetMessageTimerResponse.new instead')
  static SetMessageTimerResponse create() => SetMessageTimerResponse._();
  static $pb.GeneratedMessage $_createMessage() => SetMessageTimerResponse._();
  @$core.override
  SetMessageTimerResponse createEmptyInstance() => SetMessageTimerResponse._();
  @$core.pragma('dart2js:noInline')
  static SetMessageTimerResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetMessageTimerResponse>(
          SetMessageTimerResponse.$_createMessage);
  static SetMessageTimerResponse? _defaultInstance;

  /// The conversation's timer after the call.
  @$pb.TagNumber(1)
  $fixnum.Int64 get ttlSeconds => $_getI64(0);
  @$pb.TagNumber(1)
  set ttlSeconds($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTtlSeconds() => $_has(0);
  @$pb.TagNumber(1)
  void clearTtlSeconds() => $_clearField(1);
}

class TombstoneOwnMessageRequest extends $pb.GeneratedMessage {
  factory TombstoneOwnMessageRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $core.String? messageId,
  }) {
    final result = TombstoneOwnMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (messageId != null) result.messageId = messageId;
    return result;
  }

  TombstoneOwnMessageRequest._();

  factory TombstoneOwnMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TombstoneOwnMessageRequest()..mergeFromBuffer(data, registry);
  factory TombstoneOwnMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TombstoneOwnMessageRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TombstoneOwnMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: TombstoneOwnMessageRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOS(3, _omitFieldNames ? '' : 'messageId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TombstoneOwnMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TombstoneOwnMessageRequest copyWith(
          void Function(TombstoneOwnMessageRequest) updates) =>
      super.copyWith(
              (message) => updates(message as TombstoneOwnMessageRequest))
          as TombstoneOwnMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TombstoneOwnMessageRequest() / TombstoneOwnMessageRequest.new instead')
  static TombstoneOwnMessageRequest create() => TombstoneOwnMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      TombstoneOwnMessageRequest._();
  @$core.override
  TombstoneOwnMessageRequest createEmptyInstance() =>
      TombstoneOwnMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static TombstoneOwnMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TombstoneOwnMessageRequest>(
          TombstoneOwnMessageRequest.$_createMessage);
  static TombstoneOwnMessageRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get messageId => $_getSZ(2);
  @$pb.TagNumber(3)
  set messageId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);
}

class TombstoneOwnMessageResponse extends $pb.GeneratedMessage {
  factory TombstoneOwnMessageResponse() => TombstoneOwnMessageResponse._();

  TombstoneOwnMessageResponse._();

  factory TombstoneOwnMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TombstoneOwnMessageResponse()..mergeFromBuffer(data, registry);
  factory TombstoneOwnMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TombstoneOwnMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TombstoneOwnMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: TombstoneOwnMessageResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TombstoneOwnMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TombstoneOwnMessageResponse copyWith(
          void Function(TombstoneOwnMessageResponse) updates) =>
      super.copyWith(
              (message) => updates(message as TombstoneOwnMessageResponse))
          as TombstoneOwnMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use TombstoneOwnMessageResponse() / TombstoneOwnMessageResponse.new instead')
  static TombstoneOwnMessageResponse create() =>
      TombstoneOwnMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      TombstoneOwnMessageResponse._();
  @$core.override
  TombstoneOwnMessageResponse createEmptyInstance() =>
      TombstoneOwnMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static TombstoneOwnMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TombstoneOwnMessageResponse>(
          TombstoneOwnMessageResponse.$_createMessage);
  static TombstoneOwnMessageResponse? _defaultInstance;
}

class CreateRealtimeTicketRequest extends $pb.GeneratedMessage {
  factory CreateRealtimeTicketRequest() => CreateRealtimeTicketRequest._();

  CreateRealtimeTicketRequest._();

  factory CreateRealtimeTicketRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateRealtimeTicketRequest()..mergeFromBuffer(data, registry);
  factory CreateRealtimeTicketRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateRealtimeTicketRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateRealtimeTicketRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateRealtimeTicketRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateRealtimeTicketRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateRealtimeTicketRequest copyWith(
          void Function(CreateRealtimeTicketRequest) updates) =>
      super.copyWith(
              (message) => updates(message as CreateRealtimeTicketRequest))
          as CreateRealtimeTicketRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateRealtimeTicketRequest() / CreateRealtimeTicketRequest.new instead')
  static CreateRealtimeTicketRequest create() =>
      CreateRealtimeTicketRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateRealtimeTicketRequest._();
  @$core.override
  CreateRealtimeTicketRequest createEmptyInstance() =>
      CreateRealtimeTicketRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateRealtimeTicketRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateRealtimeTicketRequest>(
          CreateRealtimeTicketRequest.$_createMessage);
  static CreateRealtimeTicketRequest? _defaultInstance;
}

class CreateRealtimeTicketResponse extends $pb.GeneratedMessage {
  factory CreateRealtimeTicketResponse({
    $core.String? ticket,
    $fixnum.Int64? expiresInSeconds,
  }) {
    final result = CreateRealtimeTicketResponse._();
    if (ticket != null) result.ticket = ticket;
    if (expiresInSeconds != null) result.expiresInSeconds = expiresInSeconds;
    return result;
  }

  CreateRealtimeTicketResponse._();

  factory CreateRealtimeTicketResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateRealtimeTicketResponse()..mergeFromBuffer(data, registry);
  factory CreateRealtimeTicketResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateRealtimeTicketResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateRealtimeTicketResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateRealtimeTicketResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'ticket')
    ..aInt64(2, _omitFieldNames ? '' : 'expiresInSeconds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateRealtimeTicketResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateRealtimeTicketResponse copyWith(
          void Function(CreateRealtimeTicketResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CreateRealtimeTicketResponse))
          as CreateRealtimeTicketResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateRealtimeTicketResponse() / CreateRealtimeTicketResponse.new instead')
  static CreateRealtimeTicketResponse create() =>
      CreateRealtimeTicketResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateRealtimeTicketResponse._();
  @$core.override
  CreateRealtimeTicketResponse createEmptyInstance() =>
      CreateRealtimeTicketResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateRealtimeTicketResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateRealtimeTicketResponse>(
          CreateRealtimeTicketResponse.$_createMessage);
  static CreateRealtimeTicketResponse? _defaultInstance;

  /// Opaque short-lived ticket for /ws/messaging, sent as the WebSocket subprotocol "ticket.<ticket>" next to "dzeroth.v1". Never put it in
  /// the address: request logs keep addresses.
  @$pb.TagNumber(1)
  $core.String get ticket => $_getSZ(0);
  @$pb.TagNumber(1)
  set ticket($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTicket() => $_has(0);
  @$pb.TagNumber(1)
  void clearTicket() => $_clearField(1);

  /// Ticket lifetime in seconds.
  @$pb.TagNumber(2)
  $fixnum.Int64 get expiresInSeconds => $_getI64(1);
  @$pb.TagNumber(2)
  set expiresInSeconds($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExpiresInSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearExpiresInSeconds() => $_clearField(2);
}

/// The group creation that starts encryption, sent with the conversation's first encrypted message. Its commit is the
/// commit built on generation 1, epoch 0; the conversation then stands at (1, 1), the pair of the accompanying message.
class MlsInit extends $pb.GeneratedMessage {
  factory MlsInit({
    $core.List<$core.int>? commit,
    $core.List<$core.int>? welcome,
    $core.Iterable<$core.String>? welcomeDeviceIds,
  }) {
    final result = MlsInit._();
    if (commit != null) result.commit = commit;
    if (welcome != null) result.welcome = welcome;
    if (welcomeDeviceIds != null)
      result.welcomeDeviceIds.addAll(welcomeDeviceIds);
    return result;
  }

  MlsInit._();

  factory MlsInit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MlsInit()..mergeFromBuffer(data, registry);
  factory MlsInit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MlsInit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MlsInit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MlsInit.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'commit', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..pPS(3, _omitFieldNames ? '' : 'welcomeDeviceIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MlsInit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MlsInit copyWith(void Function(MlsInit) updates) =>
      super.copyWith((message) => updates(message as MlsInit)) as MlsInit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MlsInit() / MlsInit.new instead')
  static MlsInit create() => MlsInit._();
  static $pb.GeneratedMessage $_createMessage() => MlsInit._();
  @$core.override
  MlsInit createEmptyInstance() => MlsInit._();
  @$core.pragma('dart2js:noInline')
  static MlsInit getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MlsInit>(MlsInit.$_createMessage);
  static MlsInit? _defaultInstance;

  /// The MLS commit that creates the group, 1-16384 bytes (VALIDATION "commit"). Stored as the commit record (1, 0).
  @$pb.TagNumber(1)
  $core.List<$core.int> get commit => $_getN(0);
  @$pb.TagNumber(1)
  set commit($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommit() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommit() => $_clearField(1);

  /// The MLS Welcome for the members, 1-65536 bytes (VALIDATION "welcome"). Stored once per welcome_device_ids entry,
  /// replacing that device's earlier welcome for this conversation if any (at most one per conversation per device).
  @$pb.TagNumber(2)
  $core.List<$core.int> get welcome => $_getN(1);
  @$pb.TagNumber(2)
  set welcome($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasWelcome() => $_has(1);
  @$pb.TagNumber(2)
  void clearWelcome() => $_clearField(2);

  /// Format, checked before any lookup: 1-10 distinct device ids, each [A-Za-z0-9_-]{16,64}, else VALIDATION
  /// "welcome_device_ids". Active-device check, answered only after every NOT_FOUND and CANNOT_MESSAGE refusal: each
  /// id is an active registered device of the caller or the recipient, at least one of them the recipient's, else the
  /// same VALIDATION "welcome_device_ids" without saying which id failed. The sending device itself needs no welcome.
  /// Device ids, not user references.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get welcomeDeviceIds => $_getList(2);
}

class SendMessageResponse extends $pb.GeneratedMessage {
  factory SendMessageResponse({
    Message? message,
    Conversation? conversation,
  }) {
    final result = SendMessageResponse._();
    if (message != null) result.message = message;
    if (conversation != null) result.conversation = conversation;
    return result;
  }

  SendMessageResponse._();

  factory SendMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendMessageResponse()..mergeFromBuffer(data, registry);
  factory SendMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SendMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SendMessageResponse.$_createMessage)
    ..aOM<Message>(1, _omitFieldNames ? '' : 'message',
        subBuilder: Message.$_createMessage)
    ..aOM<Conversation>(2, _omitFieldNames ? '' : 'conversation',
        subBuilder: Conversation.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendMessageResponse copyWith(void Function(SendMessageResponse) updates) =>
      super.copyWith((message) => updates(message as SendMessageResponse))
          as SendMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use SendMessageResponse() / SendMessageResponse.new instead')
  static SendMessageResponse create() => SendMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() => SendMessageResponse._();
  @$core.override
  SendMessageResponse createEmptyInstance() => SendMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static SendMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SendMessageResponse>(
          SendMessageResponse.$_createMessage);
  static SendMessageResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Message get message => $_getN(0);
  @$pb.TagNumber(1)
  set message(Message value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessage() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessage() => $_clearField(1);
  @$pb.TagNumber(1)
  Message ensureMessage() => $_ensure(0);

  @$pb.TagNumber(2)
  Conversation get conversation => $_getN(1);
  @$pb.TagNumber(2)
  set conversation(Conversation value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasConversation() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversation() => $_clearField(2);
  @$pb.TagNumber(2)
  Conversation ensureConversation() => $_ensure(1);
}

/// The post a share would carry. No idempotency_key: the RPC is read-only (NO_SIDE_EFFECTS), the convention covers
/// mutations, and a retry is the same question.
class CheckPostShareRequest extends $pb.GeneratedMessage {
  factory CheckPostShareRequest({
    $core.String? postId,
  }) {
    final result = CheckPostShareRequest._();
    if (postId != null) result.postId = postId;
    return result;
  }

  CheckPostShareRequest._();

  factory CheckPostShareRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckPostShareRequest()..mergeFromBuffer(data, registry);
  factory CheckPostShareRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckPostShareRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckPostShareRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CheckPostShareRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'postId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckPostShareRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckPostShareRequest copyWith(
          void Function(CheckPostShareRequest) updates) =>
      super.copyWith((message) => updates(message as CheckPostShareRequest))
          as CheckPostShareRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CheckPostShareRequest() / CheckPostShareRequest.new instead')
  static CheckPostShareRequest create() => CheckPostShareRequest._();
  static $pb.GeneratedMessage $_createMessage() => CheckPostShareRequest._();
  @$core.override
  CheckPostShareRequest createEmptyInstance() => CheckPostShareRequest._();
  @$core.pragma('dart2js:noInline')
  static CheckPostShareRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckPostShareRequest>(
          CheckPostShareRequest.$_createMessage);
  static CheckPostShareRequest? _defaultInstance;

  /// 19-digit post id; a REPOST id is checked on itself and on its original.
  @$pb.TagNumber(1)
  $core.String get postId => $_getSZ(0);
  @$pb.TagNumber(1)
  set postId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPostId() => $_clearField(1);
}

/// Present only when the share is allowed; every refusal is an error (the SendMessage bytes).
class CheckPostShareResponse extends $pb.GeneratedMessage {
  factory CheckPostShareResponse({
    $core.String? sharedPostId,
  }) {
    final result = CheckPostShareResponse._();
    if (sharedPostId != null) result.sharedPostId = sharedPostId;
    return result;
  }

  CheckPostShareResponse._();

  factory CheckPostShareResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckPostShareResponse()..mergeFromBuffer(data, registry);
  factory CheckPostShareResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CheckPostShareResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CheckPostShareResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CheckPostShareResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'sharedPostId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckPostShareResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CheckPostShareResponse copyWith(
          void Function(CheckPostShareResponse) updates) =>
      super.copyWith((message) => updates(message as CheckPostShareResponse))
          as CheckPostShareResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CheckPostShareResponse() / CheckPostShareResponse.new instead')
  static CheckPostShareResponse create() => CheckPostShareResponse._();
  static $pb.GeneratedMessage $_createMessage() => CheckPostShareResponse._();
  @$core.override
  CheckPostShareResponse createEmptyInstance() => CheckPostShareResponse._();
  @$core.pragma('dart2js:noInline')
  static CheckPostShareResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CheckPostShareResponse>(
          CheckPostShareResponse.$_createMessage);
  static CheckPostShareResponse? _defaultInstance;

  /// The id SendMessage would store: the original's for a REPOST id, else post_id. Put this in MessageContent.
  @$pb.TagNumber(1)
  $core.String get sharedPostId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sharedPostId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSharedPostId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSharedPostId() => $_clearField(1);
}

class ListConversationsRequest extends $pb.GeneratedMessage {
  factory ListConversationsRequest({
    Folder? folder,
    $core.int? pageSize,
    $core.String? pageToken,
    $core.String? sinceToken,
  }) {
    final result = ListConversationsRequest._();
    if (folder != null) result.folder = folder;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    return result;
  }

  ListConversationsRequest._();

  factory ListConversationsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationsRequest()..mergeFromBuffer(data, registry);
  factory ListConversationsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListConversationsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListConversationsRequest.$_createMessage)
    ..aE<Folder>(1, _omitFieldNames ? '' : 'folder', enumValues: Folder.values)
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..aOS(4, _omitFieldNames ? '' : 'sinceToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationsRequest copyWith(
          void Function(ListConversationsRequest) updates) =>
      super.copyWith((message) => updates(message as ListConversationsRequest))
          as ListConversationsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListConversationsRequest() / ListConversationsRequest.new instead')
  static ListConversationsRequest create() => ListConversationsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListConversationsRequest._();
  @$core.override
  ListConversationsRequest createEmptyInstance() =>
      ListConversationsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListConversationsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListConversationsRequest>(
          ListConversationsRequest.$_createMessage);
  static ListConversationsRequest? _defaultInstance;

  /// INBOX, REQUESTS or ARCHIVED. ARCHIVED needs "inbox_organize" (FEATURE_DISABLED otherwise), is ordered by when each
  /// conversation was archived, latest first, and has no since_token: open it with a first page. An INBOX page holds
  /// archived conversations too, marked settings.archived.
  @$pb.TagNumber(1)
  Folder get folder => $_getN(0);
  @$pb.TagNumber(1)
  set folder(Folder value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasFolder() => $_has(0);
  @$pb.TagNumber(1)
  void clearFolder() => $_clearField(1);

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get sinceToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set sinceToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSinceToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearSinceToken() => $_clearField(4);
}

class ListConversationsResponse extends $pb.GeneratedMessage {
  factory ListConversationsResponse({
    $core.Iterable<Conversation>? conversations,
    $core.String? nextPageToken,
    $core.String? sinceToken,
    $fixnum.Int64? requestCount,
    $core.Iterable<Conversation>? pinned,
    $fixnum.Int64? archivedCount,
  }) {
    final result = ListConversationsResponse._();
    if (conversations != null) result.conversations.addAll(conversations);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    if (requestCount != null) result.requestCount = requestCount;
    if (pinned != null) result.pinned.addAll(pinned);
    if (archivedCount != null) result.archivedCount = archivedCount;
    return result;
  }

  ListConversationsResponse._();

  factory ListConversationsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationsResponse()..mergeFromBuffer(data, registry);
  factory ListConversationsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListConversationsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListConversationsResponse.$_createMessage)
    ..pPM<Conversation>(1, _omitFieldNames ? '' : 'conversations',
        subBuilder: Conversation.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOS(3, _omitFieldNames ? '' : 'sinceToken')
    ..aInt64(4, _omitFieldNames ? '' : 'requestCount')
    ..pPM<Conversation>(5, _omitFieldNames ? '' : 'pinned',
        subBuilder: Conversation.$_createMessage)
    ..aInt64(6, _omitFieldNames ? '' : 'archivedCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationsResponse copyWith(
          void Function(ListConversationsResponse) updates) =>
      super.copyWith((message) => updates(message as ListConversationsResponse))
          as ListConversationsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListConversationsResponse() / ListConversationsResponse.new instead')
  static ListConversationsResponse create() => ListConversationsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListConversationsResponse._();
  @$core.override
  ListConversationsResponse createEmptyInstance() =>
      ListConversationsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListConversationsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListConversationsResponse>(
          ListConversationsResponse.$_createMessage);
  static ListConversationsResponse? _defaultInstance;

  /// Most recent activity first.
  @$pb.TagNumber(1)
  $pb.PbList<Conversation> get conversations => $_getList(0);

  /// "" => no older conversations.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Persist with the cached list; send on the next refresh.
  @$pb.TagNumber(3)
  $core.String get sinceToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set sinceToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSinceToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearSinceToken() => $_clearField(3);

  /// Pending message requests ("Message requests (N)"): set on every INBOX first page and since refresh; 0 on an older
  /// page and on REQUESTS. Authoritative on an INBOX response, including 0.
  @$pb.TagNumber(4)
  $fixnum.Int64 get requestCount => $_getI64(3);
  @$pb.TagNumber(4)
  set requestCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRequestCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearRequestCount() => $_clearField(4);

  /// An INBOX first page: the caller's pinned conversations that are not on this page.
  @$pb.TagNumber(5)
  $pb.PbList<Conversation> get pinned => $_getList(4);

  /// Archived conversations, at most 100: set where request_count is, while "inbox_organize" is on for the caller.
  @$pb.TagNumber(6)
  $fixnum.Int64 get archivedCount => $_getI64(5);
  @$pb.TagNumber(6)
  set archivedCount($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasArchivedCount() => $_has(5);
  @$pb.TagNumber(6)
  void clearArchivedCount() => $_clearField(6);
}

class ListMessagesRequest extends $pb.GeneratedMessage {
  factory ListMessagesRequest({
    $core.String? conversationId,
    $core.int? pageSize,
    $core.String? pageToken,
    $core.String? sinceToken,
  }) {
    final result = ListMessagesRequest._();
    if (conversationId != null) result.conversationId = conversationId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    return result;
  }

  ListMessagesRequest._();

  factory ListMessagesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessagesRequest()..mergeFromBuffer(data, registry);
  factory ListMessagesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessagesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessagesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessagesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..aOS(4, _omitFieldNames ? '' : 'sinceToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessagesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessagesRequest copyWith(void Function(ListMessagesRequest) updates) =>
      super.copyWith((message) => updates(message as ListMessagesRequest))
          as ListMessagesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListMessagesRequest() / ListMessagesRequest.new instead')
  static ListMessagesRequest create() => ListMessagesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListMessagesRequest._();
  @$core.override
  ListMessagesRequest createEmptyInstance() => ListMessagesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMessagesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessagesRequest>(
          ListMessagesRequest.$_createMessage);
  static ListMessagesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get sinceToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set sinceToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSinceToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearSinceToken() => $_clearField(4);
}

class ListMessagesResponse extends $pb.GeneratedMessage {
  factory ListMessagesResponse({
    $core.Iterable<Message>? messages,
    Conversation? conversation,
    $core.String? nextPageToken,
    $core.String? sinceToken,
    $core.String? gapPageToken,
  }) {
    final result = ListMessagesResponse._();
    if (messages != null) result.messages.addAll(messages);
    if (conversation != null) result.conversation = conversation;
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    if (gapPageToken != null) result.gapPageToken = gapPageToken;
    return result;
  }

  ListMessagesResponse._();

  factory ListMessagesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessagesResponse()..mergeFromBuffer(data, registry);
  factory ListMessagesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessagesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessagesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessagesResponse.$_createMessage)
    ..pPM<Message>(1, _omitFieldNames ? '' : 'messages',
        subBuilder: Message.$_createMessage)
    ..aOM<Conversation>(2, _omitFieldNames ? '' : 'conversation',
        subBuilder: Conversation.$_createMessage)
    ..aOS(3, _omitFieldNames ? '' : 'nextPageToken')
    ..aOS(4, _omitFieldNames ? '' : 'sinceToken')
    ..aOS(5, _omitFieldNames ? '' : 'gapPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessagesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessagesResponse copyWith(void Function(ListMessagesResponse) updates) =>
      super.copyWith((message) => updates(message as ListMessagesResponse))
          as ListMessagesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMessagesResponse() / ListMessagesResponse.new instead')
  static ListMessagesResponse create() => ListMessagesResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListMessagesResponse._();
  @$core.override
  ListMessagesResponse createEmptyInstance() => ListMessagesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMessagesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessagesResponse>(
          ListMessagesResponse.$_createMessage);
  static ListMessagesResponse? _defaultInstance;

  /// Newest first.
  @$pb.TagNumber(1)
  $pb.PbList<Message> get messages => $_getList(0);

  /// Set on a first or older page; UNSET on a since response (keep the cached one).
  @$pb.TagNumber(2)
  Conversation get conversation => $_getN(1);
  @$pb.TagNumber(2)
  set conversation(Conversation value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasConversation() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversation() => $_clearField(2);
  @$pb.TagNumber(2)
  Conversation ensureConversation() => $_ensure(1);

  /// "" => no older messages.
  @$pb.TagNumber(3)
  $core.String get nextPageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set nextPageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNextPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearNextPageToken() => $_clearField(3);

  /// Persist with the cached messages; send on the next poll.
  @$pb.TagNumber(4)
  $core.String get sinceToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set sinceToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSinceToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearSinceToken() => $_clearField(4);

  /// Non-empty => a refresh gap exists below the returned messages (see the token contract).
  @$pb.TagNumber(5)
  $core.String get gapPageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set gapPageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasGapPageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearGapPageToken() => $_clearField(5);
}

class MarkConversationReadRequest extends $pb.GeneratedMessage {
  factory MarkConversationReadRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
  }) {
    final result = MarkConversationReadRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    return result;
  }

  MarkConversationReadRequest._();

  factory MarkConversationReadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkConversationReadRequest()..mergeFromBuffer(data, registry);
  factory MarkConversationReadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkConversationReadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkConversationReadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MarkConversationReadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkConversationReadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkConversationReadRequest copyWith(
          void Function(MarkConversationReadRequest) updates) =>
      super.copyWith(
              (message) => updates(message as MarkConversationReadRequest))
          as MarkConversationReadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkConversationReadRequest() / MarkConversationReadRequest.new instead')
  static MarkConversationReadRequest create() =>
      MarkConversationReadRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      MarkConversationReadRequest._();
  @$core.override
  MarkConversationReadRequest createEmptyInstance() =>
      MarkConversationReadRequest._();
  @$core.pragma('dart2js:noInline')
  static MarkConversationReadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkConversationReadRequest>(
          MarkConversationReadRequest.$_createMessage);
  static MarkConversationReadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);
}

class MarkConversationReadResponse extends $pb.GeneratedMessage {
  factory MarkConversationReadResponse() => MarkConversationReadResponse._();

  MarkConversationReadResponse._();

  factory MarkConversationReadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkConversationReadResponse()..mergeFromBuffer(data, registry);
  factory MarkConversationReadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkConversationReadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkConversationReadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MarkConversationReadResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkConversationReadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkConversationReadResponse copyWith(
          void Function(MarkConversationReadResponse) updates) =>
      super.copyWith(
              (message) => updates(message as MarkConversationReadResponse))
          as MarkConversationReadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkConversationReadResponse() / MarkConversationReadResponse.new instead')
  static MarkConversationReadResponse create() =>
      MarkConversationReadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      MarkConversationReadResponse._();
  @$core.override
  MarkConversationReadResponse createEmptyInstance() =>
      MarkConversationReadResponse._();
  @$core.pragma('dart2js:noInline')
  static MarkConversationReadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkConversationReadResponse>(
          MarkConversationReadResponse.$_createMessage);
  static MarkConversationReadResponse? _defaultInstance;
}

class AcceptMessageRequestRequest extends $pb.GeneratedMessage {
  factory AcceptMessageRequestRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
  }) {
    final result = AcceptMessageRequestRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    return result;
  }

  AcceptMessageRequestRequest._();

  factory AcceptMessageRequestRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AcceptMessageRequestRequest()..mergeFromBuffer(data, registry);
  factory AcceptMessageRequestRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AcceptMessageRequestRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AcceptMessageRequestRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AcceptMessageRequestRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AcceptMessageRequestRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AcceptMessageRequestRequest copyWith(
          void Function(AcceptMessageRequestRequest) updates) =>
      super.copyWith(
              (message) => updates(message as AcceptMessageRequestRequest))
          as AcceptMessageRequestRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AcceptMessageRequestRequest() / AcceptMessageRequestRequest.new instead')
  static AcceptMessageRequestRequest create() =>
      AcceptMessageRequestRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      AcceptMessageRequestRequest._();
  @$core.override
  AcceptMessageRequestRequest createEmptyInstance() =>
      AcceptMessageRequestRequest._();
  @$core.pragma('dart2js:noInline')
  static AcceptMessageRequestRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AcceptMessageRequestRequest>(
          AcceptMessageRequestRequest.$_createMessage);
  static AcceptMessageRequestRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);
}

class AcceptMessageRequestResponse extends $pb.GeneratedMessage {
  factory AcceptMessageRequestResponse() => AcceptMessageRequestResponse._();

  AcceptMessageRequestResponse._();

  factory AcceptMessageRequestResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AcceptMessageRequestResponse()..mergeFromBuffer(data, registry);
  factory AcceptMessageRequestResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AcceptMessageRequestResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AcceptMessageRequestResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AcceptMessageRequestResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AcceptMessageRequestResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AcceptMessageRequestResponse copyWith(
          void Function(AcceptMessageRequestResponse) updates) =>
      super.copyWith(
              (message) => updates(message as AcceptMessageRequestResponse))
          as AcceptMessageRequestResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AcceptMessageRequestResponse() / AcceptMessageRequestResponse.new instead')
  static AcceptMessageRequestResponse create() =>
      AcceptMessageRequestResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      AcceptMessageRequestResponse._();
  @$core.override
  AcceptMessageRequestResponse createEmptyInstance() =>
      AcceptMessageRequestResponse._();
  @$core.pragma('dart2js:noInline')
  static AcceptMessageRequestResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AcceptMessageRequestResponse>(
          AcceptMessageRequestResponse.$_createMessage);
  static AcceptMessageRequestResponse? _defaultInstance;
}

class DeleteConversationRequest extends $pb.GeneratedMessage {
  factory DeleteConversationRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
  }) {
    final result = DeleteConversationRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    return result;
  }

  DeleteConversationRequest._();

  factory DeleteConversationRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteConversationRequest()..mergeFromBuffer(data, registry);
  factory DeleteConversationRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteConversationRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteConversationRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: DeleteConversationRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteConversationRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteConversationRequest copyWith(
          void Function(DeleteConversationRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteConversationRequest))
          as DeleteConversationRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteConversationRequest() / DeleteConversationRequest.new instead')
  static DeleteConversationRequest create() => DeleteConversationRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      DeleteConversationRequest._();
  @$core.override
  DeleteConversationRequest createEmptyInstance() =>
      DeleteConversationRequest._();
  @$core.pragma('dart2js:noInline')
  static DeleteConversationRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteConversationRequest>(
          DeleteConversationRequest.$_createMessage);
  static DeleteConversationRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);
}

class DeleteConversationResponse extends $pb.GeneratedMessage {
  factory DeleteConversationResponse() => DeleteConversationResponse._();

  DeleteConversationResponse._();

  factory DeleteConversationResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteConversationResponse()..mergeFromBuffer(data, registry);
  factory DeleteConversationResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteConversationResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteConversationResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: DeleteConversationResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteConversationResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteConversationResponse copyWith(
          void Function(DeleteConversationResponse) updates) =>
      super.copyWith(
              (message) => updates(message as DeleteConversationResponse))
          as DeleteConversationResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteConversationResponse() / DeleteConversationResponse.new instead')
  static DeleteConversationResponse create() => DeleteConversationResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      DeleteConversationResponse._();
  @$core.override
  DeleteConversationResponse createEmptyInstance() =>
      DeleteConversationResponse._();
  @$core.pragma('dart2js:noInline')
  static DeleteConversationResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteConversationResponse>(
          DeleteConversationResponse.$_createMessage);
  static DeleteConversationResponse? _defaultInstance;
}

class ListMessageSuggestionsRequest extends $pb.GeneratedMessage {
  factory ListMessageSuggestionsRequest({
    $core.int? limit,
  }) {
    final result = ListMessageSuggestionsRequest._();
    if (limit != null) result.limit = limit;
    return result;
  }

  ListMessageSuggestionsRequest._();

  factory ListMessageSuggestionsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageSuggestionsRequest()..mergeFromBuffer(data, registry);
  factory ListMessageSuggestionsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageSuggestionsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessageSuggestionsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessageSuggestionsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'limit')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageSuggestionsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageSuggestionsRequest copyWith(
          void Function(ListMessageSuggestionsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ListMessageSuggestionsRequest))
          as ListMessageSuggestionsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMessageSuggestionsRequest() / ListMessageSuggestionsRequest.new instead')
  static ListMessageSuggestionsRequest create() =>
      ListMessageSuggestionsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListMessageSuggestionsRequest._();
  @$core.override
  ListMessageSuggestionsRequest createEmptyInstance() =>
      ListMessageSuggestionsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMessageSuggestionsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessageSuggestionsRequest>(
          ListMessageSuggestionsRequest.$_createMessage);
  static ListMessageSuggestionsRequest? _defaultInstance;

  /// 0 => 10; max 20 (clamped); negative => VALIDATION "limit".
  @$pb.TagNumber(1)
  $core.int get limit => $_getIZ(0);
  @$pb.TagNumber(1)
  set limit($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasLimit() => $_has(0);
  @$pb.TagNumber(1)
  void clearLimit() => $_clearField(1);
}

class MessageSuggestion extends $pb.GeneratedMessage {
  factory MessageSuggestion({
    $1.AuthorSnapshot? user,
    MessageSuggestionReason? reason,
    $3.BeaconActivity? planActivity,
    $core.String? communityId,
    $core.String? communityName,
  }) {
    final result = MessageSuggestion._();
    if (user != null) result.user = user;
    if (reason != null) result.reason = reason;
    if (planActivity != null) result.planActivity = planActivity;
    if (communityId != null) result.communityId = communityId;
    if (communityName != null) result.communityName = communityName;
    return result;
  }

  MessageSuggestion._();

  factory MessageSuggestion.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSuggestion()..mergeFromBuffer(data, registry);
  factory MessageSuggestion.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageSuggestion()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageSuggestion',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageSuggestion.$_createMessage)
    ..aOM<$1.AuthorSnapshot>(1, _omitFieldNames ? '' : 'user',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aE<MessageSuggestionReason>(2, _omitFieldNames ? '' : 'reason',
        enumValues: MessageSuggestionReason.values)
    ..aE<$3.BeaconActivity>(3, _omitFieldNames ? '' : 'planActivity',
        enumValues: $3.BeaconActivity.values)
    ..aOS(4, _omitFieldNames ? '' : 'communityId')
    ..aOS(5, _omitFieldNames ? '' : 'communityName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSuggestion clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageSuggestion copyWith(void Function(MessageSuggestion) updates) =>
      super.copyWith((message) => updates(message as MessageSuggestion))
          as MessageSuggestion;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageSuggestion() / MessageSuggestion.new instead')
  static MessageSuggestion create() => MessageSuggestion._();
  static $pb.GeneratedMessage $_createMessage() => MessageSuggestion._();
  @$core.override
  MessageSuggestion createEmptyInstance() => MessageSuggestion._();
  @$core.pragma('dart2js:noInline')
  static MessageSuggestion getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageSuggestion>(
          MessageSuggestion.$_createMessage);
  static MessageSuggestion? _defaultInstance;

  /// Live row from identity (up to 60 s stale); is_private is set as on other live rows.
  @$pb.TagNumber(1)
  $1.AuthorSnapshot get user => $_getN(0);
  @$pb.TagNumber(1)
  set user($1.AuthorSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasUser() => $_has(0);
  @$pb.TagNumber(1)
  void clearUser() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.AuthorSnapshot ensureUser() => $_ensure(0);

  @$pb.TagNumber(2)
  MessageSuggestionReason get reason => $_getN(1);
  @$pb.TagNumber(2)
  set reason(MessageSuggestionReason value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReason() => $_has(1);
  @$pb.TagNumber(2)
  void clearReason() => $_clearField(2);

  /// MET_ON_PLAN only: the plan's activity.
  @$pb.TagNumber(3)
  $3.BeaconActivity get planActivity => $_getN(2);
  @$pb.TagNumber(3)
  set planActivity($3.BeaconActivity value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasPlanActivity() => $_has(2);
  @$pb.TagNumber(3)
  void clearPlanActivity() => $_clearField(3);

  /// COMMUNITY_MEMBER only: the community (19-digit Snowflake) and its current name.
  @$pb.TagNumber(4)
  $core.String get communityId => $_getSZ(3);
  @$pb.TagNumber(4)
  set communityId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCommunityId() => $_has(3);
  @$pb.TagNumber(4)
  void clearCommunityId() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get communityName => $_getSZ(4);
  @$pb.TagNumber(5)
  set communityName($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCommunityName() => $_has(4);
  @$pb.TagNumber(5)
  void clearCommunityName() => $_clearField(5);
}

class ListMessageSuggestionsResponse extends $pb.GeneratedMessage {
  factory ListMessageSuggestionsResponse({
    $core.Iterable<MessageSuggestion>? suggestions,
  }) {
    final result = ListMessageSuggestionsResponse._();
    if (suggestions != null) result.suggestions.addAll(suggestions);
    return result;
  }

  ListMessageSuggestionsResponse._();

  factory ListMessageSuggestionsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageSuggestionsResponse()..mergeFromBuffer(data, registry);
  factory ListMessageSuggestionsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageSuggestionsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessageSuggestionsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessageSuggestionsResponse.$_createMessage)
    ..pPM<MessageSuggestion>(1, _omitFieldNames ? '' : 'suggestions',
        subBuilder: MessageSuggestion.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageSuggestionsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageSuggestionsResponse copyWith(
          void Function(ListMessageSuggestionsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListMessageSuggestionsResponse))
          as ListMessageSuggestionsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMessageSuggestionsResponse() / ListMessageSuggestionsResponse.new instead')
  static ListMessageSuggestionsResponse create() =>
      ListMessageSuggestionsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListMessageSuggestionsResponse._();
  @$core.override
  ListMessageSuggestionsResponse createEmptyInstance() =>
      ListMessageSuggestionsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMessageSuggestionsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessageSuggestionsResponse>(
          ListMessageSuggestionsResponse.$_createMessage);
  static ListMessageSuggestionsResponse? _defaultInstance;

  /// Source order (see ListMessageSuggestions); at most limit.
  @$pb.TagNumber(1)
  $pb.PbList<MessageSuggestion> get suggestions => $_getList(0);
}

class CommitConversationRequest extends $pb.GeneratedMessage {
  factory CommitConversationRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? commit,
    $core.List<$core.int>? welcome,
    $core.Iterable<$core.String>? welcomeDeviceIds,
    $core.bool? reset,
  }) {
    final result = CommitConversationRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (commit != null) result.commit = commit;
    if (welcome != null) result.welcome = welcome;
    if (welcomeDeviceIds != null)
      result.welcomeDeviceIds.addAll(welcomeDeviceIds);
    if (reset != null) result.reset = reset;
    return result;
  }

  CommitConversationRequest._();

  factory CommitConversationRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitConversationRequest()..mergeFromBuffer(data, registry);
  factory CommitConversationRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitConversationRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommitConversationRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CommitConversationRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'commit', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        6, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..pPS(7, _omitFieldNames ? '' : 'welcomeDeviceIds')
    ..aOB(8, _omitFieldNames ? '' : 'reset')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitConversationRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitConversationRequest copyWith(
          void Function(CommitConversationRequest) updates) =>
      super.copyWith((message) => updates(message as CommitConversationRequest))
          as CommitConversationRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CommitConversationRequest() / CommitConversationRequest.new instead')
  static CommitConversationRequest create() => CommitConversationRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      CommitConversationRequest._();
  @$core.override
  CommitConversationRequest createEmptyInstance() =>
      CommitConversationRequest._();
  @$core.pragma('dart2js:noInline')
  static CommitConversationRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommitConversationRequest>(
          CommitConversationRequest.$_createMessage);
  static CommitConversationRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// An MLS conversation the caller is a participant of (32 lower-case hex).
  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  /// Normal commit: the pair the commit is built on (the current pair). Reset: mls_generation is the generation being
  /// replaced (the current one; else STALE_EPOCH) and mls_epoch is ignored.
  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsGeneration() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mlsEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsEpoch() => $_clearField(4);

  /// The MLS commit, 1-16384 bytes. For a reset: the commit that creates the fresh group.
  @$pb.TagNumber(5)
  $core.List<$core.int> get commit => $_getN(4);
  @$pb.TagNumber(5)
  set commit($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCommit() => $_has(4);
  @$pb.TagNumber(5)
  void clearCommit() => $_clearField(5);

  /// The MLS Welcome for the devices the commit adds, 1-65536 bytes; empty when it adds none. Required with reset.
  @$pb.TagNumber(6)
  $core.List<$core.int> get welcome => $_getN(5);
  @$pb.TagNumber(6)
  set welcome($core.List<$core.int> value) => $_setBytes(5, value);
  @$pb.TagNumber(6)
  $core.bool hasWelcome() => $_has(5);
  @$pb.TagNumber(6)
  void clearWelcome() => $_clearField(6);

  /// The devices the welcome is for: 1-10 distinct device ids, each an active registered device of a participant, set
  /// exactly when welcome is set. A reset must address at least one device of the PEER; the caller's other devices are
  /// optional (the sending device creates the group and needs no welcome). Each stored welcome replaces that device's
  /// earlier welcome for this conversation (at most one per conversation per device). Device ids, not user references.
  @$pb.TagNumber(7)
  $pb.PbList<$core.String> get welcomeDeviceIds => $_getList(6);

  /// Replace generation mls_generation (the current one) with generation + 1 at epoch 1 and a fresh group (a device
  /// that cannot recover). Conditional like a commit: a stale mls_generation is STALE_EPOCH. Limited per day.
  @$pb.TagNumber(8)
  $core.bool get reset => $_getBF(7);
  @$pb.TagNumber(8)
  set reset($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasReset() => $_has(7);
  @$pb.TagNumber(8)
  void clearReset() => $_clearField(8);
}

class CommitConversationResponse extends $pb.GeneratedMessage {
  factory CommitConversationResponse({
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
  }) {
    final result = CommitConversationResponse._();
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    return result;
  }

  CommitConversationResponse._();

  factory CommitConversationResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitConversationResponse()..mergeFromBuffer(data, registry);
  factory CommitConversationResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitConversationResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommitConversationResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CommitConversationResponse.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitConversationResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitConversationResponse copyWith(
          void Function(CommitConversationResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CommitConversationResponse))
          as CommitConversationResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CommitConversationResponse() / CommitConversationResponse.new instead')
  static CommitConversationResponse create() => CommitConversationResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      CommitConversationResponse._();
  @$core.override
  CommitConversationResponse createEmptyInstance() =>
      CommitConversationResponse._();
  @$core.pragma('dart2js:noInline')
  static CommitConversationResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommitConversationResponse>(
          CommitConversationResponse.$_createMessage);
  static CommitConversationResponse? _defaultInstance;

  /// The new current pair: (generation, epoch + 1) after a commit, (generation + 1, 1) after a reset. On a replay, the
  /// current pair at the time of the retry, which may be later.
  @$pb.TagNumber(1)
  $fixnum.Int64 get mlsGeneration => $_getI64(0);
  @$pb.TagNumber(1)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMlsGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearMlsGeneration() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get mlsEpoch => $_getI64(1);
  @$pb.TagNumber(2)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMlsEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearMlsEpoch() => $_clearField(2);
}

/// One stored commit. Apply in the order returned.
class ConversationCommit extends $pb.GeneratedMessage {
  factory ConversationCommit({
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? commit,
    $core.bool? fromSelf,
    $0.Timestamp? createdAt,
  }) {
    final result = ConversationCommit._();
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (commit != null) result.commit = commit;
    if (fromSelf != null) result.fromSelf = fromSelf;
    if (createdAt != null) result.createdAt = createdAt;
    return result;
  }

  ConversationCommit._();

  factory ConversationCommit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConversationCommit()..mergeFromBuffer(data, registry);
  factory ConversationCommit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ConversationCommit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ConversationCommit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ConversationCommit.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'commit', $pb.PbFieldType.OY)
    ..aOB(4, _omitFieldNames ? '' : 'fromSelf')
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConversationCommit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ConversationCommit copyWith(void Function(ConversationCommit) updates) =>
      super.copyWith((message) => updates(message as ConversationCommit))
          as ConversationCommit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ConversationCommit() / ConversationCommit.new instead')
  static ConversationCommit create() => ConversationCommit._();
  static $pb.GeneratedMessage $_createMessage() => ConversationCommit._();
  @$core.override
  ConversationCommit createEmptyInstance() => ConversationCommit._();
  @$core.pragma('dart2js:noInline')
  static ConversationCommit getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ConversationCommit>(
          ConversationCommit.$_createMessage);
  static ConversationCommit? _defaultInstance;

  /// The pair the commit was built on; applying it moves the group to (mls_generation, mls_epoch + 1). Epoch 0 marks
  /// the commit that created a generation's group (mls_init for generation 1, a reset after that): a device that is not
  /// in that group joins through its Welcome instead of applying it.
  @$pb.TagNumber(1)
  $fixnum.Int64 get mlsGeneration => $_getI64(0);
  @$pb.TagNumber(1)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMlsGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearMlsGeneration() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get mlsEpoch => $_getI64(1);
  @$pb.TagNumber(2)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMlsEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearMlsEpoch() => $_clearField(2);

  /// The MLS commit bytes, opaque to the server.
  @$pb.TagNumber(3)
  $core.List<$core.int> get commit => $_getN(2);
  @$pb.TagNumber(3)
  set commit($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCommit() => $_has(2);
  @$pb.TagNumber(3)
  void clearCommit() => $_clearField(3);

  /// True when the calling USER sent it, from any of their devices (not only the calling device): a device still
  /// applies its own user's commits made on other devices. A device recognises its OWN accepted commit by comparing
  /// the bytes with its pending commit: it merges that pending commit and never processes the record. There is
  /// deliberately no sender uid.
  @$pb.TagNumber(4)
  $core.bool get fromSelf => $_getBF(3);
  @$pb.TagNumber(4)
  set fromSelf($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFromSelf() => $_has(3);
  @$pb.TagNumber(4)
  void clearFromSelf() => $_clearField(4);

  /// Server time the commit was stored.
  @$pb.TagNumber(5)
  $0.Timestamp get createdAt => $_getN(4);
  @$pb.TagNumber(5)
  set createdAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCreatedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearCreatedAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureCreatedAt() => $_ensure(4);
}

class ListConversationCommitsRequest extends $pb.GeneratedMessage {
  factory ListConversationCommitsRequest({
    $core.String? conversationId,
    $fixnum.Int64? afterGeneration,
    $fixnum.Int64? afterEpoch,
    $core.int? pageSize,
  }) {
    final result = ListConversationCommitsRequest._();
    if (conversationId != null) result.conversationId = conversationId;
    if (afterGeneration != null) result.afterGeneration = afterGeneration;
    if (afterEpoch != null) result.afterEpoch = afterEpoch;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListConversationCommitsRequest._();

  factory ListConversationCommitsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationCommitsRequest()..mergeFromBuffer(data, registry);
  factory ListConversationCommitsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationCommitsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListConversationCommitsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListConversationCommitsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'afterGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'afterEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(4, _omitFieldNames ? '' : 'pageSize')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationCommitsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationCommitsRequest copyWith(
          void Function(ListConversationCommitsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ListConversationCommitsRequest))
          as ListConversationCommitsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListConversationCommitsRequest() / ListConversationCommitsRequest.new instead')
  static ListConversationCommitsRequest create() =>
      ListConversationCommitsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListConversationCommitsRequest._();
  @$core.override
  ListConversationCommitsRequest createEmptyInstance() =>
      ListConversationCommitsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListConversationCommitsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListConversationCommitsRequest>(
          ListConversationCommitsRequest.$_createMessage);
  static ListConversationCommitsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  /// Exclusive lower bound: the pair of the last commit the device applied ((0, 0) for everything still stored).
  @$pb.TagNumber(2)
  $fixnum.Int64 get afterGeneration => $_getI64(1);
  @$pb.TagNumber(2)
  set afterGeneration($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAfterGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearAfterGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get afterEpoch => $_getI64(2);
  @$pb.TagNumber(3)
  set afterEpoch($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAfterEpoch() => $_has(2);
  @$pb.TagNumber(3)
  void clearAfterEpoch() => $_clearField(3);

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(4)
  $core.int get pageSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageSize($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageSize() => $_clearField(4);
}

class ListConversationCommitsResponse extends $pb.GeneratedMessage {
  factory ListConversationCommitsResponse({
    $core.Iterable<ConversationCommit>? commits,
    $core.bool? more,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
  }) {
    final result = ListConversationCommitsResponse._();
    if (commits != null) result.commits.addAll(commits);
    if (more != null) result.more = more;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    return result;
  }

  ListConversationCommitsResponse._();

  factory ListConversationCommitsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationCommitsResponse()..mergeFromBuffer(data, registry);
  factory ListConversationCommitsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListConversationCommitsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListConversationCommitsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListConversationCommitsResponse.$_createMessage)
    ..pPM<ConversationCommit>(1, _omitFieldNames ? '' : 'commits',
        subBuilder: ConversationCommit.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'more')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationCommitsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListConversationCommitsResponse copyWith(
          void Function(ListConversationCommitsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListConversationCommitsResponse))
          as ListConversationCommitsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListConversationCommitsResponse() / ListConversationCommitsResponse.new instead')
  static ListConversationCommitsResponse create() =>
      ListConversationCommitsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListConversationCommitsResponse._();
  @$core.override
  ListConversationCommitsResponse createEmptyInstance() =>
      ListConversationCommitsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListConversationCommitsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListConversationCommitsResponse>(
          ListConversationCommitsResponse.$_createMessage);
  static ListConversationCommitsResponse? _defaultInstance;

  /// Ascending by (generation, epoch).
  @$pb.TagNumber(1)
  $pb.PbList<ConversationCommit> get commits => $_getList(0);

  /// True when a full page was read and at least one commit is returned: call again after the last returned commit's
  /// pair.
  @$pb.TagNumber(2)
  $core.bool get more => $_getBF(1);
  @$pb.TagNumber(2)
  set more($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMore() => $_has(1);
  @$pb.TagNumber(2)
  void clearMore() => $_clearField(2);

  /// The conversation's current pair, read fresh; (0, 0) for a NONE conversation.
  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsGeneration() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mlsEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsEpoch() => $_clearField(4);
}

class ListEpochMessagesRequest extends $pb.GeneratedMessage {
  factory ListEpochMessagesRequest({
    $core.String? conversationId,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.int? pageSize,
    $core.String? pageToken,
    EpochMessageOrder? order,
  }) {
    final result = ListEpochMessagesRequest._();
    if (conversationId != null) result.conversationId = conversationId;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (order != null) result.order = order;
    return result;
  }

  ListEpochMessagesRequest._();

  factory ListEpochMessagesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListEpochMessagesRequest()..mergeFromBuffer(data, registry);
  factory ListEpochMessagesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListEpochMessagesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListEpochMessagesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListEpochMessagesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(4, _omitFieldNames ? '' : 'pageSize')
    ..aOS(5, _omitFieldNames ? '' : 'pageToken')
    ..aE<EpochMessageOrder>(6, _omitFieldNames ? '' : 'order',
        enumValues: EpochMessageOrder.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListEpochMessagesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListEpochMessagesRequest copyWith(
          void Function(ListEpochMessagesRequest) updates) =>
      super.copyWith((message) => updates(message as ListEpochMessagesRequest))
          as ListEpochMessagesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListEpochMessagesRequest() / ListEpochMessagesRequest.new instead')
  static ListEpochMessagesRequest create() => ListEpochMessagesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListEpochMessagesRequest._();
  @$core.override
  ListEpochMessagesRequest createEmptyInstance() =>
      ListEpochMessagesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListEpochMessagesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListEpochMessagesRequest>(
          ListEpochMessagesRequest.$_createMessage);
  static ListEpochMessagesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  /// The epoch to list, both >= 1.
  @$pb.TagNumber(2)
  $fixnum.Int64 get mlsGeneration => $_getI64(1);
  @$pb.TagNumber(2)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMlsGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearMlsGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsEpoch => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsEpoch() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsEpoch() => $_clearField(3);

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(4)
  $core.int get pageSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageSize($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageSize() => $_clearField(4);

  /// next_page_token of the previous page; bound to the caller, the conversation and the pair.
  @$pb.TagNumber(5)
  $core.String get pageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set pageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearPageToken() => $_clearField(5);

  /// UNSPECIFIED => message-id order, as before. CREATED_AT needs FEATURE_E2EE_DM not globally off (else
  /// FEATURE_DISABLED feature=e2ee_dm, before any read). A page token is bound to the order it was issued for;
  /// another order's token => VALIDATION "page_token". An unknown value => VALIDATION "order".
  @$pb.TagNumber(6)
  EpochMessageOrder get order => $_getN(5);
  @$pb.TagNumber(6)
  set order(EpochMessageOrder value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasOrder() => $_has(5);
  @$pb.TagNumber(6)
  void clearOrder() => $_clearField(6);
}

class ListEpochMessagesResponse extends $pb.GeneratedMessage {
  factory ListEpochMessagesResponse({
    $core.Iterable<Message>? messages,
    $core.String? nextPageToken,
    $0.Timestamp? clearedAt,
    EpochMessageOrder? order,
    $core.String? resumePageToken,
    $core.bool? resumeSettled,
  }) {
    final result = ListEpochMessagesResponse._();
    if (messages != null) result.messages.addAll(messages);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (clearedAt != null) result.clearedAt = clearedAt;
    if (order != null) result.order = order;
    if (resumePageToken != null) result.resumePageToken = resumePageToken;
    if (resumeSettled != null) result.resumeSettled = resumeSettled;
    return result;
  }

  ListEpochMessagesResponse._();

  factory ListEpochMessagesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListEpochMessagesResponse()..mergeFromBuffer(data, registry);
  factory ListEpochMessagesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListEpochMessagesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListEpochMessagesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListEpochMessagesResponse.$_createMessage)
    ..pPM<Message>(1, _omitFieldNames ? '' : 'messages',
        subBuilder: Message.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'clearedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<EpochMessageOrder>(4, _omitFieldNames ? '' : 'order',
        enumValues: EpochMessageOrder.values)
    ..aOS(5, _omitFieldNames ? '' : 'resumePageToken')
    ..aOB(6, _omitFieldNames ? '' : 'resumeSettled')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListEpochMessagesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListEpochMessagesResponse copyWith(
          void Function(ListEpochMessagesResponse) updates) =>
      super.copyWith((message) => updates(message as ListEpochMessagesResponse))
          as ListEpochMessagesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListEpochMessagesResponse() / ListEpochMessagesResponse.new instead')
  static ListEpochMessagesResponse create() => ListEpochMessagesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListEpochMessagesResponse._();
  @$core.override
  ListEpochMessagesResponse createEmptyInstance() =>
      ListEpochMessagesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListEpochMessagesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListEpochMessagesResponse>(
          ListEpochMessagesResponse.$_createMessage);
  static ListEpochMessagesResponse? _defaultInstance;

  /// Every message of that epoch, by message id (not time order) unless order = CREATED_AT; complete once the epoch is
  /// closed (it has a commit, or a later generation exists).
  @$pb.TagNumber(1)
  $pb.PbList<Message> get messages => $_getList(0);

  /// "" => no more messages of this epoch (as of now).
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// The caller's own DeleteConversation time for this conversation; unset when the caller never deleted it. A message
  /// with created_at at or before it is returned for completeness only: never show or store it (ListMessages hides the
  /// same messages). From the conversation's 60 s instance copy, like ListMessages' own filter.
  @$pb.TagNumber(3)
  $0.Timestamp get clearedAt => $_getN(2);
  @$pb.TagNumber(3)
  set clearedAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasClearedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearClearedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureClearedAt() => $_ensure(2);

  /// CREATED_AT only when it was asked for AND served in that order. Unset means unordered: the page is not a
  /// completeness answer and must not be processed as ordered (an older server, or one whose index is not ready).
  @$pb.TagNumber(4)
  EpochMessageOrder get order => $_getN(3);
  @$pb.TagNumber(4)
  set order(EpochMessageOrder value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasOrder() => $_has(3);
  @$pb.TagNumber(4)
  void clearOrder() => $_clearField(4);

  /// CREATED_AT only, set on every page including an empty last page ("" only when the request had no position and
  /// the page is empty). Positioned at max(the request's position, min(after the last message returned, the read time
  /// minus 60 s)). Listing from it later returns every message of the pair at or after that position, including one
  /// committed late. Same binding and 30-day life as next_page_token.
  @$pb.TagNumber(5)
  $core.String get resumePageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set resumePageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasResumePageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearResumePageToken() => $_clearField(5);

  /// CREATED_AT only: true when resume_page_token is positioned after the last message returned (every message of
  /// this page was created more than 60 s before this read). False: it trails, at or before the last message. Vacuously
  /// true on an empty page; the resume position is then the request's position.
  @$pb.TagNumber(6)
  $core.bool get resumeSettled => $_getBF(5);
  @$pb.TagNumber(6)
  set resumeSettled($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasResumeSettled() => $_has(5);
  @$pb.TagNumber(6)
  void clearResumeSettled() => $_clearField(6);
}

class ListMessageTombstonesRequest extends $pb.GeneratedMessage {
  factory ListMessageTombstonesRequest({
    $core.String? conversationId,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = ListMessageTombstonesRequest._();
    if (conversationId != null) result.conversationId = conversationId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListMessageTombstonesRequest._();

  factory ListMessageTombstonesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageTombstonesRequest()..mergeFromBuffer(data, registry);
  factory ListMessageTombstonesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageTombstonesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessageTombstonesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessageTombstonesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageTombstonesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageTombstonesRequest copyWith(
          void Function(ListMessageTombstonesRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ListMessageTombstonesRequest))
          as ListMessageTombstonesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMessageTombstonesRequest() / ListMessageTombstonesRequest.new instead')
  static ListMessageTombstonesRequest create() =>
      ListMessageTombstonesRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListMessageTombstonesRequest._();
  @$core.override
  ListMessageTombstonesRequest createEmptyInstance() =>
      ListMessageTombstonesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListMessageTombstonesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessageTombstonesRequest>(
          ListMessageTombstonesRequest.$_createMessage);
  static ListMessageTombstonesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  /// 0 or negative => 50; max 100 (clamped).
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  /// next_page_token of the previous page.
  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);
}

class MessageTombstone extends $pb.GeneratedMessage {
  factory MessageTombstone({
    $core.String? id,
    MessageState? state,
  }) {
    final result = MessageTombstone._();
    if (id != null) result.id = id;
    if (state != null) result.state = state;
    return result;
  }

  MessageTombstone._();

  factory MessageTombstone.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageTombstone()..mergeFromBuffer(data, registry);
  factory MessageTombstone.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MessageTombstone()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MessageTombstone',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MessageTombstone.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aE<MessageState>(2, _omitFieldNames ? '' : 'state',
        enumValues: MessageState.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageTombstone clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MessageTombstone copyWith(void Function(MessageTombstone) updates) =>
      super.copyWith((message) => updates(message as MessageTombstone))
          as MessageTombstone;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MessageTombstone() / MessageTombstone.new instead')
  static MessageTombstone create() => MessageTombstone._();
  static $pb.GeneratedMessage $_createMessage() => MessageTombstone._();
  @$core.override
  MessageTombstone createEmptyInstance() => MessageTombstone._();
  @$core.pragma('dart2js:noInline')
  static MessageTombstone getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MessageTombstone>(
          MessageTombstone.$_createMessage);
  static MessageTombstone? _defaultInstance;

  /// 32 lower-case hex.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// MESSAGE_STATE_REMOVED or MESSAGE_STATE_DELETED_ACCOUNT.
  @$pb.TagNumber(2)
  MessageState get state => $_getN(1);
  @$pb.TagNumber(2)
  set state(MessageState value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasState() => $_has(1);
  @$pb.TagNumber(2)
  void clearState() => $_clearField(2);
}

class ListMessageTombstonesResponse extends $pb.GeneratedMessage {
  factory ListMessageTombstonesResponse({
    $core.Iterable<MessageTombstone>? tombstones,
    $core.String? nextPageToken,
  }) {
    final result = ListMessageTombstonesResponse._();
    if (tombstones != null) result.tombstones.addAll(tombstones);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    return result;
  }

  ListMessageTombstonesResponse._();

  factory ListMessageTombstonesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageTombstonesResponse()..mergeFromBuffer(data, registry);
  factory ListMessageTombstonesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListMessageTombstonesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListMessageTombstonesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListMessageTombstonesResponse.$_createMessage)
    ..pPM<MessageTombstone>(1, _omitFieldNames ? '' : 'tombstones',
        subBuilder: MessageTombstone.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageTombstonesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListMessageTombstonesResponse copyWith(
          void Function(ListMessageTombstonesResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ListMessageTombstonesResponse))
          as ListMessageTombstonesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListMessageTombstonesResponse() / ListMessageTombstonesResponse.new instead')
  static ListMessageTombstonesResponse create() =>
      ListMessageTombstonesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListMessageTombstonesResponse._();
  @$core.override
  ListMessageTombstonesResponse createEmptyInstance() =>
      ListMessageTombstonesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListMessageTombstonesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListMessageTombstonesResponse>(
          ListMessageTombstonesResponse.$_createMessage);
  static ListMessageTombstonesResponse? _defaultInstance;

  /// Ascending message id.
  @$pb.TagNumber(1)
  $pb.PbList<MessageTombstone> get tombstones => $_getList(0);

  /// "" => no more tombstones as of now.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);
}

/// A pending Welcome for one of the caller's devices.
class Welcome extends $pb.GeneratedMessage {
  factory Welcome({
    $core.String? id,
    $core.String? conversationId,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? welcome,
    $0.Timestamp? createdAt,
  }) {
    final result = Welcome._();
    if (id != null) result.id = id;
    if (conversationId != null) result.conversationId = conversationId;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (welcome != null) result.welcome = welcome;
    if (createdAt != null) result.createdAt = createdAt;
    return result;
  }

  Welcome._();

  factory Welcome.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Welcome()..mergeFromBuffer(data, registry);
  factory Welcome.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Welcome()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Welcome',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Welcome.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Welcome clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Welcome copyWith(void Function(Welcome) updates) =>
      super.copyWith((message) => updates(message as Welcome)) as Welcome;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Welcome() / Welcome.new instead')
  static Welcome create() => Welcome._();
  static $pb.GeneratedMessage $_createMessage() => Welcome._();
  @$core.override
  Welcome createEmptyInstance() => Welcome._();
  @$core.pragma('dart2js:noInline')
  static Welcome getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Welcome>(Welcome.$_createMessage);
  static Welcome? _defaultInstance;

  /// 32 lower-case hex; acknowledge with AckWelcomes.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// The conversation the welcome joins (32 lower-case hex).
  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  /// The pair the accompanying commit was BUILT ON, not the pair the device joins at: (1, 0) for an mls_init,
  /// (g + 1, 0) for a reset of generation g, (g, e) for a commit built on (g, e). The device joins at
  /// (mls_generation, mls_epoch + 1) and passes this pair as its after-pair to ListConversationCommits.
  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsGeneration() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mlsEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsEpoch() => $_clearField(4);

  /// The MLS Welcome bytes, opaque to the server.
  @$pb.TagNumber(5)
  $core.List<$core.int> get welcome => $_getN(4);
  @$pb.TagNumber(5)
  set welcome($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasWelcome() => $_has(4);
  @$pb.TagNumber(5)
  void clearWelcome() => $_clearField(5);

  /// Server time the welcome was stored. It is kept at least 30 days after it and may be deleted at any time after
  /// that (deletion is not immediate).
  @$pb.TagNumber(6)
  $0.Timestamp get createdAt => $_getN(5);
  @$pb.TagNumber(6)
  set createdAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureCreatedAt() => $_ensure(5);
}

class ListWelcomesRequest extends $pb.GeneratedMessage {
  factory ListWelcomesRequest({
    $core.String? deviceId,
    $core.int? pageSize,
  }) {
    final result = ListWelcomesRequest._();
    if (deviceId != null) result.deviceId = deviceId;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  ListWelcomesRequest._();

  factory ListWelcomesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListWelcomesRequest()..mergeFromBuffer(data, registry);
  factory ListWelcomesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListWelcomesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListWelcomesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListWelcomesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'deviceId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListWelcomesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListWelcomesRequest copyWith(void Function(ListWelcomesRequest) updates) =>
      super.copyWith((message) => updates(message as ListWelcomesRequest))
          as ListWelcomesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListWelcomesRequest() / ListWelcomesRequest.new instead')
  static ListWelcomesRequest create() => ListWelcomesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListWelcomesRequest._();
  @$core.override
  ListWelcomesRequest createEmptyInstance() => ListWelcomesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListWelcomesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListWelcomesRequest>(
          ListWelcomesRequest.$_createMessage);
  static ListWelcomesRequest? _defaultInstance;

  /// One of the caller's own registered devices.
  @$pb.TagNumber(1)
  $core.String get deviceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set deviceId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceId() => $_clearField(1);

  /// 0 or negative => 10; max 10 (clamped).
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);
}

class ListWelcomesResponse extends $pb.GeneratedMessage {
  factory ListWelcomesResponse({
    $core.Iterable<Welcome>? welcomes,
    $core.bool? more,
  }) {
    final result = ListWelcomesResponse._();
    if (welcomes != null) result.welcomes.addAll(welcomes);
    if (more != null) result.more = more;
    return result;
  }

  ListWelcomesResponse._();

  factory ListWelcomesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListWelcomesResponse()..mergeFromBuffer(data, registry);
  factory ListWelcomesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListWelcomesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListWelcomesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListWelcomesResponse.$_createMessage)
    ..pPM<Welcome>(1, _omitFieldNames ? '' : 'welcomes',
        subBuilder: Welcome.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'more')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListWelcomesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListWelcomesResponse copyWith(void Function(ListWelcomesResponse) updates) =>
      super.copyWith((message) => updates(message as ListWelcomesResponse))
          as ListWelcomesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListWelcomesResponse() / ListWelcomesResponse.new instead')
  static ListWelcomesResponse create() => ListWelcomesResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListWelcomesResponse._();
  @$core.override
  ListWelcomesResponse createEmptyInstance() => ListWelcomesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListWelcomesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListWelcomesResponse>(
          ListWelcomesResponse.$_createMessage);
  static ListWelcomesResponse? _defaultInstance;

  /// By welcome id (ids are hashes, so not time order). At most one per conversation: the server keeps only the newest
  /// welcome per conversation per device.
  @$pb.TagNumber(1)
  $pb.PbList<Welcome> get welcomes => $_getList(0);

  /// True when a full page was returned: acknowledge, then call again.
  @$pb.TagNumber(2)
  $core.bool get more => $_getBF(1);
  @$pb.TagNumber(2)
  set more($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMore() => $_has(1);
  @$pb.TagNumber(2)
  void clearMore() => $_clearField(2);
}

class AckWelcomesRequest extends $pb.GeneratedMessage {
  factory AckWelcomesRequest({
    $core.String? idempotencyKey,
    $core.String? deviceId,
    $core.Iterable<$core.String>? ids,
  }) {
    final result = AckWelcomesRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (deviceId != null) result.deviceId = deviceId;
    if (ids != null) result.ids.addAll(ids);
    return result;
  }

  AckWelcomesRequest._();

  factory AckWelcomesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckWelcomesRequest()..mergeFromBuffer(data, registry);
  factory AckWelcomesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckWelcomesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AckWelcomesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AckWelcomesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..pPS(3, _omitFieldNames ? '' : 'ids')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckWelcomesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckWelcomesRequest copyWith(void Function(AckWelcomesRequest) updates) =>
      super.copyWith((message) => updates(message as AckWelcomesRequest))
          as AckWelcomesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AckWelcomesRequest() / AckWelcomesRequest.new instead')
  static AckWelcomesRequest create() => AckWelcomesRequest._();
  static $pb.GeneratedMessage $_createMessage() => AckWelcomesRequest._();
  @$core.override
  AckWelcomesRequest createEmptyInstance() => AckWelcomesRequest._();
  @$core.pragma('dart2js:noInline')
  static AckWelcomesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AckWelcomesRequest>(
          AckWelcomesRequest.$_createMessage);
  static AckWelcomesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  /// One of the caller's own registered devices.
  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  /// 1-50 welcome ids (Welcome.id).
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get ids => $_getList(2);
}

class AckWelcomesResponse extends $pb.GeneratedMessage {
  factory AckWelcomesResponse() => AckWelcomesResponse._();

  AckWelcomesResponse._();

  factory AckWelcomesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckWelcomesResponse()..mergeFromBuffer(data, registry);
  factory AckWelcomesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckWelcomesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AckWelcomesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AckWelcomesResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckWelcomesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckWelcomesResponse copyWith(void Function(AckWelcomesResponse) updates) =>
      super.copyWith((message) => updates(message as AckWelcomesResponse))
          as AckWelcomesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use AckWelcomesResponse() / AckWelcomesResponse.new instead')
  static AckWelcomesResponse create() => AckWelcomesResponse._();
  static $pb.GeneratedMessage $_createMessage() => AckWelcomesResponse._();
  @$core.override
  AckWelcomesResponse createEmptyInstance() => AckWelcomesResponse._();
  @$core.pragma('dart2js:noInline')
  static AckWelcomesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AckWelcomesResponse>(
          AckWelcomesResponse.$_createMessage);
  static AckWelcomesResponse? _defaultInstance;
}

/// A commit with the welcome for the devices it adds.
class GroupMlsChange extends $pb.GeneratedMessage {
  factory GroupMlsChange({
    $core.List<$core.int>? commit,
    $core.List<$core.int>? welcome,
    $core.Iterable<$core.String>? welcomeDeviceIds,
    $core.String? senderDeviceId,
  }) {
    final result = GroupMlsChange._();
    if (commit != null) result.commit = commit;
    if (welcome != null) result.welcome = welcome;
    if (welcomeDeviceIds != null)
      result.welcomeDeviceIds.addAll(welcomeDeviceIds);
    if (senderDeviceId != null) result.senderDeviceId = senderDeviceId;
    return result;
  }

  GroupMlsChange._();

  factory GroupMlsChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMlsChange()..mergeFromBuffer(data, registry);
  factory GroupMlsChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMlsChange()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMlsChange',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GroupMlsChange.$_createMessage)
    ..a<$core.List<$core.int>>(
        1, _omitFieldNames ? '' : 'commit', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        2, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..pPS(3, _omitFieldNames ? '' : 'welcomeDeviceIds')
    ..aOS(4, _omitFieldNames ? '' : 'senderDeviceId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMlsChange clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMlsChange copyWith(void Function(GroupMlsChange) updates) =>
      super.copyWith((message) => updates(message as GroupMlsChange))
          as GroupMlsChange;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupMlsChange() / GroupMlsChange.new instead')
  static GroupMlsChange create() => GroupMlsChange._();
  static $pb.GeneratedMessage $_createMessage() => GroupMlsChange._();
  @$core.override
  GroupMlsChange createEmptyInstance() => GroupMlsChange._();
  @$core.pragma('dart2js:noInline')
  static GroupMlsChange getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupMlsChange>(
          GroupMlsChange.$_createMessage);
  static GroupMlsChange? _defaultInstance;

  /// 1-65536 bytes: an RFC 9420 PrivateMessage of content type commit.
  @$pb.TagNumber(1)
  $core.List<$core.int> get commit => $_getN(0);
  @$pb.TagNumber(1)
  set commit($core.List<$core.int> value) => $_setBytes(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommit() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommit() => $_clearField(1);

  /// Up to 65536 bytes; empty when the commit adds no device.
  @$pb.TagNumber(2)
  $core.List<$core.int> get welcome => $_getN(1);
  @$pb.TagNumber(2)
  set welcome($core.List<$core.int> value) => $_setBytes(1, value);
  @$pb.TagNumber(2)
  $core.bool hasWelcome() => $_has(1);
  @$pb.TagNumber(2)
  void clearWelcome() => $_clearField(2);

  /// 1-100 distinct device ids exactly when welcome is set: active devices of members (after the change).
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get welcomeDeviceIds => $_getList(2);

  /// The caller's encryption device that built the commit (a registered device of the caller, else VALIDATION
  /// "sender_device_id"). The server records which devices each member has in the group, so the devices of someone who
  /// leaves are known.
  @$pb.TagNumber(4)
  $core.String get senderDeviceId => $_getSZ(3);
  @$pb.TagNumber(4)
  set senderDeviceId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSenderDeviceId() => $_has(3);
  @$pb.TagNumber(4)
  void clearSenderDeviceId() => $_clearField(4);
}

class GroupMember extends $pb.GeneratedMessage {
  factory GroupMember({
    $1.AuthorSnapshot? user,
    $core.bool? admin,
    $0.Timestamp? joinedAt,
    $core.Iterable<$core.String>? deviceIds,
    $core.Iterable<$core.String>? rejoinDeviceIds,
  }) {
    final result = GroupMember._();
    if (user != null) result.user = user;
    if (admin != null) result.admin = admin;
    if (joinedAt != null) result.joinedAt = joinedAt;
    if (deviceIds != null) result.deviceIds.addAll(deviceIds);
    if (rejoinDeviceIds != null) result.rejoinDeviceIds.addAll(rejoinDeviceIds);
    return result;
  }

  GroupMember._();

  factory GroupMember.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMember()..mergeFromBuffer(data, registry);
  factory GroupMember.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMember()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMember',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GroupMember.$_createMessage)
    ..aOM<$1.AuthorSnapshot>(1, _omitFieldNames ? '' : 'user',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'admin')
    ..aOM<$0.Timestamp>(3, _omitFieldNames ? '' : 'joinedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..pPS(4, _omitFieldNames ? '' : 'deviceIds')
    ..pPS(5, _omitFieldNames ? '' : 'rejoinDeviceIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMember clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMember copyWith(void Function(GroupMember) updates) =>
      super.copyWith((message) => updates(message as GroupMember))
          as GroupMember;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupMember() / GroupMember.new instead')
  static GroupMember create() => GroupMember._();
  static $pb.GeneratedMessage $_createMessage() => GroupMember._();
  @$core.override
  GroupMember createEmptyInstance() => GroupMember._();
  @$core.pragma('dart2js:noInline')
  static GroupMember getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupMember>(
          GroupMember.$_createMessage);
  static GroupMember? _defaultInstance;

  /// Live profile (60 s). A member who deleted the account reads "Deleted account" with no user id.
  @$pb.TagNumber(1)
  $1.AuthorSnapshot get user => $_getN(0);
  @$pb.TagNumber(1)
  set user($1.AuthorSnapshot value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasUser() => $_has(0);
  @$pb.TagNumber(1)
  void clearUser() => $_clearField(1);
  @$pb.TagNumber(1)
  $1.AuthorSnapshot ensureUser() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.bool get admin => $_getBF(1);
  @$pb.TagNumber(2)
  set admin($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAdmin() => $_has(1);
  @$pb.TagNumber(2)
  void clearAdmin() => $_clearField(2);

  @$pb.TagNumber(3)
  $0.Timestamp get joinedAt => $_getN(2);
  @$pb.TagNumber(3)
  set joinedAt($0.Timestamp value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasJoinedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearJoinedAt() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.Timestamp ensureJoinedAt() => $_ensure(2);

  /// MLS only: the member's devices that are in the group's MLS tree as the server recorded them (welcomed by an add
  /// or the init, or the sender of a commit). Clients check the tree against these: a tree device that belongs to no
  /// member and is not pending removal means the group cannot be trusted.
  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get deviceIds => $_getList(3);

  /// MLS only: the member's devices that lost their group state (a gap past commit retention, a removal they did not
  /// ask for, a reinstall) and asked to be added again (RejoinGroup). Any member's client adds them with a commit and a
  /// welcome (CommitGroup, welcome_device_ids); a welcome to one clears it here. A device listed here that is still in the
  /// tree is also in Group.pending_removal_device_ids, so its stale leaf is removed first.
  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get rejoinDeviceIds => $_getList(4);
}

class Group extends $pb.GeneratedMessage {
  factory Group({
    $core.String? id,
    $core.String? name,
    $core.Iterable<GroupMember>? members,
    $core.int? memberCount,
    $core.bool? callerIsAdmin,
    $core.String? lastSnippet,
    $core.String? lastSenderId,
    $0.Timestamp? lastMessageAt,
    $fixnum.Int64? unreadCount,
    $0.Timestamp? createdAt,
    $0.Timestamp? updatedAt,
    GroupEventKind? lastEvent,
    GroupEncryption? encryption,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.Iterable<$core.String>? pendingRemovalDeviceIds,
    $core.String? description,
    $core.bool? infoAdminsOnly,
    $core.bool? callerMuted,
    ChatSettings? settings,
    $core.String? beaconId,
    $core.Iterable<$1.AuthorSnapshot>? faces,
    $core.String? avatarUrl,
    $core.String? avatarThumbUrl,
  }) {
    final result = Group._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (members != null) result.members.addAll(members);
    if (memberCount != null) result.memberCount = memberCount;
    if (callerIsAdmin != null) result.callerIsAdmin = callerIsAdmin;
    if (lastSnippet != null) result.lastSnippet = lastSnippet;
    if (lastSenderId != null) result.lastSenderId = lastSenderId;
    if (lastMessageAt != null) result.lastMessageAt = lastMessageAt;
    if (unreadCount != null) result.unreadCount = unreadCount;
    if (createdAt != null) result.createdAt = createdAt;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (lastEvent != null) result.lastEvent = lastEvent;
    if (encryption != null) result.encryption = encryption;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (pendingRemovalDeviceIds != null)
      result.pendingRemovalDeviceIds.addAll(pendingRemovalDeviceIds);
    if (description != null) result.description = description;
    if (infoAdminsOnly != null) result.infoAdminsOnly = infoAdminsOnly;
    if (callerMuted != null) result.callerMuted = callerMuted;
    if (settings != null) result.settings = settings;
    if (beaconId != null) result.beaconId = beaconId;
    if (faces != null) result.faces.addAll(faces);
    if (avatarUrl != null) result.avatarUrl = avatarUrl;
    if (avatarThumbUrl != null) result.avatarThumbUrl = avatarThumbUrl;
    return result;
  }

  Group._();

  factory Group.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Group()..mergeFromBuffer(data, registry);
  factory Group.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Group()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Group',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Group.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..pPM<GroupMember>(3, _omitFieldNames ? '' : 'members',
        subBuilder: GroupMember.$_createMessage)
    ..aI(4, _omitFieldNames ? '' : 'memberCount')
    ..aOB(5, _omitFieldNames ? '' : 'callerIsAdmin')
    ..aOS(6, _omitFieldNames ? '' : 'lastSnippet')
    ..aOS(7, _omitFieldNames ? '' : 'lastSenderId')
    ..aOM<$0.Timestamp>(8, _omitFieldNames ? '' : 'lastMessageAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aInt64(9, _omitFieldNames ? '' : 'unreadCount')
    ..aOM<$0.Timestamp>(10, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(11, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aE<GroupEventKind>(12, _omitFieldNames ? '' : 'lastEvent',
        enumValues: GroupEventKind.values)
    ..aE<GroupEncryption>(13, _omitFieldNames ? '' : 'encryption',
        enumValues: GroupEncryption.values)
    ..a<$fixnum.Int64>(
        14, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        15, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..pPS(16, _omitFieldNames ? '' : 'pendingRemovalDeviceIds')
    ..aOS(17, _omitFieldNames ? '' : 'description')
    ..aOB(18, _omitFieldNames ? '' : 'infoAdminsOnly')
    ..aOB(19, _omitFieldNames ? '' : 'callerMuted')
    ..aOM<ChatSettings>(20, _omitFieldNames ? '' : 'settings',
        subBuilder: ChatSettings.$_createMessage)
    ..aOS(21, _omitFieldNames ? '' : 'beaconId')
    ..pPM<$1.AuthorSnapshot>(22, _omitFieldNames ? '' : 'faces',
        subBuilder: $1.AuthorSnapshot.$_createMessage)
    ..aOS(23, _omitFieldNames ? '' : 'avatarUrl')
    ..aOS(24, _omitFieldNames ? '' : 'avatarThumbUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Group clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Group copyWith(void Function(Group) updates) =>
      super.copyWith((message) => updates(message as Group)) as Group;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Group() / Group.new instead')
  static Group create() => Group._();
  static $pb.GeneratedMessage $_createMessage() => Group._();
  @$core.override
  Group createEmptyInstance() => Group._();
  @$core.pragma('dart2js:noInline')
  static Group getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Group>(Group.$_createMessage);
  static Group? _defaultInstance;

  /// 32 lower-case hex, opaque.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Every member, admins first then by join time. Filled by GetGroup and every group write; ListGroups rows carry
  /// member_count only.
  @$pb.TagNumber(3)
  $pb.PbList<GroupMember> get members => $_getList(2);

  @$pb.TagNumber(4)
  $core.int get memberCount => $_getIZ(3);
  @$pb.TagNumber(4)
  set memberCount($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMemberCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearMemberCount() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get callerIsAdmin => $_getBF(4);
  @$pb.TagNumber(5)
  set callerIsAdmin($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCallerIsAdmin() => $_has(4);
  @$pb.TagNumber(5)
  void clearCallerIsAdmin() => $_clearField(5);

  /// The newest message's preview: snippet ("" for a system line or an unsent message), sender and time.
  @$pb.TagNumber(6)
  $core.String get lastSnippet => $_getSZ(5);
  @$pb.TagNumber(6)
  set lastSnippet($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasLastSnippet() => $_has(5);
  @$pb.TagNumber(6)
  void clearLastSnippet() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get lastSenderId => $_getSZ(6);
  @$pb.TagNumber(7)
  set lastSenderId($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLastSenderId() => $_has(6);
  @$pb.TagNumber(7)
  void clearLastSenderId() => $_clearField(7);

  @$pb.TagNumber(8)
  $0.Timestamp get lastMessageAt => $_getN(7);
  @$pb.TagNumber(8)
  set lastMessageAt($0.Timestamp value) => $_setField(8, value);
  @$pb.TagNumber(8)
  $core.bool hasLastMessageAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearLastMessageAt() => $_clearField(8);
  @$pb.TagNumber(8)
  $0.Timestamp ensureLastMessageAt() => $_ensure(7);

  @$pb.TagNumber(9)
  $fixnum.Int64 get unreadCount => $_getI64(8);
  @$pb.TagNumber(9)
  set unreadCount($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasUnreadCount() => $_has(8);
  @$pb.TagNumber(9)
  void clearUnreadCount() => $_clearField(9);

  @$pb.TagNumber(10)
  $0.Timestamp get createdAt => $_getN(9);
  @$pb.TagNumber(10)
  set createdAt($0.Timestamp value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasCreatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearCreatedAt() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.Timestamp ensureCreatedAt() => $_ensure(9);

  /// Last change of the group itself or its last message; ListGroups sort key.
  @$pb.TagNumber(11)
  $0.Timestamp get updatedAt => $_getN(10);
  @$pb.TagNumber(11)
  set updatedAt($0.Timestamp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasUpdatedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearUpdatedAt() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Timestamp ensureUpdatedAt() => $_ensure(10);

  @$pb.TagNumber(12)
  GroupEventKind get lastEvent => $_getN(11);
  @$pb.TagNumber(12)
  set lastEvent(GroupEventKind value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasLastEvent() => $_has(11);
  @$pb.TagNumber(12)
  void clearLastEvent() => $_clearField(12);

  @$pb.TagNumber(13)
  GroupEncryption get encryption => $_getN(12);
  @$pb.TagNumber(13)
  set encryption(GroupEncryption value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasEncryption() => $_has(12);
  @$pb.TagNumber(13)
  void clearEncryption() => $_clearField(13);

  /// MLS only: the current pair.
  @$pb.TagNumber(14)
  $fixnum.Int64 get mlsGeneration => $_getI64(13);
  @$pb.TagNumber(14)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasMlsGeneration() => $_has(13);
  @$pb.TagNumber(14)
  void clearMlsGeneration() => $_clearField(14);

  @$pb.TagNumber(15)
  $fixnum.Int64 get mlsEpoch => $_getI64(14);
  @$pb.TagNumber(15)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasMlsEpoch() => $_has(14);
  @$pb.TagNumber(15)
  void clearMlsEpoch() => $_clearField(15);

  /// MLS only: devices of people who left that a commit must remove before anyone can send.
  @$pb.TagNumber(16)
  $pb.PbList<$core.String> get pendingRemovalDeviceIds => $_getList(15);

  /// Shown under the name in group info: 0-512 code points, may span lines. Like the name it is stored by the server
  /// (not end-to-end encrypted).
  @$pb.TagNumber(17)
  $core.String get description => $_getSZ(16);
  @$pb.TagNumber(17)
  set description($core.String value) => $_setString(16, value);
  @$pb.TagNumber(17)
  $core.bool hasDescription() => $_has(16);
  @$pb.TagNumber(17)
  void clearDescription() => $_clearField(17);

  /// Only admins may rename the group or change its description (UpdateGroupSettings).
  @$pb.TagNumber(18)
  $core.bool get infoAdminsOnly => $_getBF(17);
  @$pb.TagNumber(18)
  set infoAdminsOnly($core.bool value) => $_setBool(17, value);
  @$pb.TagNumber(18)
  $core.bool hasInfoAdminsOnly() => $_has(17);
  @$pb.TagNumber(18)
  void clearInfoAdminsOnly() => $_clearField(18);

  /// The caller muted the group: its messages arrive without a push; the unread count still grows.
  @$pb.TagNumber(19)
  $core.bool get callerMuted => $_getBF(18);
  @$pb.TagNumber(19)
  set callerMuted($core.bool value) => $_setBool(18, value);
  @$pb.TagNumber(19)
  $core.bool hasCallerMuted() => $_has(18);
  @$pb.TagNumber(19)
  void clearCallerMuted() => $_clearField(19);

  @$pb.TagNumber(20)
  ChatSettings get settings => $_getN(19);
  @$pb.TagNumber(20)
  set settings(ChatSettings value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasSettings() => $_has(19);
  @$pb.TagNumber(20)
  void clearSettings() => $_clearField(20);
  @$pb.TagNumber(20)
  ChatSettings ensureSettings() => $_ensure(19);

  /// The plan this group is about, "" for none. Like the name it is stored by the server (not end-to-end encrypted) and
  /// only members ever receive it. It is an id and nothing more: a client loads the plan as its own reader (beacons.v1
  /// GetBeacon), so a member who may not see the plan does not see it here either, and a plan that is over or deleted
  /// simply no longer loads.
  @$pb.TagNumber(21)
  $core.String get beaconId => $_getSZ(20);
  @$pb.TagNumber(21)
  set beaconId($core.String value) => $_setString(20, value);
  @$pb.TagNumber(21)
  $core.bool hasBeaconId() => $_has(20);
  @$pb.TagNumber(21)
  void clearBeaconId() => $_clearField(21);

  /// ListGroups only: up to 2 other members in join order, for the group's picture (live profiles, 60 s). A member who
  /// deleted the account is left out.
  @$pb.TagNumber(22)
  $pb.PbList<$1.AuthorSnapshot> get faces => $_getList(21);

  /// The group's photo (400 px, and 96 px for rows); both empty when it has none, and the members' faces stand for it.
  /// Like the name it is stored by the server (not end-to-end encrypted). The image goes with its uploader's account,
  /// so a client must have something to show when it no longer loads.
  @$pb.TagNumber(23)
  $core.String get avatarUrl => $_getSZ(22);
  @$pb.TagNumber(23)
  set avatarUrl($core.String value) => $_setString(22, value);
  @$pb.TagNumber(23)
  $core.bool hasAvatarUrl() => $_has(22);
  @$pb.TagNumber(23)
  void clearAvatarUrl() => $_clearField(23);

  @$pb.TagNumber(24)
  $core.String get avatarThumbUrl => $_getSZ(23);
  @$pb.TagNumber(24)
  set avatarThumbUrl($core.String value) => $_setString(23, value);
  @$pb.TagNumber(24)
  $core.bool hasAvatarThumbUrl() => $_has(23);
  @$pb.TagNumber(24)
  void clearAvatarThumbUrl() => $_clearField(24);
}

class GroupMessage extends $pb.GeneratedMessage {
  factory GroupMessage({
    $core.String? id,
    $core.String? groupId,
    $core.String? senderId,
    $core.bool? fromSelf,
    $core.String? text,
    $0.Timestamp? createdAt,
    $0.Timestamp? editedAt,
    $core.bool? unsent,
    GroupEventKind? event,
    $core.Iterable<$core.String>? targetUserIds,
    $core.String? eventText,
    $0.Timestamp? updatedAt,
    $core.List<$core.int>? ciphertext,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? reportCommitment,
    $core.bool? encrypted,
    $core.bool? controlMessage,
    $core.bool? ciphertextRemoved,
    $core.bool? removed,
  }) {
    final result = GroupMessage._();
    if (id != null) result.id = id;
    if (groupId != null) result.groupId = groupId;
    if (senderId != null) result.senderId = senderId;
    if (fromSelf != null) result.fromSelf = fromSelf;
    if (text != null) result.text = text;
    if (createdAt != null) result.createdAt = createdAt;
    if (editedAt != null) result.editedAt = editedAt;
    if (unsent != null) result.unsent = unsent;
    if (event != null) result.event = event;
    if (targetUserIds != null) result.targetUserIds.addAll(targetUserIds);
    if (eventText != null) result.eventText = eventText;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (ciphertext != null) result.ciphertext = ciphertext;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (reportCommitment != null) result.reportCommitment = reportCommitment;
    if (encrypted != null) result.encrypted = encrypted;
    if (controlMessage != null) result.controlMessage = controlMessage;
    if (ciphertextRemoved != null) result.ciphertextRemoved = ciphertextRemoved;
    if (removed != null) result.removed = removed;
    return result;
  }

  GroupMessage._();

  factory GroupMessage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMessage()..mergeFromBuffer(data, registry);
  factory GroupMessage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupMessage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupMessage',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GroupMessage.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'senderId')
    ..aOB(4, _omitFieldNames ? '' : 'fromSelf')
    ..aOS(5, _omitFieldNames ? '' : 'text')
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(7, _omitFieldNames ? '' : 'editedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOB(8, _omitFieldNames ? '' : 'unsent')
    ..aE<GroupEventKind>(9, _omitFieldNames ? '' : 'event',
        enumValues: GroupEventKind.values)
    ..pPS(10, _omitFieldNames ? '' : 'targetUserIds')
    ..aOS(11, _omitFieldNames ? '' : 'eventText')
    ..aOM<$0.Timestamp>(12, _omitFieldNames ? '' : 'updatedAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..a<$core.List<$core.int>>(
        13, _omitFieldNames ? '' : 'ciphertext', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        14, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        15, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        16, _omitFieldNames ? '' : 'reportCommitment', $pb.PbFieldType.OY)
    ..aOB(17, _omitFieldNames ? '' : 'encrypted')
    ..aOB(18, _omitFieldNames ? '' : 'controlMessage')
    ..aOB(19, _omitFieldNames ? '' : 'ciphertextRemoved')
    ..aOB(20, _omitFieldNames ? '' : 'removed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMessage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupMessage copyWith(void Function(GroupMessage) updates) =>
      super.copyWith((message) => updates(message as GroupMessage))
          as GroupMessage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupMessage() / GroupMessage.new instead')
  static GroupMessage create() => GroupMessage._();
  static $pb.GeneratedMessage $_createMessage() => GroupMessage._();
  @$core.override
  GroupMessage createEmptyInstance() => GroupMessage._();
  @$core.pragma('dart2js:noInline')
  static GroupMessage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupMessage>(
          GroupMessage.$_createMessage);
  static GroupMessage? _defaultInstance;

  /// 32 lower-case hex.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// The sender ("" for a sender who deleted the account).
  @$pb.TagNumber(3)
  $core.String get senderId => $_getSZ(2);
  @$pb.TagNumber(3)
  set senderId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSenderId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSenderId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get fromSelf => $_getBF(3);
  @$pb.TagNumber(4)
  set fromSelf($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFromSelf() => $_has(3);
  @$pb.TagNumber(4)
  void clearFromSelf() => $_clearField(4);

  /// NFC, the post grammar. Empty for a system line and an unsent message.
  @$pb.TagNumber(5)
  $core.String get text => $_getSZ(4);
  @$pb.TagNumber(5)
  set text($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasText() => $_has(4);
  @$pb.TagNumber(5)
  void clearText() => $_clearField(5);

  @$pb.TagNumber(6)
  $0.Timestamp get createdAt => $_getN(5);
  @$pb.TagNumber(6)
  set createdAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureCreatedAt() => $_ensure(5);

  /// Set once the sender edited it.
  @$pb.TagNumber(7)
  $0.Timestamp get editedAt => $_getN(6);
  @$pb.TagNumber(7)
  set editedAt($0.Timestamp value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasEditedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearEditedAt() => $_clearField(7);
  @$pb.TagNumber(7)
  $0.Timestamp ensureEditedAt() => $_ensure(6);

  /// True once the sender unsent it.
  @$pb.TagNumber(8)
  $core.bool get unsent => $_getBF(7);
  @$pb.TagNumber(8)
  set unsent($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUnsent() => $_has(7);
  @$pb.TagNumber(8)
  void clearUnsent() => $_clearField(8);

  @$pb.TagNumber(9)
  GroupEventKind get event => $_getN(8);
  @$pb.TagNumber(9)
  set event(GroupEventKind value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasEvent() => $_has(8);
  @$pb.TagNumber(9)
  void clearEvent() => $_clearField(9);

  /// The people a system line is about (added, removed, made admin); empty for TEXT, CREATED and RENAMED.
  @$pb.TagNumber(10)
  $pb.PbList<$core.String> get targetUserIds => $_getList(9);

  /// RENAMED: the new name.
  @$pb.TagNumber(11)
  $core.String get eventText => $_getSZ(10);
  @$pb.TagNumber(11)
  set eventText($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasEventText() => $_has(10);
  @$pb.TagNumber(11)
  void clearEventText() => $_clearField(11);

  /// Last change (send, edit, unsend): the since order.
  @$pb.TagNumber(12)
  $0.Timestamp get updatedAt => $_getN(11);
  @$pb.TagNumber(12)
  set updatedAt($0.Timestamp value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasUpdatedAt() => $_has(11);
  @$pb.TagNumber(12)
  void clearUpdatedAt() => $_clearField(12);
  @$pb.TagNumber(12)
  $0.Timestamp ensureUpdatedAt() => $_ensure(11);

  /// Encrypted groups: the MLS application message (empty once unsent or expired), the pair it was built in and the
  /// sender's report commitment.
  @$pb.TagNumber(13)
  $core.List<$core.int> get ciphertext => $_getN(12);
  @$pb.TagNumber(13)
  set ciphertext($core.List<$core.int> value) => $_setBytes(12, value);
  @$pb.TagNumber(13)
  $core.bool hasCiphertext() => $_has(12);
  @$pb.TagNumber(13)
  void clearCiphertext() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get mlsGeneration => $_getI64(13);
  @$pb.TagNumber(14)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasMlsGeneration() => $_has(13);
  @$pb.TagNumber(14)
  void clearMlsGeneration() => $_clearField(14);

  @$pb.TagNumber(15)
  $fixnum.Int64 get mlsEpoch => $_getI64(14);
  @$pb.TagNumber(15)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasMlsEpoch() => $_has(14);
  @$pb.TagNumber(15)
  void clearMlsEpoch() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.List<$core.int> get reportCommitment => $_getN(15);
  @$pb.TagNumber(16)
  set reportCommitment($core.List<$core.int> value) => $_setBytes(15, value);
  @$pb.TagNumber(16)
  $core.bool hasReportCommitment() => $_has(15);
  @$pb.TagNumber(16)
  void clearReportCommitment() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.bool get encrypted => $_getBF(16);
  @$pb.TagNumber(17)
  set encrypted($core.bool value) => $_setBool(16, value);
  @$pb.TagNumber(17)
  $core.bool hasEncrypted() => $_has(16);
  @$pb.TagNumber(17)
  void clearEncrypted() => $_clearField(17);

  /// An encrypted control payload (edit, delete, receipt): no preview, no unread, no push.
  @$pb.TagNumber(18)
  $core.bool get controlMessage => $_getBF(17);
  @$pb.TagNumber(18)
  set controlMessage($core.bool value) => $_setBool(17, value);
  @$pb.TagNumber(18)
  $core.bool hasControlMessage() => $_has(17);
  @$pb.TagNumber(18)
  void clearControlMessage() => $_clearField(18);

  /// True once the server deleted the ciphertext of an encrypted message 30 days after it was sent (the retention sweep):
  /// a device that had not decrypted it by then never will.
  @$pb.TagNumber(19)
  $core.bool get ciphertextRemoved => $_getBF(18);
  @$pb.TagNumber(19)
  set ciphertextRemoved($core.bool value) => $_setBool(18, value);
  @$pb.TagNumber(19)
  $core.bool hasCiphertextRemoved() => $_has(18);
  @$pb.TagNumber(19)
  void clearCiphertextRemoved() => $_clearField(19);

  /// True when moderators took the message down (after a report). unsent is then true too, so a client that does not know
  /// this field shows no content either; one that does says "Removed by moderators".
  @$pb.TagNumber(20)
  $core.bool get removed => $_getBF(19);
  @$pb.TagNumber(20)
  set removed($core.bool value) => $_setBool(19, value);
  @$pb.TagNumber(20)
  $core.bool hasRemoved() => $_has(19);
  @$pb.TagNumber(20)
  void clearRemoved() => $_clearField(20);
}

class CreateGroupRequest extends $pb.GeneratedMessage {
  factory CreateGroupRequest({
    $core.String? idempotencyKey,
    $core.String? name,
    $core.Iterable<$core.String>? memberIds,
    GroupMlsChange? mlsInit,
    $core.String? beaconId,
  }) {
    final result = CreateGroupRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (name != null) result.name = name;
    if (memberIds != null) result.memberIds.addAll(memberIds);
    if (mlsInit != null) result.mlsInit = mlsInit;
    if (beaconId != null) result.beaconId = beaconId;
    return result;
  }

  CreateGroupRequest._();

  factory CreateGroupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateGroupRequest()..mergeFromBuffer(data, registry);
  factory CreateGroupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateGroupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateGroupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateGroupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..pPS(3, _omitFieldNames ? '' : 'memberIds')
    ..aOM<GroupMlsChange>(4, _omitFieldNames ? '' : 'mlsInit',
        subBuilder: GroupMlsChange.$_createMessage)
    ..aOS(5, _omitFieldNames ? '' : 'beaconId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateGroupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateGroupRequest copyWith(void Function(CreateGroupRequest) updates) =>
      super.copyWith((message) => updates(message as CreateGroupRequest))
          as CreateGroupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CreateGroupRequest() / CreateGroupRequest.new instead')
  static CreateGroupRequest create() => CreateGroupRequest._();
  static $pb.GeneratedMessage $_createMessage() => CreateGroupRequest._();
  @$core.override
  CreateGroupRequest createEmptyInstance() => CreateGroupRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateGroupRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateGroupRequest>(
          CreateGroupRequest.$_createMessage);
  static CreateGroupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get memberIds => $_getList(2);

  /// Starts the group encrypted at (1, 1): the commit that adds the members' devices to the MLS group the caller's
  /// device created (epoch 0), and its welcome. Needs FEATURE_E2EE_DM on for the caller and every member
  /// (CANNOT_MESSAGE otherwise). The MLS group id the client uses is the group id (GroupID: the first 32 hex characters
  /// of SHA-256(caller uid || "|CreateGroup|" || idempotency_key)).
  @$pb.TagNumber(4)
  GroupMlsChange get mlsInit => $_getN(3);
  @$pb.TagNumber(4)
  set mlsInit(GroupMlsChange value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsInit() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsInit() => $_clearField(4);
  @$pb.TagNumber(4)
  GroupMlsChange ensureMlsInit() => $_ensure(3);

  /// The plan the group is about, "" for none: the same rule as UpdateGroupSettings.beacon_id.
  @$pb.TagNumber(5)
  $core.String get beaconId => $_getSZ(4);
  @$pb.TagNumber(5)
  set beaconId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasBeaconId() => $_has(4);
  @$pb.TagNumber(5)
  void clearBeaconId() => $_clearField(5);
}

class CreateGroupResponse extends $pb.GeneratedMessage {
  factory CreateGroupResponse({
    Group? group,
  }) {
    final result = CreateGroupResponse._();
    if (group != null) result.group = group;
    return result;
  }

  CreateGroupResponse._();

  factory CreateGroupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateGroupResponse()..mergeFromBuffer(data, registry);
  factory CreateGroupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateGroupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateGroupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateGroupResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateGroupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateGroupResponse copyWith(void Function(CreateGroupResponse) updates) =>
      super.copyWith((message) => updates(message as CreateGroupResponse))
          as CreateGroupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CreateGroupResponse() / CreateGroupResponse.new instead')
  static CreateGroupResponse create() => CreateGroupResponse._();
  static $pb.GeneratedMessage $_createMessage() => CreateGroupResponse._();
  @$core.override
  CreateGroupResponse createEmptyInstance() => CreateGroupResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateGroupResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateGroupResponse>(
          CreateGroupResponse.$_createMessage);
  static CreateGroupResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class GetGroupRequest extends $pb.GeneratedMessage {
  factory GetGroupRequest({
    $core.String? groupId,
  }) {
    final result = GetGroupRequest._();
    if (groupId != null) result.groupId = groupId;
    return result;
  }

  GetGroupRequest._();

  factory GetGroupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupRequest()..mergeFromBuffer(data, registry);
  factory GetGroupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetGroupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetGroupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'groupId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupRequest copyWith(void Function(GetGroupRequest) updates) =>
      super.copyWith((message) => updates(message as GetGroupRequest))
          as GetGroupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetGroupRequest() / GetGroupRequest.new instead')
  static GetGroupRequest create() => GetGroupRequest._();
  static $pb.GeneratedMessage $_createMessage() => GetGroupRequest._();
  @$core.override
  GetGroupRequest createEmptyInstance() => GetGroupRequest._();
  @$core.pragma('dart2js:noInline')
  static GetGroupRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetGroupRequest>(
          GetGroupRequest.$_createMessage);
  static GetGroupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get groupId => $_getSZ(0);
  @$pb.TagNumber(1)
  set groupId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGroupId() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroupId() => $_clearField(1);
}

class GetGroupResponse extends $pb.GeneratedMessage {
  factory GetGroupResponse({
    Group? group,
  }) {
    final result = GetGroupResponse._();
    if (group != null) result.group = group;
    return result;
  }

  GetGroupResponse._();

  factory GetGroupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupResponse()..mergeFromBuffer(data, registry);
  factory GetGroupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetGroupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetGroupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetGroupResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetGroupResponse copyWith(void Function(GetGroupResponse) updates) =>
      super.copyWith((message) => updates(message as GetGroupResponse))
          as GetGroupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetGroupResponse() / GetGroupResponse.new instead')
  static GetGroupResponse create() => GetGroupResponse._();
  static $pb.GeneratedMessage $_createMessage() => GetGroupResponse._();
  @$core.override
  GetGroupResponse createEmptyInstance() => GetGroupResponse._();
  @$core.pragma('dart2js:noInline')
  static GetGroupResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetGroupResponse>(
          GetGroupResponse.$_createMessage);
  static GetGroupResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class ListGroupsRequest extends $pb.GeneratedMessage {
  factory ListGroupsRequest({
    $core.int? pageSize,
    $core.String? pageToken,
    $core.bool? archivedOnly,
  }) {
    final result = ListGroupsRequest._();
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (archivedOnly != null) result.archivedOnly = archivedOnly;
    return result;
  }

  ListGroupsRequest._();

  factory ListGroupsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupsRequest()..mergeFromBuffer(data, registry);
  factory ListGroupsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupsRequest.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'pageSize')
    ..aOS(2, _omitFieldNames ? '' : 'pageToken')
    ..aOB(3, _omitFieldNames ? '' : 'archivedOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupsRequest copyWith(void Function(ListGroupsRequest) updates) =>
      super.copyWith((message) => updates(message as ListGroupsRequest))
          as ListGroupsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListGroupsRequest() / ListGroupsRequest.new instead')
  static ListGroupsRequest create() => ListGroupsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupsRequest._();
  @$core.override
  ListGroupsRequest createEmptyInstance() => ListGroupsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListGroupsRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListGroupsRequest>(
          ListGroupsRequest.$_createMessage);
  static ListGroupsRequest? _defaultInstance;

  /// 0 => 20; max 50 (clamped).
  @$pb.TagNumber(1)
  $core.int get pageSize => $_getIZ(0);
  @$pb.TagNumber(1)
  set pageSize($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPageSize() => $_has(0);
  @$pb.TagNumber(1)
  void clearPageSize() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get pageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set pageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageToken() => $_clearField(2);

  /// Only the groups the caller archived, all of them (at most 100, no page token). Needs "inbox_organize"
  /// (FEATURE_DISABLED otherwise). Without it a page holds archived groups too, marked settings.archived.
  @$pb.TagNumber(3)
  $core.bool get archivedOnly => $_getBF(2);
  @$pb.TagNumber(3)
  set archivedOnly($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasArchivedOnly() => $_has(2);
  @$pb.TagNumber(3)
  void clearArchivedOnly() => $_clearField(3);
}

class ListGroupsResponse extends $pb.GeneratedMessage {
  factory ListGroupsResponse({
    $core.Iterable<Group>? groups,
    $core.String? nextPageToken,
    $core.Iterable<Group>? pinned,
    $fixnum.Int64? archivedCount,
  }) {
    final result = ListGroupsResponse._();
    if (groups != null) result.groups.addAll(groups);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (pinned != null) result.pinned.addAll(pinned);
    if (archivedCount != null) result.archivedCount = archivedCount;
    return result;
  }

  ListGroupsResponse._();

  factory ListGroupsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupsResponse()..mergeFromBuffer(data, registry);
  factory ListGroupsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupsResponse.$_createMessage)
    ..pPM<Group>(1, _omitFieldNames ? '' : 'groups',
        subBuilder: Group.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..pPM<Group>(3, _omitFieldNames ? '' : 'pinned',
        subBuilder: Group.$_createMessage)
    ..aInt64(4, _omitFieldNames ? '' : 'archivedCount')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupsResponse copyWith(void Function(ListGroupsResponse) updates) =>
      super.copyWith((message) => updates(message as ListGroupsResponse))
          as ListGroupsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListGroupsResponse() / ListGroupsResponse.new instead')
  static ListGroupsResponse create() => ListGroupsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupsResponse._();
  @$core.override
  ListGroupsResponse createEmptyInstance() => ListGroupsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListGroupsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupsResponse>(
          ListGroupsResponse.$_createMessage);
  static ListGroupsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Group> get groups => $_getList(0);

  /// "" => no more.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// A first page: the caller's pinned groups that are not on this page.
  @$pb.TagNumber(3)
  $pb.PbList<Group> get pinned => $_getList(2);

  /// A first page: archived groups, at most 100, while "inbox_organize" is on for the caller.
  @$pb.TagNumber(4)
  $fixnum.Int64 get archivedCount => $_getI64(3);
  @$pb.TagNumber(4)
  set archivedCount($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasArchivedCount() => $_has(3);
  @$pb.TagNumber(4)
  void clearArchivedCount() => $_clearField(4);
}

class RenameGroupRequest extends $pb.GeneratedMessage {
  factory RenameGroupRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? name,
  }) {
    final result = RenameGroupRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (name != null) result.name = name;
    return result;
  }

  RenameGroupRequest._();

  factory RenameGroupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameGroupRequest()..mergeFromBuffer(data, registry);
  factory RenameGroupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameGroupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameGroupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RenameGroupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameGroupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameGroupRequest copyWith(void Function(RenameGroupRequest) updates) =>
      super.copyWith((message) => updates(message as RenameGroupRequest))
          as RenameGroupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameGroupRequest() / RenameGroupRequest.new instead')
  static RenameGroupRequest create() => RenameGroupRequest._();
  static $pb.GeneratedMessage $_createMessage() => RenameGroupRequest._();
  @$core.override
  RenameGroupRequest createEmptyInstance() => RenameGroupRequest._();
  @$core.pragma('dart2js:noInline')
  static RenameGroupRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenameGroupRequest>(
          RenameGroupRequest.$_createMessage);
  static RenameGroupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get name => $_getSZ(2);
  @$pb.TagNumber(3)
  set name($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);
}

class RenameGroupResponse extends $pb.GeneratedMessage {
  factory RenameGroupResponse({
    Group? group,
  }) {
    final result = RenameGroupResponse._();
    if (group != null) result.group = group;
    return result;
  }

  RenameGroupResponse._();

  factory RenameGroupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameGroupResponse()..mergeFromBuffer(data, registry);
  factory RenameGroupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameGroupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameGroupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RenameGroupResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameGroupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameGroupResponse copyWith(void Function(RenameGroupResponse) updates) =>
      super.copyWith((message) => updates(message as RenameGroupResponse))
          as RenameGroupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RenameGroupResponse() / RenameGroupResponse.new instead')
  static RenameGroupResponse create() => RenameGroupResponse._();
  static $pb.GeneratedMessage $_createMessage() => RenameGroupResponse._();
  @$core.override
  RenameGroupResponse createEmptyInstance() => RenameGroupResponse._();
  @$core.pragma('dart2js:noInline')
  static RenameGroupResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenameGroupResponse>(
          RenameGroupResponse.$_createMessage);
  static RenameGroupResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class UpdateChatSettingsRequest extends $pb.GeneratedMessage {
  factory UpdateChatSettingsRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $core.String? groupId,
    $core.bool? pinned,
    $core.bool? archived,
    ChatMute? mute,
  }) {
    final result = UpdateChatSettingsRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (groupId != null) result.groupId = groupId;
    if (pinned != null) result.pinned = pinned;
    if (archived != null) result.archived = archived;
    if (mute != null) result.mute = mute;
    return result;
  }

  UpdateChatSettingsRequest._();

  factory UpdateChatSettingsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateChatSettingsRequest()..mergeFromBuffer(data, registry);
  factory UpdateChatSettingsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateChatSettingsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateChatSettingsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UpdateChatSettingsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOS(3, _omitFieldNames ? '' : 'groupId')
    ..aOB(4, _omitFieldNames ? '' : 'pinned')
    ..aOB(5, _omitFieldNames ? '' : 'archived')
    ..aE<ChatMute>(6, _omitFieldNames ? '' : 'mute',
        enumValues: ChatMute.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateChatSettingsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateChatSettingsRequest copyWith(
          void Function(UpdateChatSettingsRequest) updates) =>
      super.copyWith((message) => updates(message as UpdateChatSettingsRequest))
          as UpdateChatSettingsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateChatSettingsRequest() / UpdateChatSettingsRequest.new instead')
  static UpdateChatSettingsRequest create() => UpdateChatSettingsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      UpdateChatSettingsRequest._();
  @$core.override
  UpdateChatSettingsRequest createEmptyInstance() =>
      UpdateChatSettingsRequest._();
  @$core.pragma('dart2js:noInline')
  static UpdateChatSettingsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateChatSettingsRequest>(
          UpdateChatSettingsRequest.$_createMessage);
  static UpdateChatSettingsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get groupId => $_getSZ(2);
  @$pb.TagNumber(3)
  set groupId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasGroupId() => $_has(2);
  @$pb.TagNumber(3)
  void clearGroupId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get pinned => $_getBF(3);
  @$pb.TagNumber(4)
  set pinned($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPinned() => $_has(3);
  @$pb.TagNumber(4)
  void clearPinned() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get archived => $_getBF(4);
  @$pb.TagNumber(5)
  set archived($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasArchived() => $_has(4);
  @$pb.TagNumber(5)
  void clearArchived() => $_clearField(5);

  @$pb.TagNumber(6)
  ChatMute get mute => $_getN(5);
  @$pb.TagNumber(6)
  set mute(ChatMute value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasMute() => $_has(5);
  @$pb.TagNumber(6)
  void clearMute() => $_clearField(6);
}

class UpdateChatSettingsResponse extends $pb.GeneratedMessage {
  factory UpdateChatSettingsResponse({
    ChatSettings? settings,
  }) {
    final result = UpdateChatSettingsResponse._();
    if (settings != null) result.settings = settings;
    return result;
  }

  UpdateChatSettingsResponse._();

  factory UpdateChatSettingsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateChatSettingsResponse()..mergeFromBuffer(data, registry);
  factory UpdateChatSettingsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateChatSettingsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateChatSettingsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UpdateChatSettingsResponse.$_createMessage)
    ..aOM<ChatSettings>(1, _omitFieldNames ? '' : 'settings',
        subBuilder: ChatSettings.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateChatSettingsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateChatSettingsResponse copyWith(
          void Function(UpdateChatSettingsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as UpdateChatSettingsResponse))
          as UpdateChatSettingsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateChatSettingsResponse() / UpdateChatSettingsResponse.new instead')
  static UpdateChatSettingsResponse create() => UpdateChatSettingsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      UpdateChatSettingsResponse._();
  @$core.override
  UpdateChatSettingsResponse createEmptyInstance() =>
      UpdateChatSettingsResponse._();
  @$core.pragma('dart2js:noInline')
  static UpdateChatSettingsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateChatSettingsResponse>(
          UpdateChatSettingsResponse.$_createMessage);
  static UpdateChatSettingsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  ChatSettings get settings => $_getN(0);
  @$pb.TagNumber(1)
  set settings(ChatSettings value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasSettings() => $_has(0);
  @$pb.TagNumber(1)
  void clearSettings() => $_clearField(1);
  @$pb.TagNumber(1)
  ChatSettings ensureSettings() => $_ensure(0);
}

class UpdateGroupSettingsRequest extends $pb.GeneratedMessage {
  factory UpdateGroupSettingsRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? description,
    $core.bool? infoAdminsOnly,
    $core.bool? muted,
    $core.String? beaconId,
    $core.String? avatarMediaId,
  }) {
    final result = UpdateGroupSettingsRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (description != null) result.description = description;
    if (infoAdminsOnly != null) result.infoAdminsOnly = infoAdminsOnly;
    if (muted != null) result.muted = muted;
    if (beaconId != null) result.beaconId = beaconId;
    if (avatarMediaId != null) result.avatarMediaId = avatarMediaId;
    return result;
  }

  UpdateGroupSettingsRequest._();

  factory UpdateGroupSettingsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateGroupSettingsRequest()..mergeFromBuffer(data, registry);
  factory UpdateGroupSettingsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateGroupSettingsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateGroupSettingsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UpdateGroupSettingsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'description')
    ..aOB(4, _omitFieldNames ? '' : 'infoAdminsOnly')
    ..aOB(5, _omitFieldNames ? '' : 'muted')
    ..aOS(6, _omitFieldNames ? '' : 'beaconId')
    ..aOS(7, _omitFieldNames ? '' : 'avatarMediaId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateGroupSettingsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateGroupSettingsRequest copyWith(
          void Function(UpdateGroupSettingsRequest) updates) =>
      super.copyWith(
              (message) => updates(message as UpdateGroupSettingsRequest))
          as UpdateGroupSettingsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateGroupSettingsRequest() / UpdateGroupSettingsRequest.new instead')
  static UpdateGroupSettingsRequest create() => UpdateGroupSettingsRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      UpdateGroupSettingsRequest._();
  @$core.override
  UpdateGroupSettingsRequest createEmptyInstance() =>
      UpdateGroupSettingsRequest._();
  @$core.pragma('dart2js:noInline')
  static UpdateGroupSettingsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateGroupSettingsRequest>(
          UpdateGroupSettingsRequest.$_createMessage);
  static UpdateGroupSettingsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get description => $_getSZ(2);
  @$pb.TagNumber(3)
  set description($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDescription() => $_has(2);
  @$pb.TagNumber(3)
  void clearDescription() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get infoAdminsOnly => $_getBF(3);
  @$pb.TagNumber(4)
  set infoAdminsOnly($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasInfoAdminsOnly() => $_has(3);
  @$pb.TagNumber(4)
  void clearInfoAdminsOnly() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get muted => $_getBF(4);
  @$pb.TagNumber(5)
  set muted($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMuted() => $_has(4);
  @$pb.TagNumber(5)
  void clearMuted() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get beaconId => $_getSZ(5);
  @$pb.TagNumber(6)
  set beaconId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasBeaconId() => $_has(5);
  @$pb.TagNumber(6)
  void clearBeaconId() => $_clearField(6);

  /// Set => the group's photo: a READY media id with purpose GROUP_AVATAR that the caller uploaded and that belongs to no
  /// group yet; "" removes the photo.
  @$pb.TagNumber(7)
  $core.String get avatarMediaId => $_getSZ(6);
  @$pb.TagNumber(7)
  set avatarMediaId($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasAvatarMediaId() => $_has(6);
  @$pb.TagNumber(7)
  void clearAvatarMediaId() => $_clearField(7);
}

class UpdateGroupSettingsResponse extends $pb.GeneratedMessage {
  factory UpdateGroupSettingsResponse({
    Group? group,
  }) {
    final result = UpdateGroupSettingsResponse._();
    if (group != null) result.group = group;
    return result;
  }

  UpdateGroupSettingsResponse._();

  factory UpdateGroupSettingsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateGroupSettingsResponse()..mergeFromBuffer(data, registry);
  factory UpdateGroupSettingsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateGroupSettingsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateGroupSettingsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UpdateGroupSettingsResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateGroupSettingsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateGroupSettingsResponse copyWith(
          void Function(UpdateGroupSettingsResponse) updates) =>
      super.copyWith(
              (message) => updates(message as UpdateGroupSettingsResponse))
          as UpdateGroupSettingsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateGroupSettingsResponse() / UpdateGroupSettingsResponse.new instead')
  static UpdateGroupSettingsResponse create() =>
      UpdateGroupSettingsResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      UpdateGroupSettingsResponse._();
  @$core.override
  UpdateGroupSettingsResponse createEmptyInstance() =>
      UpdateGroupSettingsResponse._();
  @$core.pragma('dart2js:noInline')
  static UpdateGroupSettingsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateGroupSettingsResponse>(
          UpdateGroupSettingsResponse.$_createMessage);
  static UpdateGroupSettingsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class CreateChatMediaUploadRequest extends $pb.GeneratedMessage {
  factory CreateChatMediaUploadRequest({
    $core.String? idempotencyKey,
    $core.String? conversationId,
    $core.String? groupId,
    $fixnum.Int64? sizeBytes,
    $core.String? contentMd5,
  }) {
    final result = CreateChatMediaUploadRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (conversationId != null) result.conversationId = conversationId;
    if (groupId != null) result.groupId = groupId;
    if (sizeBytes != null) result.sizeBytes = sizeBytes;
    if (contentMd5 != null) result.contentMd5 = contentMd5;
    return result;
  }

  CreateChatMediaUploadRequest._();

  factory CreateChatMediaUploadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChatMediaUploadRequest()..mergeFromBuffer(data, registry);
  factory CreateChatMediaUploadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChatMediaUploadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateChatMediaUploadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateChatMediaUploadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'conversationId')
    ..aOS(3, _omitFieldNames ? '' : 'groupId')
    ..aInt64(4, _omitFieldNames ? '' : 'sizeBytes')
    ..aOS(5, _omitFieldNames ? '' : 'contentMd5')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChatMediaUploadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChatMediaUploadRequest copyWith(
          void Function(CreateChatMediaUploadRequest) updates) =>
      super.copyWith(
              (message) => updates(message as CreateChatMediaUploadRequest))
          as CreateChatMediaUploadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateChatMediaUploadRequest() / CreateChatMediaUploadRequest.new instead')
  static CreateChatMediaUploadRequest create() =>
      CreateChatMediaUploadRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateChatMediaUploadRequest._();
  @$core.override
  CreateChatMediaUploadRequest createEmptyInstance() =>
      CreateChatMediaUploadRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateChatMediaUploadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateChatMediaUploadRequest>(
          CreateChatMediaUploadRequest.$_createMessage);
  static CreateChatMediaUploadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get conversationId => $_getSZ(1);
  @$pb.TagNumber(2)
  set conversationId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasConversationId() => $_has(1);
  @$pb.TagNumber(2)
  void clearConversationId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get groupId => $_getSZ(2);
  @$pb.TagNumber(3)
  set groupId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasGroupId() => $_has(2);
  @$pb.TagNumber(3)
  void clearGroupId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get sizeBytes => $_getI64(3);
  @$pb.TagNumber(4)
  set sizeBytes($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSizeBytes() => $_has(3);
  @$pb.TagNumber(4)
  void clearSizeBytes() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get contentMd5 => $_getSZ(4);
  @$pb.TagNumber(5)
  set contentMd5($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasContentMd5() => $_has(4);
  @$pb.TagNumber(5)
  void clearContentMd5() => $_clearField(5);
}

class CreateChatMediaUploadResponse extends $pb.GeneratedMessage {
  factory CreateChatMediaUploadResponse({
    $core.String? objectId,
    $core.String? uploadUrl,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? uploadHeaders,
    $0.Timestamp? deleteAfter,
  }) {
    final result = CreateChatMediaUploadResponse._();
    if (objectId != null) result.objectId = objectId;
    if (uploadUrl != null) result.uploadUrl = uploadUrl;
    if (uploadHeaders != null) result.uploadHeaders.addEntries(uploadHeaders);
    if (deleteAfter != null) result.deleteAfter = deleteAfter;
    return result;
  }

  CreateChatMediaUploadResponse._();

  factory CreateChatMediaUploadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChatMediaUploadResponse()..mergeFromBuffer(data, registry);
  factory CreateChatMediaUploadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateChatMediaUploadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateChatMediaUploadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateChatMediaUploadResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'objectId')
    ..aOS(2, _omitFieldNames ? '' : 'uploadUrl')
    ..m<$core.String, $core.String>(3, _omitFieldNames ? '' : 'uploadHeaders',
        entryClassName: 'CreateChatMediaUploadResponse.UploadHeadersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('dzeroth.messaging.v1'))
    ..aOM<$0.Timestamp>(4, _omitFieldNames ? '' : 'deleteAfter',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChatMediaUploadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateChatMediaUploadResponse copyWith(
          void Function(CreateChatMediaUploadResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CreateChatMediaUploadResponse))
          as CreateChatMediaUploadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateChatMediaUploadResponse() / CreateChatMediaUploadResponse.new instead')
  static CreateChatMediaUploadResponse create() =>
      CreateChatMediaUploadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateChatMediaUploadResponse._();
  @$core.override
  CreateChatMediaUploadResponse createEmptyInstance() =>
      CreateChatMediaUploadResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateChatMediaUploadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateChatMediaUploadResponse>(
          CreateChatMediaUploadResponse.$_createMessage);
  static CreateChatMediaUploadResponse? _defaultInstance;

  /// Opaque; goes into MessageContent.media.object_id.
  @$pb.TagNumber(1)
  $core.String get objectId => $_getSZ(0);
  @$pb.TagNumber(1)
  set objectId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasObjectId() => $_has(0);
  @$pb.TagNumber(1)
  void clearObjectId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get uploadUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set uploadUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUploadUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUploadUrl() => $_clearField(2);

  /// The exact headers the PUT must carry.
  @$pb.TagNumber(3)
  $pb.PbMap<$core.String, $core.String> get uploadHeaders => $_getMap(2);

  /// When the object is deleted (upload time + 30 days, at the latest a day after: bucket lifecycle).
  @$pb.TagNumber(4)
  $0.Timestamp get deleteAfter => $_getN(3);
  @$pb.TagNumber(4)
  set deleteAfter($0.Timestamp value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasDeleteAfter() => $_has(3);
  @$pb.TagNumber(4)
  void clearDeleteAfter() => $_clearField(4);
  @$pb.TagNumber(4)
  $0.Timestamp ensureDeleteAfter() => $_ensure(3);
}

class GetChatMediaDownloadRequest extends $pb.GeneratedMessage {
  factory GetChatMediaDownloadRequest({
    $core.String? conversationId,
    $core.String? groupId,
    $core.String? objectId,
  }) {
    final result = GetChatMediaDownloadRequest._();
    if (conversationId != null) result.conversationId = conversationId;
    if (groupId != null) result.groupId = groupId;
    if (objectId != null) result.objectId = objectId;
    return result;
  }

  GetChatMediaDownloadRequest._();

  factory GetChatMediaDownloadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChatMediaDownloadRequest()..mergeFromBuffer(data, registry);
  factory GetChatMediaDownloadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChatMediaDownloadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetChatMediaDownloadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetChatMediaDownloadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'objectId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChatMediaDownloadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChatMediaDownloadRequest copyWith(
          void Function(GetChatMediaDownloadRequest) updates) =>
      super.copyWith(
              (message) => updates(message as GetChatMediaDownloadRequest))
          as GetChatMediaDownloadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetChatMediaDownloadRequest() / GetChatMediaDownloadRequest.new instead')
  static GetChatMediaDownloadRequest create() =>
      GetChatMediaDownloadRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetChatMediaDownloadRequest._();
  @$core.override
  GetChatMediaDownloadRequest createEmptyInstance() =>
      GetChatMediaDownloadRequest._();
  @$core.pragma('dart2js:noInline')
  static GetChatMediaDownloadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetChatMediaDownloadRequest>(
          GetChatMediaDownloadRequest.$_createMessage);
  static GetChatMediaDownloadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get objectId => $_getSZ(2);
  @$pb.TagNumber(3)
  set objectId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasObjectId() => $_has(2);
  @$pb.TagNumber(3)
  void clearObjectId() => $_clearField(3);
}

class GetChatMediaDownloadResponse extends $pb.GeneratedMessage {
  factory GetChatMediaDownloadResponse({
    $core.String? url,
  }) {
    final result = GetChatMediaDownloadResponse._();
    if (url != null) result.url = url;
    return result;
  }

  GetChatMediaDownloadResponse._();

  factory GetChatMediaDownloadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChatMediaDownloadResponse()..mergeFromBuffer(data, registry);
  factory GetChatMediaDownloadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChatMediaDownloadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetChatMediaDownloadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetChatMediaDownloadResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'url')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChatMediaDownloadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChatMediaDownloadResponse copyWith(
          void Function(GetChatMediaDownloadResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetChatMediaDownloadResponse))
          as GetChatMediaDownloadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetChatMediaDownloadResponse() / GetChatMediaDownloadResponse.new instead')
  static GetChatMediaDownloadResponse create() =>
      GetChatMediaDownloadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetChatMediaDownloadResponse._();
  @$core.override
  GetChatMediaDownloadResponse createEmptyInstance() =>
      GetChatMediaDownloadResponse._();
  @$core.pragma('dart2js:noInline')
  static GetChatMediaDownloadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetChatMediaDownloadResponse>(
          GetChatMediaDownloadResponse.$_createMessage);
  static GetChatMediaDownloadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => $_clearField(1);
}

class CreateArchiveUploadRequest extends $pb.GeneratedMessage {
  factory CreateArchiveUploadRequest({
    $core.String? archiveId,
    $core.int? file,
    $fixnum.Int64? sizeBytes,
    $core.String? contentMd5,
    $core.bool? backup,
  }) {
    final result = CreateArchiveUploadRequest._();
    if (archiveId != null) result.archiveId = archiveId;
    if (file != null) result.file = file;
    if (sizeBytes != null) result.sizeBytes = sizeBytes;
    if (contentMd5 != null) result.contentMd5 = contentMd5;
    if (backup != null) result.backup = backup;
    return result;
  }

  CreateArchiveUploadRequest._();

  factory CreateArchiveUploadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateArchiveUploadRequest()..mergeFromBuffer(data, registry);
  factory CreateArchiveUploadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateArchiveUploadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateArchiveUploadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateArchiveUploadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aI(2, _omitFieldNames ? '' : 'file', fieldType: $pb.PbFieldType.OU3)
    ..aInt64(3, _omitFieldNames ? '' : 'sizeBytes')
    ..aOS(4, _omitFieldNames ? '' : 'contentMd5')
    ..aOB(5, _omitFieldNames ? '' : 'backup')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateArchiveUploadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateArchiveUploadRequest copyWith(
          void Function(CreateArchiveUploadRequest) updates) =>
      super.copyWith(
              (message) => updates(message as CreateArchiveUploadRequest))
          as CreateArchiveUploadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateArchiveUploadRequest() / CreateArchiveUploadRequest.new instead')
  static CreateArchiveUploadRequest create() => CreateArchiveUploadRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateArchiveUploadRequest._();
  @$core.override
  CreateArchiveUploadRequest createEmptyInstance() =>
      CreateArchiveUploadRequest._();
  @$core.pragma('dart2js:noInline')
  static CreateArchiveUploadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateArchiveUploadRequest>(
          CreateArchiveUploadRequest.$_createMessage);
  static CreateArchiveUploadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get file => $_getIZ(1);
  @$pb.TagNumber(2)
  set file($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFile() => $_has(1);
  @$pb.TagNumber(2)
  void clearFile() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get sizeBytes => $_getI64(2);
  @$pb.TagNumber(3)
  set sizeBytes($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSizeBytes() => $_has(2);
  @$pb.TagNumber(3)
  void clearSizeBytes() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get contentMd5 => $_getSZ(3);
  @$pb.TagNumber(4)
  set contentMd5($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasContentMd5() => $_has(3);
  @$pb.TagNumber(4)
  void clearContentMd5() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get backup => $_getBF(4);
  @$pb.TagNumber(5)
  set backup($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasBackup() => $_has(4);
  @$pb.TagNumber(5)
  void clearBackup() => $_clearField(5);
}

class CreateArchiveUploadResponse extends $pb.GeneratedMessage {
  factory CreateArchiveUploadResponse({
    $core.String? uploadUrl,
    $core.Iterable<$core.MapEntry<$core.String, $core.String>>? uploadHeaders,
  }) {
    final result = CreateArchiveUploadResponse._();
    if (uploadUrl != null) result.uploadUrl = uploadUrl;
    if (uploadHeaders != null) result.uploadHeaders.addEntries(uploadHeaders);
    return result;
  }

  CreateArchiveUploadResponse._();

  factory CreateArchiveUploadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateArchiveUploadResponse()..mergeFromBuffer(data, registry);
  factory CreateArchiveUploadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateArchiveUploadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateArchiveUploadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CreateArchiveUploadResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'uploadUrl')
    ..m<$core.String, $core.String>(2, _omitFieldNames ? '' : 'uploadHeaders',
        entryClassName: 'CreateArchiveUploadResponse.UploadHeadersEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OS,
        packageName: const $pb.PackageName('dzeroth.messaging.v1'))
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateArchiveUploadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateArchiveUploadResponse copyWith(
          void Function(CreateArchiveUploadResponse) updates) =>
      super.copyWith(
              (message) => updates(message as CreateArchiveUploadResponse))
          as CreateArchiveUploadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use CreateArchiveUploadResponse() / CreateArchiveUploadResponse.new instead')
  static CreateArchiveUploadResponse create() =>
      CreateArchiveUploadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      CreateArchiveUploadResponse._();
  @$core.override
  CreateArchiveUploadResponse createEmptyInstance() =>
      CreateArchiveUploadResponse._();
  @$core.pragma('dart2js:noInline')
  static CreateArchiveUploadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateArchiveUploadResponse>(
          CreateArchiveUploadResponse.$_createMessage);
  static CreateArchiveUploadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get uploadUrl => $_getSZ(0);
  @$pb.TagNumber(1)
  set uploadUrl($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUploadUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUploadUrl() => $_clearField(1);

  /// The exact headers the PUT must carry.
  @$pb.TagNumber(2)
  $pb.PbMap<$core.String, $core.String> get uploadHeaders => $_getMap(1);
}

class OfferArchiveRequest extends $pb.GeneratedMessage {
  factory OfferArchiveRequest({
    $core.String? archiveId,
    $core.String? senderDeviceId,
    $core.String? targetDeviceId,
    $core.List<$core.int>? welcome,
    $core.List<$core.int>? header,
    $core.int? files,
  }) {
    final result = OfferArchiveRequest._();
    if (archiveId != null) result.archiveId = archiveId;
    if (senderDeviceId != null) result.senderDeviceId = senderDeviceId;
    if (targetDeviceId != null) result.targetDeviceId = targetDeviceId;
    if (welcome != null) result.welcome = welcome;
    if (header != null) result.header = header;
    if (files != null) result.files = files;
    return result;
  }

  OfferArchiveRequest._();

  factory OfferArchiveRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OfferArchiveRequest()..mergeFromBuffer(data, registry);
  factory OfferArchiveRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OfferArchiveRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OfferArchiveRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: OfferArchiveRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOS(2, _omitFieldNames ? '' : 'senderDeviceId')
    ..aOS(3, _omitFieldNames ? '' : 'targetDeviceId')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'header', $pb.PbFieldType.OY)
    ..aI(6, _omitFieldNames ? '' : 'files', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OfferArchiveRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OfferArchiveRequest copyWith(void Function(OfferArchiveRequest) updates) =>
      super.copyWith((message) => updates(message as OfferArchiveRequest))
          as OfferArchiveRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use OfferArchiveRequest() / OfferArchiveRequest.new instead')
  static OfferArchiveRequest create() => OfferArchiveRequest._();
  static $pb.GeneratedMessage $_createMessage() => OfferArchiveRequest._();
  @$core.override
  OfferArchiveRequest createEmptyInstance() => OfferArchiveRequest._();
  @$core.pragma('dart2js:noInline')
  static OfferArchiveRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OfferArchiveRequest>(
          OfferArchiveRequest.$_createMessage);
  static OfferArchiveRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get senderDeviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set senderDeviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSenderDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSenderDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get targetDeviceId => $_getSZ(2);
  @$pb.TagNumber(3)
  set targetDeviceId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTargetDeviceId() => $_has(2);
  @$pb.TagNumber(3)
  void clearTargetDeviceId() => $_clearField(3);

  /// The MLS Welcome of the two devices' group, for the target device.
  @$pb.TagNumber(4)
  $core.List<$core.int> get welcome => $_getN(3);
  @$pb.TagNumber(4)
  set welcome($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasWelcome() => $_has(3);
  @$pb.TagNumber(4)
  void clearWelcome() => $_clearField(4);

  /// That group's one application message: an ArchiveHeader.
  @$pb.TagNumber(5)
  $core.List<$core.int> get header => $_getN(4);
  @$pb.TagNumber(5)
  set header($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasHeader() => $_has(4);
  @$pb.TagNumber(5)
  void clearHeader() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get files => $_getIZ(5);
  @$pb.TagNumber(6)
  set files($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasFiles() => $_has(5);
  @$pb.TagNumber(6)
  void clearFiles() => $_clearField(6);
}

class OfferArchiveResponse extends $pb.GeneratedMessage {
  factory OfferArchiveResponse() => OfferArchiveResponse._();

  OfferArchiveResponse._();

  factory OfferArchiveResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OfferArchiveResponse()..mergeFromBuffer(data, registry);
  factory OfferArchiveResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      OfferArchiveResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'OfferArchiveResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: OfferArchiveResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OfferArchiveResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  OfferArchiveResponse copyWith(void Function(OfferArchiveResponse) updates) =>
      super.copyWith((message) => updates(message as OfferArchiveResponse))
          as OfferArchiveResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use OfferArchiveResponse() / OfferArchiveResponse.new instead')
  static OfferArchiveResponse create() => OfferArchiveResponse._();
  static $pb.GeneratedMessage $_createMessage() => OfferArchiveResponse._();
  @$core.override
  OfferArchiveResponse createEmptyInstance() => OfferArchiveResponse._();
  @$core.pragma('dart2js:noInline')
  static OfferArchiveResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<OfferArchiveResponse>(
          OfferArchiveResponse.$_createMessage);
  static OfferArchiveResponse? _defaultInstance;
}

class ListArchivesRequest extends $pb.GeneratedMessage {
  factory ListArchivesRequest({
    $core.String? deviceId,
  }) {
    final result = ListArchivesRequest._();
    if (deviceId != null) result.deviceId = deviceId;
    return result;
  }

  ListArchivesRequest._();

  factory ListArchivesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListArchivesRequest()..mergeFromBuffer(data, registry);
  factory ListArchivesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListArchivesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListArchivesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListArchivesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'deviceId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListArchivesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListArchivesRequest copyWith(void Function(ListArchivesRequest) updates) =>
      super.copyWith((message) => updates(message as ListArchivesRequest))
          as ListArchivesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListArchivesRequest() / ListArchivesRequest.new instead')
  static ListArchivesRequest create() => ListArchivesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListArchivesRequest._();
  @$core.override
  ListArchivesRequest createEmptyInstance() => ListArchivesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListArchivesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListArchivesRequest>(
          ListArchivesRequest.$_createMessage);
  static ListArchivesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get deviceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set deviceId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceId() => $_clearField(1);
}

class ListArchivesResponse extends $pb.GeneratedMessage {
  factory ListArchivesResponse({
    $core.Iterable<Archive>? archives,
  }) {
    final result = ListArchivesResponse._();
    if (archives != null) result.archives.addAll(archives);
    return result;
  }

  ListArchivesResponse._();

  factory ListArchivesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListArchivesResponse()..mergeFromBuffer(data, registry);
  factory ListArchivesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListArchivesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListArchivesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListArchivesResponse.$_createMessage)
    ..pPM<Archive>(1, _omitFieldNames ? '' : 'archives',
        subBuilder: Archive.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListArchivesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListArchivesResponse copyWith(void Function(ListArchivesResponse) updates) =>
      super.copyWith((message) => updates(message as ListArchivesResponse))
          as ListArchivesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListArchivesResponse() / ListArchivesResponse.new instead')
  static ListArchivesResponse create() => ListArchivesResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListArchivesResponse._();
  @$core.override
  ListArchivesResponse createEmptyInstance() => ListArchivesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListArchivesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListArchivesResponse>(
          ListArchivesResponse.$_createMessage);
  static ListArchivesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Archive> get archives => $_getList(0);
}

/// An archive as the server knows it.
class Archive extends $pb.GeneratedMessage {
  factory Archive({
    $core.String? archiveId,
    $core.String? senderDeviceId,
    $core.List<$core.int>? welcome,
    $core.List<$core.int>? header,
    $core.int? files,
    $0.Timestamp? createdAt,
    $0.Timestamp? expiresAt,
  }) {
    final result = Archive._();
    if (archiveId != null) result.archiveId = archiveId;
    if (senderDeviceId != null) result.senderDeviceId = senderDeviceId;
    if (welcome != null) result.welcome = welcome;
    if (header != null) result.header = header;
    if (files != null) result.files = files;
    if (createdAt != null) result.createdAt = createdAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  Archive._();

  factory Archive.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Archive()..mergeFromBuffer(data, registry);
  factory Archive.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Archive()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Archive',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Archive.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOS(2, _omitFieldNames ? '' : 'senderDeviceId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'header', $pb.PbFieldType.OY)
    ..aI(5, _omitFieldNames ? '' : 'files', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(7, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Archive clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Archive copyWith(void Function(Archive) updates) =>
      super.copyWith((message) => updates(message as Archive)) as Archive;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Archive() / Archive.new instead')
  static Archive create() => Archive._();
  static $pb.GeneratedMessage $_createMessage() => Archive._();
  @$core.override
  Archive createEmptyInstance() => Archive._();
  @$core.pragma('dart2js:noInline')
  static Archive getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Archive>(Archive.$_createMessage);
  static Archive? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get senderDeviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set senderDeviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSenderDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSenderDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get welcome => $_getN(2);
  @$pb.TagNumber(3)
  set welcome($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasWelcome() => $_has(2);
  @$pb.TagNumber(3)
  void clearWelcome() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.List<$core.int> get header => $_getN(3);
  @$pb.TagNumber(4)
  set header($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasHeader() => $_has(3);
  @$pb.TagNumber(4)
  void clearHeader() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get files => $_getIZ(4);
  @$pb.TagNumber(5)
  set files($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFiles() => $_has(4);
  @$pb.TagNumber(5)
  void clearFiles() => $_clearField(5);

  @$pb.TagNumber(6)
  $0.Timestamp get createdAt => $_getN(5);
  @$pb.TagNumber(6)
  set createdAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureCreatedAt() => $_ensure(5);

  @$pb.TagNumber(7)
  $0.Timestamp get expiresAt => $_getN(6);
  @$pb.TagNumber(7)
  set expiresAt($0.Timestamp value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasExpiresAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearExpiresAt() => $_clearField(7);
  @$pb.TagNumber(7)
  $0.Timestamp ensureExpiresAt() => $_ensure(6);
}

class GetArchiveDownloadRequest extends $pb.GeneratedMessage {
  factory GetArchiveDownloadRequest({
    $core.String? archiveId,
    $core.String? deviceId,
    $core.int? file,
    $core.bool? backup,
  }) {
    final result = GetArchiveDownloadRequest._();
    if (archiveId != null) result.archiveId = archiveId;
    if (deviceId != null) result.deviceId = deviceId;
    if (file != null) result.file = file;
    if (backup != null) result.backup = backup;
    return result;
  }

  GetArchiveDownloadRequest._();

  factory GetArchiveDownloadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetArchiveDownloadRequest()..mergeFromBuffer(data, registry);
  factory GetArchiveDownloadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetArchiveDownloadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetArchiveDownloadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetArchiveDownloadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..aI(3, _omitFieldNames ? '' : 'file', fieldType: $pb.PbFieldType.OU3)
    ..aOB(4, _omitFieldNames ? '' : 'backup')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetArchiveDownloadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetArchiveDownloadRequest copyWith(
          void Function(GetArchiveDownloadRequest) updates) =>
      super.copyWith((message) => updates(message as GetArchiveDownloadRequest))
          as GetArchiveDownloadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetArchiveDownloadRequest() / GetArchiveDownloadRequest.new instead')
  static GetArchiveDownloadRequest create() => GetArchiveDownloadRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetArchiveDownloadRequest._();
  @$core.override
  GetArchiveDownloadRequest createEmptyInstance() =>
      GetArchiveDownloadRequest._();
  @$core.pragma('dart2js:noInline')
  static GetArchiveDownloadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetArchiveDownloadRequest>(
          GetArchiveDownloadRequest.$_createMessage);
  static GetArchiveDownloadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get file => $_getIZ(2);
  @$pb.TagNumber(3)
  set file($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFile() => $_has(2);
  @$pb.TagNumber(3)
  void clearFile() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get backup => $_getBF(3);
  @$pb.TagNumber(4)
  set backup($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBackup() => $_has(3);
  @$pb.TagNumber(4)
  void clearBackup() => $_clearField(4);
}

class GetArchiveDownloadResponse extends $pb.GeneratedMessage {
  factory GetArchiveDownloadResponse({
    $core.String? url,
  }) {
    final result = GetArchiveDownloadResponse._();
    if (url != null) result.url = url;
    return result;
  }

  GetArchiveDownloadResponse._();

  factory GetArchiveDownloadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetArchiveDownloadResponse()..mergeFromBuffer(data, registry);
  factory GetArchiveDownloadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetArchiveDownloadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetArchiveDownloadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GetArchiveDownloadResponse.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'url')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetArchiveDownloadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetArchiveDownloadResponse copyWith(
          void Function(GetArchiveDownloadResponse) updates) =>
      super.copyWith(
              (message) => updates(message as GetArchiveDownloadResponse))
          as GetArchiveDownloadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use GetArchiveDownloadResponse() / GetArchiveDownloadResponse.new instead')
  static GetArchiveDownloadResponse create() => GetArchiveDownloadResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      GetArchiveDownloadResponse._();
  @$core.override
  GetArchiveDownloadResponse createEmptyInstance() =>
      GetArchiveDownloadResponse._();
  @$core.pragma('dart2js:noInline')
  static GetArchiveDownloadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetArchiveDownloadResponse>(
          GetArchiveDownloadResponse.$_createMessage);
  static GetArchiveDownloadResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get url => $_getSZ(0);
  @$pb.TagNumber(1)
  set url($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearUrl() => $_clearField(1);
}

class DeleteArchiveRequest extends $pb.GeneratedMessage {
  factory DeleteArchiveRequest({
    $core.String? archiveId,
    $core.bool? backup,
  }) {
    final result = DeleteArchiveRequest._();
    if (archiveId != null) result.archiveId = archiveId;
    if (backup != null) result.backup = backup;
    return result;
  }

  DeleteArchiveRequest._();

  factory DeleteArchiveRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteArchiveRequest()..mergeFromBuffer(data, registry);
  factory DeleteArchiveRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteArchiveRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteArchiveRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: DeleteArchiveRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOB(2, _omitFieldNames ? '' : 'backup')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteArchiveRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteArchiveRequest copyWith(void Function(DeleteArchiveRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteArchiveRequest))
          as DeleteArchiveRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteArchiveRequest() / DeleteArchiveRequest.new instead')
  static DeleteArchiveRequest create() => DeleteArchiveRequest._();
  static $pb.GeneratedMessage $_createMessage() => DeleteArchiveRequest._();
  @$core.override
  DeleteArchiveRequest createEmptyInstance() => DeleteArchiveRequest._();
  @$core.pragma('dart2js:noInline')
  static DeleteArchiveRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteArchiveRequest>(
          DeleteArchiveRequest.$_createMessage);
  static DeleteArchiveRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get backup => $_getBF(1);
  @$pb.TagNumber(2)
  set backup($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBackup() => $_has(1);
  @$pb.TagNumber(2)
  void clearBackup() => $_clearField(2);
}

class DeleteArchiveResponse extends $pb.GeneratedMessage {
  factory DeleteArchiveResponse() => DeleteArchiveResponse._();

  DeleteArchiveResponse._();

  factory DeleteArchiveResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteArchiveResponse()..mergeFromBuffer(data, registry);
  factory DeleteArchiveResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteArchiveResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteArchiveResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: DeleteArchiveResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteArchiveResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteArchiveResponse copyWith(
          void Function(DeleteArchiveResponse) updates) =>
      super.copyWith((message) => updates(message as DeleteArchiveResponse))
          as DeleteArchiveResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteArchiveResponse() / DeleteArchiveResponse.new instead')
  static DeleteArchiveResponse create() => DeleteArchiveResponse._();
  static $pb.GeneratedMessage $_createMessage() => DeleteArchiveResponse._();
  @$core.override
  DeleteArchiveResponse createEmptyInstance() => DeleteArchiveResponse._();
  @$core.pragma('dart2js:noInline')
  static DeleteArchiveResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteArchiveResponse>(
          DeleteArchiveResponse.$_createMessage);
  static DeleteArchiveResponse? _defaultInstance;
}

class PutBackupRequest extends $pb.GeneratedMessage {
  factory PutBackupRequest({
    $core.String? archiveId,
    $core.String? deviceId,
    $core.List<$core.int>? header,
    $core.int? files,
  }) {
    final result = PutBackupRequest._();
    if (archiveId != null) result.archiveId = archiveId;
    if (deviceId != null) result.deviceId = deviceId;
    if (header != null) result.header = header;
    if (files != null) result.files = files;
    return result;
  }

  PutBackupRequest._();

  factory PutBackupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutBackupRequest()..mergeFromBuffer(data, registry);
  factory PutBackupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutBackupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PutBackupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: PutBackupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'header', $pb.PbFieldType.OY)
    ..aI(4, _omitFieldNames ? '' : 'files', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutBackupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutBackupRequest copyWith(void Function(PutBackupRequest) updates) =>
      super.copyWith((message) => updates(message as PutBackupRequest))
          as PutBackupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PutBackupRequest() / PutBackupRequest.new instead')
  static PutBackupRequest create() => PutBackupRequest._();
  static $pb.GeneratedMessage $_createMessage() => PutBackupRequest._();
  @$core.override
  PutBackupRequest createEmptyInstance() => PutBackupRequest._();
  @$core.pragma('dart2js:noInline')
  static PutBackupRequest getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PutBackupRequest>(
          PutBackupRequest.$_createMessage);
  static PutBackupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get header => $_getN(2);
  @$pb.TagNumber(3)
  set header($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHeader() => $_has(2);
  @$pb.TagNumber(3)
  void clearHeader() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get files => $_getIZ(3);
  @$pb.TagNumber(4)
  set files($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFiles() => $_has(3);
  @$pb.TagNumber(4)
  void clearFiles() => $_clearField(4);
}

class PutBackupResponse extends $pb.GeneratedMessage {
  factory PutBackupResponse({
    $0.Timestamp? expiresAt,
  }) {
    final result = PutBackupResponse._();
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  PutBackupResponse._();

  factory PutBackupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutBackupResponse()..mergeFromBuffer(data, registry);
  factory PutBackupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutBackupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PutBackupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: PutBackupResponse.$_createMessage)
    ..aOM<$0.Timestamp>(1, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutBackupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutBackupResponse copyWith(void Function(PutBackupResponse) updates) =>
      super.copyWith((message) => updates(message as PutBackupResponse))
          as PutBackupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PutBackupResponse() / PutBackupResponse.new instead')
  static PutBackupResponse create() => PutBackupResponse._();
  static $pb.GeneratedMessage $_createMessage() => PutBackupResponse._();
  @$core.override
  PutBackupResponse createEmptyInstance() => PutBackupResponse._();
  @$core.pragma('dart2js:noInline')
  static PutBackupResponse getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PutBackupResponse>(
          PutBackupResponse.$_createMessage);
  static PutBackupResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $0.Timestamp get expiresAt => $_getN(0);
  @$pb.TagNumber(1)
  set expiresAt($0.Timestamp value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasExpiresAt() => $_has(0);
  @$pb.TagNumber(1)
  void clearExpiresAt() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.Timestamp ensureExpiresAt() => $_ensure(0);
}

class ListBackupsRequest extends $pb.GeneratedMessage {
  factory ListBackupsRequest() => ListBackupsRequest._();

  ListBackupsRequest._();

  factory ListBackupsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBackupsRequest()..mergeFromBuffer(data, registry);
  factory ListBackupsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBackupsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBackupsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListBackupsRequest.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBackupsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBackupsRequest copyWith(void Function(ListBackupsRequest) updates) =>
      super.copyWith((message) => updates(message as ListBackupsRequest))
          as ListBackupsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListBackupsRequest() / ListBackupsRequest.new instead')
  static ListBackupsRequest create() => ListBackupsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListBackupsRequest._();
  @$core.override
  ListBackupsRequest createEmptyInstance() => ListBackupsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListBackupsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBackupsRequest>(
          ListBackupsRequest.$_createMessage);
  static ListBackupsRequest? _defaultInstance;
}

class ListBackupsResponse extends $pb.GeneratedMessage {
  factory ListBackupsResponse({
    $core.Iterable<Backup>? backups,
  }) {
    final result = ListBackupsResponse._();
    if (backups != null) result.backups.addAll(backups);
    return result;
  }

  ListBackupsResponse._();

  factory ListBackupsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBackupsResponse()..mergeFromBuffer(data, registry);
  factory ListBackupsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListBackupsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListBackupsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListBackupsResponse.$_createMessage)
    ..pPM<Backup>(1, _omitFieldNames ? '' : 'backups',
        subBuilder: Backup.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBackupsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListBackupsResponse copyWith(void Function(ListBackupsResponse) updates) =>
      super.copyWith((message) => updates(message as ListBackupsResponse))
          as ListBackupsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use ListBackupsResponse() / ListBackupsResponse.new instead')
  static ListBackupsResponse create() => ListBackupsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListBackupsResponse._();
  @$core.override
  ListBackupsResponse createEmptyInstance() => ListBackupsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListBackupsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListBackupsResponse>(
          ListBackupsResponse.$_createMessage);
  static ListBackupsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Backup> get backups => $_getList(0);
}

class Backup extends $pb.GeneratedMessage {
  factory Backup({
    $core.String? archiveId,
    $core.String? deviceId,
    $core.List<$core.int>? header,
    $core.int? files,
    $0.Timestamp? createdAt,
    $0.Timestamp? expiresAt,
  }) {
    final result = Backup._();
    if (archiveId != null) result.archiveId = archiveId;
    if (deviceId != null) result.deviceId = deviceId;
    if (header != null) result.header = header;
    if (files != null) result.files = files;
    if (createdAt != null) result.createdAt = createdAt;
    if (expiresAt != null) result.expiresAt = expiresAt;
    return result;
  }

  Backup._();

  factory Backup.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Backup()..mergeFromBuffer(data, registry);
  factory Backup.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Backup()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Backup',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: Backup.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'archiveId')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'header', $pb.PbFieldType.OY)
    ..aI(4, _omitFieldNames ? '' : 'files', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'expiresAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Backup clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Backup copyWith(void Function(Backup) updates) =>
      super.copyWith((message) => updates(message as Backup)) as Backup;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Backup() / Backup.new instead')
  static Backup create() => Backup._();
  static $pb.GeneratedMessage $_createMessage() => Backup._();
  @$core.override
  Backup createEmptyInstance() => Backup._();
  @$core.pragma('dart2js:noInline')
  static Backup getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Backup>(Backup.$_createMessage);
  static Backup? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get archiveId => $_getSZ(0);
  @$pb.TagNumber(1)
  set archiveId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasArchiveId() => $_has(0);
  @$pb.TagNumber(1)
  void clearArchiveId() => $_clearField(1);

  /// The device that made it, which may be gone.
  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get header => $_getN(2);
  @$pb.TagNumber(3)
  set header($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHeader() => $_has(2);
  @$pb.TagNumber(3)
  void clearHeader() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get files => $_getIZ(3);
  @$pb.TagNumber(4)
  set files($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFiles() => $_has(3);
  @$pb.TagNumber(4)
  void clearFiles() => $_clearField(4);

  @$pb.TagNumber(5)
  $0.Timestamp get createdAt => $_getN(4);
  @$pb.TagNumber(5)
  set createdAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCreatedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearCreatedAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureCreatedAt() => $_ensure(4);

  @$pb.TagNumber(6)
  $0.Timestamp get expiresAt => $_getN(5);
  @$pb.TagNumber(6)
  set expiresAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasExpiresAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearExpiresAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureExpiresAt() => $_ensure(5);
}

/// The plaintext of OfferArchiveRequest.header, and what is sealed in PutBackupRequest.header.
class ArchiveHeader extends $pb.GeneratedMessage {
  factory ArchiveHeader({
    $core.int? version,
    $core.String? archiveId,
    $core.List<$core.int>? key,
    $core.Iterable<$fixnum.Int64>? fileSizes,
    $core.int? messages,
    $fixnum.Int64? createdAtMicros,
  }) {
    final result = ArchiveHeader._();
    if (version != null) result.version = version;
    if (archiveId != null) result.archiveId = archiveId;
    if (key != null) result.key = key;
    if (fileSizes != null) result.fileSizes.addAll(fileSizes);
    if (messages != null) result.messages = messages;
    if (createdAtMicros != null) result.createdAtMicros = createdAtMicros;
    return result;
  }

  ArchiveHeader._();

  factory ArchiveHeader.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ArchiveHeader()..mergeFromBuffer(data, registry);
  factory ArchiveHeader.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ArchiveHeader()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ArchiveHeader',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ArchiveHeader.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'version', fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'archiveId')
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'key', $pb.PbFieldType.OY)
    ..p<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'fileSizes', $pb.PbFieldType.K6)
    ..aI(5, _omitFieldNames ? '' : 'messages', fieldType: $pb.PbFieldType.OU3)
    ..aInt64(6, _omitFieldNames ? '' : 'createdAtMicros')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ArchiveHeader clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ArchiveHeader copyWith(void Function(ArchiveHeader) updates) =>
      super.copyWith((message) => updates(message as ArchiveHeader))
          as ArchiveHeader;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ArchiveHeader() / ArchiveHeader.new instead')
  static ArchiveHeader create() => ArchiveHeader._();
  static $pb.GeneratedMessage $_createMessage() => ArchiveHeader._();
  @$core.override
  ArchiveHeader createEmptyInstance() => ArchiveHeader._();
  @$core.pragma('dart2js:noInline')
  static ArchiveHeader getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ArchiveHeader>(
          ArchiveHeader.$_createMessage);
  static ArchiveHeader? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get version => $_getIZ(0);
  @$pb.TagNumber(1)
  set version($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearVersion() => $_clearField(1);

  /// Must be the archive's own id: a header cannot be moved to another one.
  @$pb.TagNumber(2)
  $core.String get archiveId => $_getSZ(1);
  @$pb.TagNumber(2)
  set archiveId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasArchiveId() => $_has(1);
  @$pb.TagNumber(2)
  void clearArchiveId() => $_clearField(2);

  /// The 32-byte key of every file.
  @$pb.TagNumber(3)
  $core.List<$core.int> get key => $_getN(2);
  @$pb.TagNumber(3)
  set key($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearKey() => $_clearField(3);

  /// The plaintext size of each file, in order.
  @$pb.TagNumber(4)
  $pb.PbList<$fixnum.Int64> get fileSizes => $_getList(3);

  @$pb.TagNumber(5)
  $core.int get messages => $_getIZ(4);
  @$pb.TagNumber(5)
  set messages($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMessages() => $_has(4);
  @$pb.TagNumber(5)
  void clearMessages() => $_clearField(5);

  /// When it was made, by the device that made it: the server cannot pass an old one off as new.
  @$pb.TagNumber(6)
  $fixnum.Int64 get createdAtMicros => $_getI64(5);
  @$pb.TagNumber(6)
  set createdAtMicros($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAtMicros() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAtMicros() => $_clearField(6);
}

/// The plaintext of the files, one after the other: each record after its size as a varint.
class ArchivedMessage extends $pb.GeneratedMessage {
  factory ArchivedMessage({
    $core.String? conversationId,
    $core.bool? isGroup,
    $core.String? messageId,
    $fixnum.Int64? createdAtMicros,
    $core.bool? mine,
    $core.int? generation,
    $fixnum.Int64? epoch,
    $core.List<$core.int>? content,
    $core.List<$core.int>? originalContent,
    $fixnum.Int64? editedAtMicros,
    $fixnum.Int64? expiresAtMicros,
    $core.List<$core.int>? senderDeviceId,
    $core.String? checkedAs,
    $core.int? controlKind,
    $core.int? deliveryState,
  }) {
    final result = ArchivedMessage._();
    if (conversationId != null) result.conversationId = conversationId;
    if (isGroup != null) result.isGroup = isGroup;
    if (messageId != null) result.messageId = messageId;
    if (createdAtMicros != null) result.createdAtMicros = createdAtMicros;
    if (mine != null) result.mine = mine;
    if (generation != null) result.generation = generation;
    if (epoch != null) result.epoch = epoch;
    if (content != null) result.content = content;
    if (originalContent != null) result.originalContent = originalContent;
    if (editedAtMicros != null) result.editedAtMicros = editedAtMicros;
    if (expiresAtMicros != null) result.expiresAtMicros = expiresAtMicros;
    if (senderDeviceId != null) result.senderDeviceId = senderDeviceId;
    if (checkedAs != null) result.checkedAs = checkedAs;
    if (controlKind != null) result.controlKind = controlKind;
    if (deliveryState != null) result.deliveryState = deliveryState;
    return result;
  }

  ArchivedMessage._();

  factory ArchivedMessage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ArchivedMessage()..mergeFromBuffer(data, registry);
  factory ArchivedMessage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ArchivedMessage()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ArchivedMessage',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ArchivedMessage.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'conversationId')
    ..aOB(2, _omitFieldNames ? '' : 'isGroup')
    ..aOS(3, _omitFieldNames ? '' : 'messageId')
    ..aInt64(4, _omitFieldNames ? '' : 'createdAtMicros')
    ..aOB(5, _omitFieldNames ? '' : 'mine')
    ..aI(6, _omitFieldNames ? '' : 'generation', fieldType: $pb.PbFieldType.OU3)
    ..aInt64(7, _omitFieldNames ? '' : 'epoch')
    ..a<$core.List<$core.int>>(
        8, _omitFieldNames ? '' : 'content', $pb.PbFieldType.OY)
    ..a<$core.List<$core.int>>(
        9, _omitFieldNames ? '' : 'originalContent', $pb.PbFieldType.OY)
    ..aInt64(10, _omitFieldNames ? '' : 'editedAtMicros')
    ..aInt64(11, _omitFieldNames ? '' : 'expiresAtMicros')
    ..a<$core.List<$core.int>>(
        12, _omitFieldNames ? '' : 'senderDeviceId', $pb.PbFieldType.OY)
    ..aOS(13, _omitFieldNames ? '' : 'checkedAs')
    ..aI(14, _omitFieldNames ? '' : 'controlKind',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(15, _omitFieldNames ? '' : 'deliveryState',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ArchivedMessage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ArchivedMessage copyWith(void Function(ArchivedMessage) updates) =>
      super.copyWith((message) => updates(message as ArchivedMessage))
          as ArchivedMessage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ArchivedMessage() / ArchivedMessage.new instead')
  static ArchivedMessage create() => ArchivedMessage._();
  static $pb.GeneratedMessage $_createMessage() => ArchivedMessage._();
  @$core.override
  ArchivedMessage createEmptyInstance() => ArchivedMessage._();
  @$core.pragma('dart2js:noInline')
  static ArchivedMessage getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ArchivedMessage>(
          ArchivedMessage.$_createMessage);
  static ArchivedMessage? _defaultInstance;

  /// A one-to-one conversation id, or a group's id with is_group.
  @$pb.TagNumber(1)
  $core.String get conversationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set conversationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasConversationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearConversationId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isGroup => $_getBF(1);
  @$pb.TagNumber(2)
  set isGroup($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsGroup() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsGroup() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get messageId => $_getSZ(2);
  @$pb.TagNumber(3)
  set messageId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get createdAtMicros => $_getI64(3);
  @$pb.TagNumber(4)
  set createdAtMicros($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCreatedAtMicros() => $_has(3);
  @$pb.TagNumber(4)
  void clearCreatedAtMicros() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get mine => $_getBF(4);
  @$pb.TagNumber(5)
  set mine($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMine() => $_has(4);
  @$pb.TagNumber(5)
  void clearMine() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get generation => $_getIZ(5);
  @$pb.TagNumber(6)
  set generation($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasGeneration() => $_has(5);
  @$pb.TagNumber(6)
  void clearGeneration() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get epoch => $_getI64(6);
  @$pb.TagNumber(7)
  set epoch($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEpoch() => $_has(6);
  @$pb.TagNumber(7)
  void clearEpoch() => $_clearField(7);

  /// The serialized MessageContent as it is shown now, and as first received once edited (what a report proves).
  @$pb.TagNumber(8)
  $core.List<$core.int> get content => $_getN(7);
  @$pb.TagNumber(8)
  set content($core.List<$core.int> value) => $_setBytes(7, value);
  @$pb.TagNumber(8)
  $core.bool hasContent() => $_has(7);
  @$pb.TagNumber(8)
  void clearContent() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.List<$core.int> get originalContent => $_getN(8);
  @$pb.TagNumber(9)
  set originalContent($core.List<$core.int> value) => $_setBytes(8, value);
  @$pb.TagNumber(9)
  $core.bool hasOriginalContent() => $_has(8);
  @$pb.TagNumber(9)
  void clearOriginalContent() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get editedAtMicros => $_getI64(9);
  @$pb.TagNumber(10)
  set editedAtMicros($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasEditedAtMicros() => $_has(9);
  @$pb.TagNumber(10)
  void clearEditedAtMicros() => $_clearField(10);

  /// 0: it does not disappear.
  @$pb.TagNumber(11)
  $fixnum.Int64 get expiresAtMicros => $_getI64(10);
  @$pb.TagNumber(11)
  set expiresAtMicros($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasExpiresAtMicros() => $_has(10);
  @$pb.TagNumber(11)
  void clearExpiresAtMicros() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.List<$core.int> get senderDeviceId => $_getN(11);
  @$pb.TagNumber(12)
  set senderDeviceId($core.List<$core.int> value) => $_setBytes(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSenderDeviceId() => $_has(11);
  @$pb.TagNumber(12)
  void clearSenderDeviceId() => $_clearField(12);

  /// How the sending device had checked it (ok, unverified, ...).
  @$pb.TagNumber(13)
  $core.String get checkedAs => $_getSZ(12);
  @$pb.TagNumber(13)
  set checkedAs($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasCheckedAs() => $_has(12);
  @$pb.TagNumber(13)
  void clearCheckedAs() => $_clearField(13);

  /// A reaction or a pin; 0 for a message.
  @$pb.TagNumber(14)
  $core.int get controlKind => $_getIZ(13);
  @$pb.TagNumber(14)
  set controlKind($core.int value) => $_setUnsignedInt32(13, value);
  @$pb.TagNumber(14)
  $core.bool hasControlKind() => $_has(13);
  @$pb.TagNumber(14)
  void clearControlKind() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.int get deliveryState => $_getIZ(14);
  @$pb.TagNumber(15)
  set deliveryState($core.int value) => $_setUnsignedInt32(14, value);
  @$pb.TagNumber(15)
  $core.bool hasDeliveryState() => $_has(14);
  @$pb.TagNumber(15)
  void clearDeliveryState() => $_clearField(15);
}

class AddGroupMembersRequest extends $pb.GeneratedMessage {
  factory AddGroupMembersRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.Iterable<$core.String>? memberIds,
    GroupMlsChange? mls,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
  }) {
    final result = AddGroupMembersRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (memberIds != null) result.memberIds.addAll(memberIds);
    if (mls != null) result.mls = mls;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    return result;
  }

  AddGroupMembersRequest._();

  factory AddGroupMembersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddGroupMembersRequest()..mergeFromBuffer(data, registry);
  factory AddGroupMembersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddGroupMembersRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddGroupMembersRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AddGroupMembersRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..pPS(3, _omitFieldNames ? '' : 'memberIds')
    ..aOM<GroupMlsChange>(4, _omitFieldNames ? '' : 'mls',
        subBuilder: GroupMlsChange.$_createMessage)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddGroupMembersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddGroupMembersRequest copyWith(
          void Function(AddGroupMembersRequest) updates) =>
      super.copyWith((message) => updates(message as AddGroupMembersRequest))
          as AddGroupMembersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AddGroupMembersRequest() / AddGroupMembersRequest.new instead')
  static AddGroupMembersRequest create() => AddGroupMembersRequest._();
  static $pb.GeneratedMessage $_createMessage() => AddGroupMembersRequest._();
  @$core.override
  AddGroupMembersRequest createEmptyInstance() => AddGroupMembersRequest._();
  @$core.pragma('dart2js:noInline')
  static AddGroupMembersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddGroupMembersRequest>(
          AddGroupMembersRequest.$_createMessage);
  static AddGroupMembersRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get memberIds => $_getList(2);

  /// Encrypted groups only (required there, refused otherwise): the commit adding the new members' devices, built on
  /// (mls_generation, mls_epoch), and its welcome.
  @$pb.TagNumber(4)
  GroupMlsChange get mls => $_getN(3);
  @$pb.TagNumber(4)
  set mls(GroupMlsChange value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMls() => $_has(3);
  @$pb.TagNumber(4)
  void clearMls() => $_clearField(4);
  @$pb.TagNumber(4)
  GroupMlsChange ensureMls() => $_ensure(3);

  @$pb.TagNumber(5)
  $fixnum.Int64 get mlsGeneration => $_getI64(4);
  @$pb.TagNumber(5)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMlsGeneration() => $_has(4);
  @$pb.TagNumber(5)
  void clearMlsGeneration() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get mlsEpoch => $_getI64(5);
  @$pb.TagNumber(6)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMlsEpoch() => $_has(5);
  @$pb.TagNumber(6)
  void clearMlsEpoch() => $_clearField(6);
}

class AddGroupMembersResponse extends $pb.GeneratedMessage {
  factory AddGroupMembersResponse({
    Group? group,
  }) {
    final result = AddGroupMembersResponse._();
    if (group != null) result.group = group;
    return result;
  }

  AddGroupMembersResponse._();

  factory AddGroupMembersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddGroupMembersResponse()..mergeFromBuffer(data, registry);
  factory AddGroupMembersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AddGroupMembersResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AddGroupMembersResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AddGroupMembersResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddGroupMembersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AddGroupMembersResponse copyWith(
          void Function(AddGroupMembersResponse) updates) =>
      super.copyWith((message) => updates(message as AddGroupMembersResponse))
          as AddGroupMembersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AddGroupMembersResponse() / AddGroupMembersResponse.new instead')
  static AddGroupMembersResponse create() => AddGroupMembersResponse._();
  static $pb.GeneratedMessage $_createMessage() => AddGroupMembersResponse._();
  @$core.override
  AddGroupMembersResponse createEmptyInstance() => AddGroupMembersResponse._();
  @$core.pragma('dart2js:noInline')
  static AddGroupMembersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AddGroupMembersResponse>(
          AddGroupMembersResponse.$_createMessage);
  static AddGroupMembersResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class RemoveGroupMemberRequest extends $pb.GeneratedMessage {
  factory RemoveGroupMemberRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? userId,
    GroupMlsChange? mls,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
  }) {
    final result = RemoveGroupMemberRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (userId != null) result.userId = userId;
    if (mls != null) result.mls = mls;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    return result;
  }

  RemoveGroupMemberRequest._();

  factory RemoveGroupMemberRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveGroupMemberRequest()..mergeFromBuffer(data, registry);
  factory RemoveGroupMemberRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveGroupMemberRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveGroupMemberRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RemoveGroupMemberRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'userId')
    ..aOM<GroupMlsChange>(4, _omitFieldNames ? '' : 'mls',
        subBuilder: GroupMlsChange.$_createMessage)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveGroupMemberRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveGroupMemberRequest copyWith(
          void Function(RemoveGroupMemberRequest) updates) =>
      super.copyWith((message) => updates(message as RemoveGroupMemberRequest))
          as RemoveGroupMemberRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveGroupMemberRequest() / RemoveGroupMemberRequest.new instead')
  static RemoveGroupMemberRequest create() => RemoveGroupMemberRequest._();
  static $pb.GeneratedMessage $_createMessage() => RemoveGroupMemberRequest._();
  @$core.override
  RemoveGroupMemberRequest createEmptyInstance() =>
      RemoveGroupMemberRequest._();
  @$core.pragma('dart2js:noInline')
  static RemoveGroupMemberRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveGroupMemberRequest>(
          RemoveGroupMemberRequest.$_createMessage);
  static RemoveGroupMemberRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// The member to remove; the caller's own id leaves the group.
  @$pb.TagNumber(3)
  $core.String get userId => $_getSZ(2);
  @$pb.TagNumber(3)
  set userId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearUserId() => $_clearField(3);

  /// Encrypted groups, an admin removing someone else (required there): the commit removing that member's devices, built
  /// on (mls_generation, mls_epoch). Never with a leave.
  @$pb.TagNumber(4)
  GroupMlsChange get mls => $_getN(3);
  @$pb.TagNumber(4)
  set mls(GroupMlsChange value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasMls() => $_has(3);
  @$pb.TagNumber(4)
  void clearMls() => $_clearField(4);
  @$pb.TagNumber(4)
  GroupMlsChange ensureMls() => $_ensure(3);

  @$pb.TagNumber(5)
  $fixnum.Int64 get mlsGeneration => $_getI64(4);
  @$pb.TagNumber(5)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMlsGeneration() => $_has(4);
  @$pb.TagNumber(5)
  void clearMlsGeneration() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get mlsEpoch => $_getI64(5);
  @$pb.TagNumber(6)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMlsEpoch() => $_has(5);
  @$pb.TagNumber(6)
  void clearMlsEpoch() => $_clearField(6);
}

class RemoveGroupMemberResponse extends $pb.GeneratedMessage {
  factory RemoveGroupMemberResponse({
    Group? group,
  }) {
    final result = RemoveGroupMemberResponse._();
    if (group != null) result.group = group;
    return result;
  }

  RemoveGroupMemberResponse._();

  factory RemoveGroupMemberResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveGroupMemberResponse()..mergeFromBuffer(data, registry);
  factory RemoveGroupMemberResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RemoveGroupMemberResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RemoveGroupMemberResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RemoveGroupMemberResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveGroupMemberResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RemoveGroupMemberResponse copyWith(
          void Function(RemoveGroupMemberResponse) updates) =>
      super.copyWith((message) => updates(message as RemoveGroupMemberResponse))
          as RemoveGroupMemberResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RemoveGroupMemberResponse() / RemoveGroupMemberResponse.new instead')
  static RemoveGroupMemberResponse create() => RemoveGroupMemberResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      RemoveGroupMemberResponse._();
  @$core.override
  RemoveGroupMemberResponse createEmptyInstance() =>
      RemoveGroupMemberResponse._();
  @$core.pragma('dart2js:noInline')
  static RemoveGroupMemberResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RemoveGroupMemberResponse>(
          RemoveGroupMemberResponse.$_createMessage);
  static RemoveGroupMemberResponse? _defaultInstance;

  /// The group after the call; unset when the caller left.
  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class SetGroupAdminRequest extends $pb.GeneratedMessage {
  factory SetGroupAdminRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? userId,
    $core.bool? admin,
  }) {
    final result = SetGroupAdminRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (userId != null) result.userId = userId;
    if (admin != null) result.admin = admin;
    return result;
  }

  SetGroupAdminRequest._();

  factory SetGroupAdminRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetGroupAdminRequest()..mergeFromBuffer(data, registry);
  factory SetGroupAdminRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetGroupAdminRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetGroupAdminRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SetGroupAdminRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'userId')
    ..aOB(4, _omitFieldNames ? '' : 'admin')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetGroupAdminRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetGroupAdminRequest copyWith(void Function(SetGroupAdminRequest) updates) =>
      super.copyWith((message) => updates(message as SetGroupAdminRequest))
          as SetGroupAdminRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetGroupAdminRequest() / SetGroupAdminRequest.new instead')
  static SetGroupAdminRequest create() => SetGroupAdminRequest._();
  static $pb.GeneratedMessage $_createMessage() => SetGroupAdminRequest._();
  @$core.override
  SetGroupAdminRequest createEmptyInstance() => SetGroupAdminRequest._();
  @$core.pragma('dart2js:noInline')
  static SetGroupAdminRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetGroupAdminRequest>(
          SetGroupAdminRequest.$_createMessage);
  static SetGroupAdminRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get userId => $_getSZ(2);
  @$pb.TagNumber(3)
  set userId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get admin => $_getBF(3);
  @$pb.TagNumber(4)
  set admin($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAdmin() => $_has(3);
  @$pb.TagNumber(4)
  void clearAdmin() => $_clearField(4);
}

class SetGroupAdminResponse extends $pb.GeneratedMessage {
  factory SetGroupAdminResponse({
    Group? group,
  }) {
    final result = SetGroupAdminResponse._();
    if (group != null) result.group = group;
    return result;
  }

  SetGroupAdminResponse._();

  factory SetGroupAdminResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetGroupAdminResponse()..mergeFromBuffer(data, registry);
  factory SetGroupAdminResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetGroupAdminResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetGroupAdminResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SetGroupAdminResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetGroupAdminResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetGroupAdminResponse copyWith(
          void Function(SetGroupAdminResponse) updates) =>
      super.copyWith((message) => updates(message as SetGroupAdminResponse))
          as SetGroupAdminResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetGroupAdminResponse() / SetGroupAdminResponse.new instead')
  static SetGroupAdminResponse create() => SetGroupAdminResponse._();
  static $pb.GeneratedMessage $_createMessage() => SetGroupAdminResponse._();
  @$core.override
  SetGroupAdminResponse createEmptyInstance() => SetGroupAdminResponse._();
  @$core.pragma('dart2js:noInline')
  static SetGroupAdminResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetGroupAdminResponse>(
          SetGroupAdminResponse.$_createMessage);
  static SetGroupAdminResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class SendGroupMessageRequest extends $pb.GeneratedMessage {
  factory SendGroupMessageRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? text,
    $core.List<$core.int>? ciphertext,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? reportCommitment,
    $core.bool? controlMessage,
  }) {
    final result = SendGroupMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (text != null) result.text = text;
    if (ciphertext != null) result.ciphertext = ciphertext;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (reportCommitment != null) result.reportCommitment = reportCommitment;
    if (controlMessage != null) result.controlMessage = controlMessage;
    return result;
  }

  SendGroupMessageRequest._();

  factory SendGroupMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendGroupMessageRequest()..mergeFromBuffer(data, registry);
  factory SendGroupMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendGroupMessageRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SendGroupMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SendGroupMessageRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'text')
    ..a<$core.List<$core.int>>(
        4, _omitFieldNames ? '' : 'ciphertext', $pb.PbFieldType.OY)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        6, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        7, _omitFieldNames ? '' : 'reportCommitment', $pb.PbFieldType.OY)
    ..aOB(8, _omitFieldNames ? '' : 'controlMessage')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendGroupMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendGroupMessageRequest copyWith(
          void Function(SendGroupMessageRequest) updates) =>
      super.copyWith((message) => updates(message as SendGroupMessageRequest))
          as SendGroupMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SendGroupMessageRequest() / SendGroupMessageRequest.new instead')
  static SendGroupMessageRequest create() => SendGroupMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() => SendGroupMessageRequest._();
  @$core.override
  SendGroupMessageRequest createEmptyInstance() => SendGroupMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static SendGroupMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SendGroupMessageRequest>(
          SendGroupMessageRequest.$_createMessage);
  static SendGroupMessageRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// Plaintext groups: the post grammar (NFC, <= 280 code points, <= 10 lines).
  @$pb.TagNumber(3)
  $core.String get text => $_getSZ(2);
  @$pb.TagNumber(3)
  set text($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasText() => $_has(2);
  @$pb.TagNumber(3)
  void clearText() => $_clearField(3);

  /// Encrypted groups: the MLS application message (1-8192 bytes) built at the group's current pair, and exactly 32
  /// bytes of report commitment (as SendMessage).
  @$pb.TagNumber(4)
  $core.List<$core.int> get ciphertext => $_getN(3);
  @$pb.TagNumber(4)
  set ciphertext($core.List<$core.int> value) => $_setBytes(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCiphertext() => $_has(3);
  @$pb.TagNumber(4)
  void clearCiphertext() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get mlsGeneration => $_getI64(4);
  @$pb.TagNumber(5)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMlsGeneration() => $_has(4);
  @$pb.TagNumber(5)
  void clearMlsGeneration() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get mlsEpoch => $_getI64(5);
  @$pb.TagNumber(6)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMlsEpoch() => $_has(5);
  @$pb.TagNumber(6)
  void clearMlsEpoch() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.List<$core.int> get reportCommitment => $_getN(6);
  @$pb.TagNumber(7)
  set reportCommitment($core.List<$core.int> value) => $_setBytes(6, value);
  @$pb.TagNumber(7)
  $core.bool hasReportCommitment() => $_has(6);
  @$pb.TagNumber(7)
  void clearReportCommitment() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get controlMessage => $_getBF(7);
  @$pb.TagNumber(8)
  set controlMessage($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasControlMessage() => $_has(7);
  @$pb.TagNumber(8)
  void clearControlMessage() => $_clearField(8);
}

class SendGroupMessageResponse extends $pb.GeneratedMessage {
  factory SendGroupMessageResponse({
    GroupMessage? message,
  }) {
    final result = SendGroupMessageResponse._();
    if (message != null) result.message = message;
    return result;
  }

  SendGroupMessageResponse._();

  factory SendGroupMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendGroupMessageResponse()..mergeFromBuffer(data, registry);
  factory SendGroupMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SendGroupMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SendGroupMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: SendGroupMessageResponse.$_createMessage)
    ..aOM<GroupMessage>(1, _omitFieldNames ? '' : 'message',
        subBuilder: GroupMessage.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendGroupMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SendGroupMessageResponse copyWith(
          void Function(SendGroupMessageResponse) updates) =>
      super.copyWith((message) => updates(message as SendGroupMessageResponse))
          as SendGroupMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SendGroupMessageResponse() / SendGroupMessageResponse.new instead')
  static SendGroupMessageResponse create() => SendGroupMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() => SendGroupMessageResponse._();
  @$core.override
  SendGroupMessageResponse createEmptyInstance() =>
      SendGroupMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static SendGroupMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SendGroupMessageResponse>(
          SendGroupMessageResponse.$_createMessage);
  static SendGroupMessageResponse? _defaultInstance;

  @$pb.TagNumber(1)
  GroupMessage get message => $_getN(0);
  @$pb.TagNumber(1)
  set message(GroupMessage value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessage() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessage() => $_clearField(1);
  @$pb.TagNumber(1)
  GroupMessage ensureMessage() => $_ensure(0);
}

class ListGroupMessagesRequest extends $pb.GeneratedMessage {
  factory ListGroupMessagesRequest({
    $core.String? groupId,
    $core.int? pageSize,
    $core.String? pageToken,
    $core.String? sinceToken,
  }) {
    final result = ListGroupMessagesRequest._();
    if (groupId != null) result.groupId = groupId;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    return result;
  }

  ListGroupMessagesRequest._();

  factory ListGroupMessagesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupMessagesRequest()..mergeFromBuffer(data, registry);
  factory ListGroupMessagesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupMessagesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupMessagesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupMessagesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'groupId')
    ..aI(2, _omitFieldNames ? '' : 'pageSize')
    ..aOS(3, _omitFieldNames ? '' : 'pageToken')
    ..aOS(4, _omitFieldNames ? '' : 'sinceToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupMessagesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupMessagesRequest copyWith(
          void Function(ListGroupMessagesRequest) updates) =>
      super.copyWith((message) => updates(message as ListGroupMessagesRequest))
          as ListGroupMessagesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupMessagesRequest() / ListGroupMessagesRequest.new instead')
  static ListGroupMessagesRequest create() => ListGroupMessagesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupMessagesRequest._();
  @$core.override
  ListGroupMessagesRequest createEmptyInstance() =>
      ListGroupMessagesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListGroupMessagesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupMessagesRequest>(
          ListGroupMessagesRequest.$_createMessage);
  static ListGroupMessagesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get groupId => $_getSZ(0);
  @$pb.TagNumber(1)
  set groupId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGroupId() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroupId() => $_clearField(1);

  /// 0 => 30; max 50 (clamped).
  @$pb.TagNumber(2)
  $core.int get pageSize => $_getIZ(1);
  @$pb.TagNumber(2)
  set pageSize($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPageSize() => $_has(1);
  @$pb.TagNumber(2)
  void clearPageSize() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get pageToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set pageToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageToken() => $_clearField(3);

  /// From a previous response: only what changed after it.
  @$pb.TagNumber(4)
  $core.String get sinceToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set sinceToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSinceToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearSinceToken() => $_clearField(4);
}

class ListGroupMessagesResponse extends $pb.GeneratedMessage {
  factory ListGroupMessagesResponse({
    $core.Iterable<GroupMessage>? messages,
    $core.String? nextPageToken,
    $core.String? sinceToken,
    Group? group,
  }) {
    final result = ListGroupMessagesResponse._();
    if (messages != null) result.messages.addAll(messages);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (sinceToken != null) result.sinceToken = sinceToken;
    if (group != null) result.group = group;
    return result;
  }

  ListGroupMessagesResponse._();

  factory ListGroupMessagesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupMessagesResponse()..mergeFromBuffer(data, registry);
  factory ListGroupMessagesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupMessagesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupMessagesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupMessagesResponse.$_createMessage)
    ..pPM<GroupMessage>(1, _omitFieldNames ? '' : 'messages',
        subBuilder: GroupMessage.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOS(3, _omitFieldNames ? '' : 'sinceToken')
    ..aOM<Group>(4, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupMessagesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupMessagesResponse copyWith(
          void Function(ListGroupMessagesResponse) updates) =>
      super.copyWith((message) => updates(message as ListGroupMessagesResponse))
          as ListGroupMessagesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupMessagesResponse() / ListGroupMessagesResponse.new instead')
  static ListGroupMessagesResponse create() => ListGroupMessagesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListGroupMessagesResponse._();
  @$core.override
  ListGroupMessagesResponse createEmptyInstance() =>
      ListGroupMessagesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListGroupMessagesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupMessagesResponse>(
          ListGroupMessagesResponse.$_createMessage);
  static ListGroupMessagesResponse? _defaultInstance;

  /// Newest first for a page; oldest change first for a since request.
  @$pb.TagNumber(1)
  $pb.PbList<GroupMessage> get messages => $_getList(0);

  /// "" => no older messages (never set on a since response).
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Pass back as since_token to get later changes.
  @$pb.TagNumber(3)
  $core.String get sinceToken => $_getSZ(2);
  @$pb.TagNumber(3)
  set sinceToken($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSinceToken() => $_has(2);
  @$pb.TagNumber(3)
  void clearSinceToken() => $_clearField(3);

  /// The group, on a first page only (no page_token, no since_token).
  @$pb.TagNumber(4)
  Group get group => $_getN(3);
  @$pb.TagNumber(4)
  set group(Group value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasGroup() => $_has(3);
  @$pb.TagNumber(4)
  void clearGroup() => $_clearField(4);
  @$pb.TagNumber(4)
  Group ensureGroup() => $_ensure(3);
}

class MarkGroupReadRequest extends $pb.GeneratedMessage {
  factory MarkGroupReadRequest({
    $core.String? groupId,
  }) {
    final result = MarkGroupReadRequest._();
    if (groupId != null) result.groupId = groupId;
    return result;
  }

  MarkGroupReadRequest._();

  factory MarkGroupReadRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkGroupReadRequest()..mergeFromBuffer(data, registry);
  factory MarkGroupReadRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkGroupReadRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkGroupReadRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MarkGroupReadRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'groupId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkGroupReadRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkGroupReadRequest copyWith(void Function(MarkGroupReadRequest) updates) =>
      super.copyWith((message) => updates(message as MarkGroupReadRequest))
          as MarkGroupReadRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkGroupReadRequest() / MarkGroupReadRequest.new instead')
  static MarkGroupReadRequest create() => MarkGroupReadRequest._();
  static $pb.GeneratedMessage $_createMessage() => MarkGroupReadRequest._();
  @$core.override
  MarkGroupReadRequest createEmptyInstance() => MarkGroupReadRequest._();
  @$core.pragma('dart2js:noInline')
  static MarkGroupReadRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkGroupReadRequest>(
          MarkGroupReadRequest.$_createMessage);
  static MarkGroupReadRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get groupId => $_getSZ(0);
  @$pb.TagNumber(1)
  set groupId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGroupId() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroupId() => $_clearField(1);
}

class MarkGroupReadResponse extends $pb.GeneratedMessage {
  factory MarkGroupReadResponse() => MarkGroupReadResponse._();

  MarkGroupReadResponse._();

  factory MarkGroupReadResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkGroupReadResponse()..mergeFromBuffer(data, registry);
  factory MarkGroupReadResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MarkGroupReadResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MarkGroupReadResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: MarkGroupReadResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkGroupReadResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MarkGroupReadResponse copyWith(
          void Function(MarkGroupReadResponse) updates) =>
      super.copyWith((message) => updates(message as MarkGroupReadResponse))
          as MarkGroupReadResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use MarkGroupReadResponse() / MarkGroupReadResponse.new instead')
  static MarkGroupReadResponse create() => MarkGroupReadResponse._();
  static $pb.GeneratedMessage $_createMessage() => MarkGroupReadResponse._();
  @$core.override
  MarkGroupReadResponse createEmptyInstance() => MarkGroupReadResponse._();
  @$core.pragma('dart2js:noInline')
  static MarkGroupReadResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MarkGroupReadResponse>(
          MarkGroupReadResponse.$_createMessage);
  static MarkGroupReadResponse? _defaultInstance;
}

class EditGroupMessageRequest extends $pb.GeneratedMessage {
  factory EditGroupMessageRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? messageId,
    $core.String? text,
  }) {
    final result = EditGroupMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (messageId != null) result.messageId = messageId;
    if (text != null) result.text = text;
    return result;
  }

  EditGroupMessageRequest._();

  factory EditGroupMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditGroupMessageRequest()..mergeFromBuffer(data, registry);
  factory EditGroupMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditGroupMessageRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EditGroupMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: EditGroupMessageRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'messageId')
    ..aOS(4, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditGroupMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditGroupMessageRequest copyWith(
          void Function(EditGroupMessageRequest) updates) =>
      super.copyWith((message) => updates(message as EditGroupMessageRequest))
          as EditGroupMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EditGroupMessageRequest() / EditGroupMessageRequest.new instead')
  static EditGroupMessageRequest create() => EditGroupMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() => EditGroupMessageRequest._();
  @$core.override
  EditGroupMessageRequest createEmptyInstance() => EditGroupMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static EditGroupMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EditGroupMessageRequest>(
          EditGroupMessageRequest.$_createMessage);
  static EditGroupMessageRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get messageId => $_getSZ(2);
  @$pb.TagNumber(3)
  set messageId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get text => $_getSZ(3);
  @$pb.TagNumber(4)
  set text($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasText() => $_has(3);
  @$pb.TagNumber(4)
  void clearText() => $_clearField(4);
}

class EditGroupMessageResponse extends $pb.GeneratedMessage {
  factory EditGroupMessageResponse({
    GroupMessage? message,
  }) {
    final result = EditGroupMessageResponse._();
    if (message != null) result.message = message;
    return result;
  }

  EditGroupMessageResponse._();

  factory EditGroupMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditGroupMessageResponse()..mergeFromBuffer(data, registry);
  factory EditGroupMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EditGroupMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EditGroupMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: EditGroupMessageResponse.$_createMessage)
    ..aOM<GroupMessage>(1, _omitFieldNames ? '' : 'message',
        subBuilder: GroupMessage.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditGroupMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EditGroupMessageResponse copyWith(
          void Function(EditGroupMessageResponse) updates) =>
      super.copyWith((message) => updates(message as EditGroupMessageResponse))
          as EditGroupMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use EditGroupMessageResponse() / EditGroupMessageResponse.new instead')
  static EditGroupMessageResponse create() => EditGroupMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() => EditGroupMessageResponse._();
  @$core.override
  EditGroupMessageResponse createEmptyInstance() =>
      EditGroupMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static EditGroupMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EditGroupMessageResponse>(
          EditGroupMessageResponse.$_createMessage);
  static EditGroupMessageResponse? _defaultInstance;

  @$pb.TagNumber(1)
  GroupMessage get message => $_getN(0);
  @$pb.TagNumber(1)
  set message(GroupMessage value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessage() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessage() => $_clearField(1);
  @$pb.TagNumber(1)
  GroupMessage ensureMessage() => $_ensure(0);
}

class UnsendGroupMessageRequest extends $pb.GeneratedMessage {
  factory UnsendGroupMessageRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? messageId,
  }) {
    final result = UnsendGroupMessageRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (messageId != null) result.messageId = messageId;
    return result;
  }

  UnsendGroupMessageRequest._();

  factory UnsendGroupMessageRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsendGroupMessageRequest()..mergeFromBuffer(data, registry);
  factory UnsendGroupMessageRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsendGroupMessageRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnsendGroupMessageRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UnsendGroupMessageRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'messageId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsendGroupMessageRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsendGroupMessageRequest copyWith(
          void Function(UnsendGroupMessageRequest) updates) =>
      super.copyWith((message) => updates(message as UnsendGroupMessageRequest))
          as UnsendGroupMessageRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UnsendGroupMessageRequest() / UnsendGroupMessageRequest.new instead')
  static UnsendGroupMessageRequest create() => UnsendGroupMessageRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      UnsendGroupMessageRequest._();
  @$core.override
  UnsendGroupMessageRequest createEmptyInstance() =>
      UnsendGroupMessageRequest._();
  @$core.pragma('dart2js:noInline')
  static UnsendGroupMessageRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UnsendGroupMessageRequest>(
          UnsendGroupMessageRequest.$_createMessage);
  static UnsendGroupMessageRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get messageId => $_getSZ(2);
  @$pb.TagNumber(3)
  set messageId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMessageId() => $_has(2);
  @$pb.TagNumber(3)
  void clearMessageId() => $_clearField(3);
}

class UnsendGroupMessageResponse extends $pb.GeneratedMessage {
  factory UnsendGroupMessageResponse({
    GroupMessage? message,
  }) {
    final result = UnsendGroupMessageResponse._();
    if (message != null) result.message = message;
    return result;
  }

  UnsendGroupMessageResponse._();

  factory UnsendGroupMessageResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsendGroupMessageResponse()..mergeFromBuffer(data, registry);
  factory UnsendGroupMessageResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnsendGroupMessageResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnsendGroupMessageResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: UnsendGroupMessageResponse.$_createMessage)
    ..aOM<GroupMessage>(1, _omitFieldNames ? '' : 'message',
        subBuilder: GroupMessage.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsendGroupMessageResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnsendGroupMessageResponse copyWith(
          void Function(UnsendGroupMessageResponse) updates) =>
      super.copyWith(
              (message) => updates(message as UnsendGroupMessageResponse))
          as UnsendGroupMessageResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UnsendGroupMessageResponse() / UnsendGroupMessageResponse.new instead')
  static UnsendGroupMessageResponse create() => UnsendGroupMessageResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      UnsendGroupMessageResponse._();
  @$core.override
  UnsendGroupMessageResponse createEmptyInstance() =>
      UnsendGroupMessageResponse._();
  @$core.pragma('dart2js:noInline')
  static UnsendGroupMessageResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UnsendGroupMessageResponse>(
          UnsendGroupMessageResponse.$_createMessage);
  static UnsendGroupMessageResponse? _defaultInstance;

  @$pb.TagNumber(1)
  GroupMessage get message => $_getN(0);
  @$pb.TagNumber(1)
  set message(GroupMessage value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMessage() => $_has(0);
  @$pb.TagNumber(1)
  void clearMessage() => $_clearField(1);
  @$pb.TagNumber(1)
  GroupMessage ensureMessage() => $_ensure(0);
}

class CommitGroupRequest extends $pb.GeneratedMessage {
  factory CommitGroupRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    GroupMlsChange? change,
    $core.Iterable<$core.String>? removedDeviceIds,
  }) {
    final result = CommitGroupRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (change != null) result.change = change;
    if (removedDeviceIds != null)
      result.removedDeviceIds.addAll(removedDeviceIds);
    return result;
  }

  CommitGroupRequest._();

  factory CommitGroupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitGroupRequest()..mergeFromBuffer(data, registry);
  factory CommitGroupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitGroupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommitGroupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CommitGroupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<GroupMlsChange>(5, _omitFieldNames ? '' : 'change',
        subBuilder: GroupMlsChange.$_createMessage)
    ..pPS(6, _omitFieldNames ? '' : 'removedDeviceIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitGroupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitGroupRequest copyWith(void Function(CommitGroupRequest) updates) =>
      super.copyWith((message) => updates(message as CommitGroupRequest))
          as CommitGroupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CommitGroupRequest() / CommitGroupRequest.new instead')
  static CommitGroupRequest create() => CommitGroupRequest._();
  static $pb.GeneratedMessage $_createMessage() => CommitGroupRequest._();
  @$core.override
  CommitGroupRequest createEmptyInstance() => CommitGroupRequest._();
  @$core.pragma('dart2js:noInline')
  static CommitGroupRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommitGroupRequest>(
          CommitGroupRequest.$_createMessage);
  static CommitGroupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// The pair the commit is built on (the current pair).
  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsGeneration() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mlsEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsEpoch() => $_clearField(4);

  @$pb.TagNumber(5)
  GroupMlsChange get change => $_getN(4);
  @$pb.TagNumber(5)
  set change(GroupMlsChange value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasChange() => $_has(4);
  @$pb.TagNumber(5)
  void clearChange() => $_clearField(5);
  @$pb.TagNumber(5)
  GroupMlsChange ensureChange() => $_ensure(4);

  /// Devices this commit removes. Pending removals named here are cleared.
  @$pb.TagNumber(6)
  $pb.PbList<$core.String> get removedDeviceIds => $_getList(5);
}

class CommitGroupResponse extends $pb.GeneratedMessage {
  factory CommitGroupResponse({
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
  }) {
    final result = CommitGroupResponse._();
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    return result;
  }

  CommitGroupResponse._();

  factory CommitGroupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitGroupResponse()..mergeFromBuffer(data, registry);
  factory CommitGroupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CommitGroupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CommitGroupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: CommitGroupResponse.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitGroupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CommitGroupResponse copyWith(void Function(CommitGroupResponse) updates) =>
      super.copyWith((message) => updates(message as CommitGroupResponse))
          as CommitGroupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use CommitGroupResponse() / CommitGroupResponse.new instead')
  static CommitGroupResponse create() => CommitGroupResponse._();
  static $pb.GeneratedMessage $_createMessage() => CommitGroupResponse._();
  @$core.override
  CommitGroupResponse createEmptyInstance() => CommitGroupResponse._();
  @$core.pragma('dart2js:noInline')
  static CommitGroupResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CommitGroupResponse>(
          CommitGroupResponse.$_createMessage);
  static CommitGroupResponse? _defaultInstance;

  /// The new current pair (or, for a replay, the current pair then).
  @$pb.TagNumber(1)
  $fixnum.Int64 get mlsGeneration => $_getI64(0);
  @$pb.TagNumber(1)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMlsGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearMlsGeneration() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get mlsEpoch => $_getI64(1);
  @$pb.TagNumber(2)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMlsEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearMlsEpoch() => $_clearField(2);
}

/// One stored group commit. Apply in the order returned.
class GroupCommit extends $pb.GeneratedMessage {
  factory GroupCommit({
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? commit,
    $core.String? senderId,
    $0.Timestamp? createdAt,
    $core.String? senderDeviceId,
  }) {
    final result = GroupCommit._();
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (commit != null) result.commit = commit;
    if (senderId != null) result.senderId = senderId;
    if (createdAt != null) result.createdAt = createdAt;
    if (senderDeviceId != null) result.senderDeviceId = senderDeviceId;
    return result;
  }

  GroupCommit._();

  factory GroupCommit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupCommit()..mergeFromBuffer(data, registry);
  factory GroupCommit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupCommit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupCommit',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GroupCommit.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        3, _omitFieldNames ? '' : 'commit', $pb.PbFieldType.OY)
    ..aOS(4, _omitFieldNames ? '' : 'senderId')
    ..aOM<$0.Timestamp>(5, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..aOS(6, _omitFieldNames ? '' : 'senderDeviceId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupCommit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupCommit copyWith(void Function(GroupCommit) updates) =>
      super.copyWith((message) => updates(message as GroupCommit))
          as GroupCommit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupCommit() / GroupCommit.new instead')
  static GroupCommit create() => GroupCommit._();
  static $pb.GeneratedMessage $_createMessage() => GroupCommit._();
  @$core.override
  GroupCommit createEmptyInstance() => GroupCommit._();
  @$core.pragma('dart2js:noInline')
  static GroupCommit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupCommit>(
          GroupCommit.$_createMessage);
  static GroupCommit? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get mlsGeneration => $_getI64(0);
  @$pb.TagNumber(1)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMlsGeneration() => $_has(0);
  @$pb.TagNumber(1)
  void clearMlsGeneration() => $_clearField(1);

  /// The epoch the commit was built on; applying it moves the group to mls_epoch + 1.
  @$pb.TagNumber(2)
  $fixnum.Int64 get mlsEpoch => $_getI64(1);
  @$pb.TagNumber(2)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMlsEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearMlsEpoch() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.List<$core.int> get commit => $_getN(2);
  @$pb.TagNumber(3)
  set commit($core.List<$core.int> value) => $_setBytes(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCommit() => $_has(2);
  @$pb.TagNumber(3)
  void clearCommit() => $_clearField(3);

  /// "" for a sender who deleted the account.
  @$pb.TagNumber(4)
  $core.String get senderId => $_getSZ(3);
  @$pb.TagNumber(4)
  set senderId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSenderId() => $_has(3);
  @$pb.TagNumber(4)
  void clearSenderId() => $_clearField(4);

  @$pb.TagNumber(5)
  $0.Timestamp get createdAt => $_getN(4);
  @$pb.TagNumber(5)
  set createdAt($0.Timestamp value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasCreatedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearCreatedAt() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.Timestamp ensureCreatedAt() => $_ensure(4);

  /// The sender's encryption device that built the commit (GroupMlsChange.sender_device_id, checked against the sender's
  /// registered devices), so a commit that cannot be applied names the device it came from. "" for a commit stored before
  /// this field existed and for a sender who deleted the account.
  @$pb.TagNumber(6)
  $core.String get senderDeviceId => $_getSZ(5);
  @$pb.TagNumber(6)
  set senderDeviceId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSenderDeviceId() => $_has(5);
  @$pb.TagNumber(6)
  void clearSenderDeviceId() => $_clearField(6);
}

class ListGroupCommitsRequest extends $pb.GeneratedMessage {
  factory ListGroupCommitsRequest({
    $core.String? groupId,
    $fixnum.Int64? afterGeneration,
    $fixnum.Int64? afterEpoch,
  }) {
    final result = ListGroupCommitsRequest._();
    if (groupId != null) result.groupId = groupId;
    if (afterGeneration != null) result.afterGeneration = afterGeneration;
    if (afterEpoch != null) result.afterEpoch = afterEpoch;
    return result;
  }

  ListGroupCommitsRequest._();

  factory ListGroupCommitsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupCommitsRequest()..mergeFromBuffer(data, registry);
  factory ListGroupCommitsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupCommitsRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupCommitsRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupCommitsRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'groupId')
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'afterGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'afterEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupCommitsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupCommitsRequest copyWith(
          void Function(ListGroupCommitsRequest) updates) =>
      super.copyWith((message) => updates(message as ListGroupCommitsRequest))
          as ListGroupCommitsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupCommitsRequest() / ListGroupCommitsRequest.new instead')
  static ListGroupCommitsRequest create() => ListGroupCommitsRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupCommitsRequest._();
  @$core.override
  ListGroupCommitsRequest createEmptyInstance() => ListGroupCommitsRequest._();
  @$core.pragma('dart2js:noInline')
  static ListGroupCommitsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupCommitsRequest>(
          ListGroupCommitsRequest.$_createMessage);
  static ListGroupCommitsRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get groupId => $_getSZ(0);
  @$pb.TagNumber(1)
  set groupId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasGroupId() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroupId() => $_clearField(1);

  /// Commits built on a pair after this one.
  @$pb.TagNumber(2)
  $fixnum.Int64 get afterGeneration => $_getI64(1);
  @$pb.TagNumber(2)
  set afterGeneration($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAfterGeneration() => $_has(1);
  @$pb.TagNumber(2)
  void clearAfterGeneration() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get afterEpoch => $_getI64(2);
  @$pb.TagNumber(3)
  set afterEpoch($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAfterEpoch() => $_has(2);
  @$pb.TagNumber(3)
  void clearAfterEpoch() => $_clearField(3);
}

class ListGroupCommitsResponse extends $pb.GeneratedMessage {
  factory ListGroupCommitsResponse({
    $core.Iterable<GroupCommit>? commits,
    $core.bool? hasMore,
  }) {
    final result = ListGroupCommitsResponse._();
    if (commits != null) result.commits.addAll(commits);
    if (hasMore != null) result.hasMore = hasMore;
    return result;
  }

  ListGroupCommitsResponse._();

  factory ListGroupCommitsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupCommitsResponse()..mergeFromBuffer(data, registry);
  factory ListGroupCommitsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupCommitsResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupCommitsResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupCommitsResponse.$_createMessage)
    ..pPM<GroupCommit>(1, _omitFieldNames ? '' : 'commits',
        subBuilder: GroupCommit.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'hasMore')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupCommitsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupCommitsResponse copyWith(
          void Function(ListGroupCommitsResponse) updates) =>
      super.copyWith((message) => updates(message as ListGroupCommitsResponse))
          as ListGroupCommitsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupCommitsResponse() / ListGroupCommitsResponse.new instead')
  static ListGroupCommitsResponse create() => ListGroupCommitsResponse._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupCommitsResponse._();
  @$core.override
  ListGroupCommitsResponse createEmptyInstance() =>
      ListGroupCommitsResponse._();
  @$core.pragma('dart2js:noInline')
  static ListGroupCommitsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupCommitsResponse>(
          ListGroupCommitsResponse.$_createMessage);
  static ListGroupCommitsResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<GroupCommit> get commits => $_getList(0);

  /// True when more commits follow the last one returned.
  @$pb.TagNumber(2)
  $core.bool get hasMore => $_getBF(1);
  @$pb.TagNumber(2)
  set hasMore($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHasMore() => $_has(1);
  @$pb.TagNumber(2)
  void clearHasMore() => $_clearField(2);
}

class GroupWelcome extends $pb.GeneratedMessage {
  factory GroupWelcome({
    $core.String? id,
    $core.String? groupId,
    $fixnum.Int64? mlsGeneration,
    $fixnum.Int64? mlsEpoch,
    $core.List<$core.int>? welcome,
    $0.Timestamp? createdAt,
  }) {
    final result = GroupWelcome._();
    if (id != null) result.id = id;
    if (groupId != null) result.groupId = groupId;
    if (mlsGeneration != null) result.mlsGeneration = mlsGeneration;
    if (mlsEpoch != null) result.mlsEpoch = mlsEpoch;
    if (welcome != null) result.welcome = welcome;
    if (createdAt != null) result.createdAt = createdAt;
    return result;
  }

  GroupWelcome._();

  factory GroupWelcome.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupWelcome()..mergeFromBuffer(data, registry);
  factory GroupWelcome.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GroupWelcome()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GroupWelcome',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: GroupWelcome.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'mlsGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'mlsEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$core.List<$core.int>>(
        5, _omitFieldNames ? '' : 'welcome', $pb.PbFieldType.OY)
    ..aOM<$0.Timestamp>(6, _omitFieldNames ? '' : 'createdAt',
        subBuilder: $0.Timestamp.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupWelcome clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GroupWelcome copyWith(void Function(GroupWelcome) updates) =>
      super.copyWith((message) => updates(message as GroupWelcome))
          as GroupWelcome;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GroupWelcome() / GroupWelcome.new instead')
  static GroupWelcome create() => GroupWelcome._();
  static $pb.GeneratedMessage $_createMessage() => GroupWelcome._();
  @$core.override
  GroupWelcome createEmptyInstance() => GroupWelcome._();
  @$core.pragma('dart2js:noInline')
  static GroupWelcome getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GroupWelcome>(
          GroupWelcome.$_createMessage);
  static GroupWelcome? _defaultInstance;

  /// 32 lower-case hex; acknowledge with AckGroupWelcomes.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// The pair the commit was built on: the device joins at (mls_generation, mls_epoch + 1).
  @$pb.TagNumber(3)
  $fixnum.Int64 get mlsGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set mlsGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMlsGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearMlsGeneration() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mlsEpoch => $_getI64(3);
  @$pb.TagNumber(4)
  set mlsEpoch($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMlsEpoch() => $_has(3);
  @$pb.TagNumber(4)
  void clearMlsEpoch() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.List<$core.int> get welcome => $_getN(4);
  @$pb.TagNumber(5)
  set welcome($core.List<$core.int> value) => $_setBytes(4, value);
  @$pb.TagNumber(5)
  $core.bool hasWelcome() => $_has(4);
  @$pb.TagNumber(5)
  void clearWelcome() => $_clearField(5);

  @$pb.TagNumber(6)
  $0.Timestamp get createdAt => $_getN(5);
  @$pb.TagNumber(6)
  set createdAt($0.Timestamp value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasCreatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearCreatedAt() => $_clearField(6);
  @$pb.TagNumber(6)
  $0.Timestamp ensureCreatedAt() => $_ensure(5);
}

class ListGroupWelcomesRequest extends $pb.GeneratedMessage {
  factory ListGroupWelcomesRequest({
    $core.String? deviceId,
  }) {
    final result = ListGroupWelcomesRequest._();
    if (deviceId != null) result.deviceId = deviceId;
    return result;
  }

  ListGroupWelcomesRequest._();

  factory ListGroupWelcomesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupWelcomesRequest()..mergeFromBuffer(data, registry);
  factory ListGroupWelcomesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupWelcomesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupWelcomesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupWelcomesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'deviceId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupWelcomesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupWelcomesRequest copyWith(
          void Function(ListGroupWelcomesRequest) updates) =>
      super.copyWith((message) => updates(message as ListGroupWelcomesRequest))
          as ListGroupWelcomesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupWelcomesRequest() / ListGroupWelcomesRequest.new instead')
  static ListGroupWelcomesRequest create() => ListGroupWelcomesRequest._();
  static $pb.GeneratedMessage $_createMessage() => ListGroupWelcomesRequest._();
  @$core.override
  ListGroupWelcomesRequest createEmptyInstance() =>
      ListGroupWelcomesRequest._();
  @$core.pragma('dart2js:noInline')
  static ListGroupWelcomesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupWelcomesRequest>(
          ListGroupWelcomesRequest.$_createMessage);
  static ListGroupWelcomesRequest? _defaultInstance;

  /// One of the caller's registered encryption devices.
  @$pb.TagNumber(1)
  $core.String get deviceId => $_getSZ(0);
  @$pb.TagNumber(1)
  set deviceId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDeviceId() => $_has(0);
  @$pb.TagNumber(1)
  void clearDeviceId() => $_clearField(1);
}

class ListGroupWelcomesResponse extends $pb.GeneratedMessage {
  factory ListGroupWelcomesResponse({
    $core.Iterable<GroupWelcome>? welcomes,
  }) {
    final result = ListGroupWelcomesResponse._();
    if (welcomes != null) result.welcomes.addAll(welcomes);
    return result;
  }

  ListGroupWelcomesResponse._();

  factory ListGroupWelcomesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupWelcomesResponse()..mergeFromBuffer(data, registry);
  factory ListGroupWelcomesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListGroupWelcomesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGroupWelcomesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ListGroupWelcomesResponse.$_createMessage)
    ..pPM<GroupWelcome>(1, _omitFieldNames ? '' : 'welcomes',
        subBuilder: GroupWelcome.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupWelcomesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGroupWelcomesResponse copyWith(
          void Function(ListGroupWelcomesResponse) updates) =>
      super.copyWith((message) => updates(message as ListGroupWelcomesResponse))
          as ListGroupWelcomesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListGroupWelcomesResponse() / ListGroupWelcomesResponse.new instead')
  static ListGroupWelcomesResponse create() => ListGroupWelcomesResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ListGroupWelcomesResponse._();
  @$core.override
  ListGroupWelcomesResponse createEmptyInstance() =>
      ListGroupWelcomesResponse._();
  @$core.pragma('dart2js:noInline')
  static ListGroupWelcomesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGroupWelcomesResponse>(
          ListGroupWelcomesResponse.$_createMessage);
  static ListGroupWelcomesResponse? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<GroupWelcome> get welcomes => $_getList(0);
}

class AckGroupWelcomesRequest extends $pb.GeneratedMessage {
  factory AckGroupWelcomesRequest({
    $core.String? idempotencyKey,
    $core.String? deviceId,
    $core.Iterable<$core.String>? ids,
  }) {
    final result = AckGroupWelcomesRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (deviceId != null) result.deviceId = deviceId;
    if (ids != null) result.ids.addAll(ids);
    return result;
  }

  AckGroupWelcomesRequest._();

  factory AckGroupWelcomesRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckGroupWelcomesRequest()..mergeFromBuffer(data, registry);
  factory AckGroupWelcomesRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckGroupWelcomesRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AckGroupWelcomesRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AckGroupWelcomesRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'deviceId')
    ..pPS(3, _omitFieldNames ? '' : 'ids')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckGroupWelcomesRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckGroupWelcomesRequest copyWith(
          void Function(AckGroupWelcomesRequest) updates) =>
      super.copyWith((message) => updates(message as AckGroupWelcomesRequest))
          as AckGroupWelcomesRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AckGroupWelcomesRequest() / AckGroupWelcomesRequest.new instead')
  static AckGroupWelcomesRequest create() => AckGroupWelcomesRequest._();
  static $pb.GeneratedMessage $_createMessage() => AckGroupWelcomesRequest._();
  @$core.override
  AckGroupWelcomesRequest createEmptyInstance() => AckGroupWelcomesRequest._();
  @$core.pragma('dart2js:noInline')
  static AckGroupWelcomesRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AckGroupWelcomesRequest>(
          AckGroupWelcomesRequest.$_createMessage);
  static AckGroupWelcomesRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  /// 1-50 welcome ids.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get ids => $_getList(2);
}

class AckGroupWelcomesResponse extends $pb.GeneratedMessage {
  factory AckGroupWelcomesResponse() => AckGroupWelcomesResponse._();

  AckGroupWelcomesResponse._();

  factory AckGroupWelcomesResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckGroupWelcomesResponse()..mergeFromBuffer(data, registry);
  factory AckGroupWelcomesResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AckGroupWelcomesResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AckGroupWelcomesResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: AckGroupWelcomesResponse.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckGroupWelcomesResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AckGroupWelcomesResponse copyWith(
          void Function(AckGroupWelcomesResponse) updates) =>
      super.copyWith((message) => updates(message as AckGroupWelcomesResponse))
          as AckGroupWelcomesResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use AckGroupWelcomesResponse() / AckGroupWelcomesResponse.new instead')
  static AckGroupWelcomesResponse create() => AckGroupWelcomesResponse._();
  static $pb.GeneratedMessage $_createMessage() => AckGroupWelcomesResponse._();
  @$core.override
  AckGroupWelcomesResponse createEmptyInstance() =>
      AckGroupWelcomesResponse._();
  @$core.pragma('dart2js:noInline')
  static AckGroupWelcomesResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AckGroupWelcomesResponse>(
          AckGroupWelcomesResponse.$_createMessage);
  static AckGroupWelcomesResponse? _defaultInstance;
}

class RejoinGroupRequest extends $pb.GeneratedMessage {
  factory RejoinGroupRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $core.String? deviceId,
    $fixnum.Int64? badCommitGeneration,
    $fixnum.Int64? badCommitEpoch,
  }) {
    final result = RejoinGroupRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (deviceId != null) result.deviceId = deviceId;
    if (badCommitGeneration != null)
      result.badCommitGeneration = badCommitGeneration;
    if (badCommitEpoch != null) result.badCommitEpoch = badCommitEpoch;
    return result;
  }

  RejoinGroupRequest._();

  factory RejoinGroupRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RejoinGroupRequest()..mergeFromBuffer(data, registry);
  factory RejoinGroupRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RejoinGroupRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RejoinGroupRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RejoinGroupRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..aOS(3, _omitFieldNames ? '' : 'deviceId')
    ..a<$fixnum.Int64>(
        4, _omitFieldNames ? '' : 'badCommitGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(
        5, _omitFieldNames ? '' : 'badCommitEpoch', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RejoinGroupRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RejoinGroupRequest copyWith(void Function(RejoinGroupRequest) updates) =>
      super.copyWith((message) => updates(message as RejoinGroupRequest))
          as RejoinGroupRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RejoinGroupRequest() / RejoinGroupRequest.new instead')
  static RejoinGroupRequest create() => RejoinGroupRequest._();
  static $pb.GeneratedMessage $_createMessage() => RejoinGroupRequest._();
  @$core.override
  RejoinGroupRequest createEmptyInstance() => RejoinGroupRequest._();
  @$core.pragma('dart2js:noInline')
  static RejoinGroupRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RejoinGroupRequest>(
          RejoinGroupRequest.$_createMessage);
  static RejoinGroupRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// One of the caller's registered devices.
  @$pb.TagNumber(3)
  $core.String get deviceId => $_getSZ(2);
  @$pb.TagNumber(3)
  set deviceId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDeviceId() => $_has(2);
  @$pb.TagNumber(3)
  void clearDeviceId() => $_clearField(3);

  /// Set (generation >= 1) when the device asks because it cannot apply a stored commit: the pair of that commit
  /// (GroupCommit.mls_generation, mls_epoch). The server logs it with the device that sent the commit; it changes nothing
  /// else. A pair after the group's current one is VALIDATION "bad_commit_epoch".
  @$pb.TagNumber(4)
  $fixnum.Int64 get badCommitGeneration => $_getI64(3);
  @$pb.TagNumber(4)
  set badCommitGeneration($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBadCommitGeneration() => $_has(3);
  @$pb.TagNumber(4)
  void clearBadCommitGeneration() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get badCommitEpoch => $_getI64(4);
  @$pb.TagNumber(5)
  set badCommitEpoch($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasBadCommitEpoch() => $_has(4);
  @$pb.TagNumber(5)
  void clearBadCommitEpoch() => $_clearField(5);
}

class RejoinGroupResponse extends $pb.GeneratedMessage {
  factory RejoinGroupResponse({
    Group? group,
  }) {
    final result = RejoinGroupResponse._();
    if (group != null) result.group = group;
    return result;
  }

  RejoinGroupResponse._();

  factory RejoinGroupResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RejoinGroupResponse()..mergeFromBuffer(data, registry);
  factory RejoinGroupResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RejoinGroupResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RejoinGroupResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: RejoinGroupResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RejoinGroupResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RejoinGroupResponse copyWith(void Function(RejoinGroupResponse) updates) =>
      super.copyWith((message) => updates(message as RejoinGroupResponse))
          as RejoinGroupResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RejoinGroupResponse() / RejoinGroupResponse.new instead')
  static RejoinGroupResponse create() => RejoinGroupResponse._();
  static $pb.GeneratedMessage $_createMessage() => RejoinGroupResponse._();
  @$core.override
  RejoinGroupResponse createEmptyInstance() => RejoinGroupResponse._();
  @$core.pragma('dart2js:noInline')
  static RejoinGroupResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RejoinGroupResponse>(
          RejoinGroupResponse.$_createMessage);
  static RejoinGroupResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class ResetGroupEncryptionRequest extends $pb.GeneratedMessage {
  factory ResetGroupEncryptionRequest({
    $core.String? idempotencyKey,
    $core.String? groupId,
    $fixnum.Int64? expectedGeneration,
    GroupMlsChange? change,
  }) {
    final result = ResetGroupEncryptionRequest._();
    if (idempotencyKey != null) result.idempotencyKey = idempotencyKey;
    if (groupId != null) result.groupId = groupId;
    if (expectedGeneration != null)
      result.expectedGeneration = expectedGeneration;
    if (change != null) result.change = change;
    return result;
  }

  ResetGroupEncryptionRequest._();

  factory ResetGroupEncryptionRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetGroupEncryptionRequest()..mergeFromBuffer(data, registry);
  factory ResetGroupEncryptionRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetGroupEncryptionRequest()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResetGroupEncryptionRequest',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ResetGroupEncryptionRequest.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'idempotencyKey')
    ..aOS(2, _omitFieldNames ? '' : 'groupId')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'expectedGeneration', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<GroupMlsChange>(4, _omitFieldNames ? '' : 'change',
        subBuilder: GroupMlsChange.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetGroupEncryptionRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetGroupEncryptionRequest copyWith(
          void Function(ResetGroupEncryptionRequest) updates) =>
      super.copyWith(
              (message) => updates(message as ResetGroupEncryptionRequest))
          as ResetGroupEncryptionRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResetGroupEncryptionRequest() / ResetGroupEncryptionRequest.new instead')
  static ResetGroupEncryptionRequest create() =>
      ResetGroupEncryptionRequest._();
  static $pb.GeneratedMessage $_createMessage() =>
      ResetGroupEncryptionRequest._();
  @$core.override
  ResetGroupEncryptionRequest createEmptyInstance() =>
      ResetGroupEncryptionRequest._();
  @$core.pragma('dart2js:noInline')
  static ResetGroupEncryptionRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResetGroupEncryptionRequest>(
          ResetGroupEncryptionRequest.$_createMessage);
  static ResetGroupEncryptionRequest? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get idempotencyKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set idempotencyKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIdempotencyKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearIdempotencyKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get groupId => $_getSZ(1);
  @$pb.TagNumber(2)
  set groupId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGroupId() => $_has(1);
  @$pb.TagNumber(2)
  void clearGroupId() => $_clearField(2);

  /// The generation being replaced (Group.mls_generation). Another admin's reset that got there first makes this
  /// STALE_EPOCH with the new pair, so two resets of one generation never make two.
  @$pb.TagNumber(3)
  $fixnum.Int64 get expectedGeneration => $_getI64(2);
  @$pb.TagNumber(3)
  set expectedGeneration($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasExpectedGeneration() => $_has(2);
  @$pb.TagNumber(3)
  void clearExpectedGeneration() => $_clearField(3);

  /// The commit that adds the members' devices to the new MLS group the caller's device created (epoch 0, a fresh MLS
  /// group id), and its welcome.
  @$pb.TagNumber(4)
  GroupMlsChange get change => $_getN(3);
  @$pb.TagNumber(4)
  set change(GroupMlsChange value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasChange() => $_has(3);
  @$pb.TagNumber(4)
  void clearChange() => $_clearField(4);
  @$pb.TagNumber(4)
  GroupMlsChange ensureChange() => $_ensure(3);
}

class ResetGroupEncryptionResponse extends $pb.GeneratedMessage {
  factory ResetGroupEncryptionResponse({
    Group? group,
  }) {
    final result = ResetGroupEncryptionResponse._();
    if (group != null) result.group = group;
    return result;
  }

  ResetGroupEncryptionResponse._();

  factory ResetGroupEncryptionResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetGroupEncryptionResponse()..mergeFromBuffer(data, registry);
  factory ResetGroupEncryptionResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResetGroupEncryptionResponse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResetGroupEncryptionResponse',
      package: const $pb.PackageName(
          _omitMessageNames ? '' : 'dzeroth.messaging.v1'),
      createEmptyInstance: ResetGroupEncryptionResponse.$_createMessage)
    ..aOM<Group>(1, _omitFieldNames ? '' : 'group',
        subBuilder: Group.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetGroupEncryptionResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResetGroupEncryptionResponse copyWith(
          void Function(ResetGroupEncryptionResponse) updates) =>
      super.copyWith(
              (message) => updates(message as ResetGroupEncryptionResponse))
          as ResetGroupEncryptionResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ResetGroupEncryptionResponse() / ResetGroupEncryptionResponse.new instead')
  static ResetGroupEncryptionResponse create() =>
      ResetGroupEncryptionResponse._();
  static $pb.GeneratedMessage $_createMessage() =>
      ResetGroupEncryptionResponse._();
  @$core.override
  ResetGroupEncryptionResponse createEmptyInstance() =>
      ResetGroupEncryptionResponse._();
  @$core.pragma('dart2js:noInline')
  static ResetGroupEncryptionResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ResetGroupEncryptionResponse>(
          ResetGroupEncryptionResponse.$_createMessage);
  static ResetGroupEncryptionResponse? _defaultInstance;

  @$pb.TagNumber(1)
  Group get group => $_getN(0);
  @$pb.TagNumber(1)
  set group(Group value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGroup() => $_has(0);
  @$pb.TagNumber(1)
  void clearGroup() => $_clearField(1);
  @$pb.TagNumber(1)
  Group ensureGroup() => $_ensure(0);
}

class MessagingServiceApi {
  final $pb.RpcClient _client;

  MessagingServiceApi(this._client);

  /// Send a text message, opening the conversation if needed. Target: recipient_user_id (opens or continues the 1:1
  /// conversation with that user; self => VALIDATION "recipient_user_id"; [A-Za-z0-9-]{1,128}) or conversation_id (an
  /// existing conversation the caller is a participant of, else NOT_FOUND).
  /// text: the post grammar (NFC, <= 280 code points, <= 10 lines; testdata fixtures), validated before any read
  /// (VALIDATION "text").
  /// Flag: per caller AND per recipient. Caller off => FEATURE_DISABLED; recipient off => CANNOT_MESSAGE.
  /// The caller needs a verified email (FAILED_PRECONDITION EMAIL_NOT_VERIFIED, before any lookup), as for posts.
  /// Refusals, all CANNOT_MESSAGE with identical bytes: either side blocks the other (the caller's graph
  /// snapshot, cached 60 s, and the recipient's graph read inside the send transaction, so the recipient's Block applies
  /// at once on every instance),
  /// the recipient is not ACTIVE or has messaging off, the conversation is gone (the peer deleted the account).
  /// Routing: a new conversation is ACCEPTED when the two follow each other, else REQUEST (the recipient's entry goes
  /// to REQUESTS). While REQUEST, the requester may send MESSAGES_REQUEST_MAX_UNANSWERED (3) messages, then
  /// LIMIT_REACHED "request_unanswered"; a message from the recipient of the request accepts it (as on X). The
  /// recipient muted the caller => delivered silently (no unread increment, no push).
  /// Idempotency (the bend of rules 1 and 4): the message id is the first 32 hex characters
  /// of SHA-256(sender auth uid || "|SendMessage|" || idempotency_key) (ASCII, lower-case hex), and Created in the send
  /// transaction, so a retry returns the stored message and writes nothing; the same key with a different body =>
  /// VALIDATION "idempotency_key". Idempotency keys must carry at least 128 random bits. Clients dedupe by message id.
  /// Caps: RATE_LIMIT_MESSAGES_SEND_PER_MIN 20/min/uid per instance (120/min at 6 instances);
  /// MESSAGES_SENDS_PER_DAY 300 (50 for new accounts) per instance (<= 1800/day at 6) => RATE_LIMITED metadata["limit"]
  /// = "messages_daily"; QUOTA_DM_NEW_CONVERSATIONS_PER_DAY 20 new conversations per IST day (5 for new accounts),
  /// exact (quotas/{uid}.dmNew, in the transaction, the one persisted daily counter left besides reports) => LIMIT_REACHED "dm_new_daily"; MESSAGES_REQUEST_MAX_UNANSWERED 3,
  /// exact (conversations.requestCount, in the transaction).
  /// Push: after the commit one `message` event through notifications.Emitter (one Pub/Sub publish, 0 Firestore on
  /// this path), only when the recipient's side is accepted and not silent; a request never pushes. The push is
  /// generic ("New message") and carries only the conversation id (NOTIFICATION_TYPE_MESSAGE).
  /// A refused send writes nothing.
  /// Sharing a post (shared_post_id set): every rule above applies unchanged (blocks, DM policy, requests, caps, push).
  /// In addition, before the send transaction and after the recipient checks:
  /// - Flag FEATURE_DM_POST_SHARE (wire name "dm_post_share"): on for the caller (else FAILED_PRECONDITION +
  ///   FEATURE_DISABLED, metadata["feature"] = "dm_post_share", before any lookup); FEATURE_POSTS must be on.
  /// - shared_post_id: 19 digits (else VALIDATION "shared_post_id", before any lookup). A REPOST id shares its original;
  ///   the stored and returned id is the original's.
  /// - The post must be visible to the caller by the GetPost rules (missing, deleted, hidden, suspended or deleting
  ///   author, an author who blocks the caller, a QUOTE or REPOST whose embedded author blocks the caller), and by the
  ///   card's rule: no block in either direction, so a caller who blocked the author (or a QUOTE's embedded author) may
  ///   not send it either. Every case => NOT_FOUND "post not found", byte-identical to GetPost, writing nothing.
  /// - Protected authors: a post by a protected account may be sent only by that account (the RepostPost rule); any
  ///   other caller who can see it => FAILED_PRECONDITION + PROTECTED_ACCOUNT, writing nothing.
  /// - The client sends a text even without a caption: the canonical post URL (so a client that predates the card shows a
  ///   link that opens through GetPost). A client that renders shared_post hides a text equal to that URL.
  /// - Idempotency: shared_post_id is part of the request body, so the same key with a different post => VALIDATION
  ///   "idempotency_key", like a different text.
  /// - The message document stores the post id only, never a copy of the post: Message.shared_post is decided for each
  ///   reader at read time (ListMessages). The inbox preview never carries post text (MessagePreview.shared_post).
  /// - After the commit (never for a replay or a refusal, and never inside the send transaction, so a hot post cannot
  ///   abort a DM) the share is recorded once per (caller, post) for Post.share_count when FEATURE_SHARE_COUNT is not
  ///   globally off and the caller is not the post's author: best effort, a failure is logged and never fails the send.
  /// Worst case added by a share: the post visibility check (cache-first: the post, its author's status, the caller's
  /// graph already read, the protected set; 0-3 reads), then on a first share by this caller of this post 1 read
  /// (postShares marker) + 2 writes (marker Create, posts.shareCount Increment); 1 read and 0 writes otherwise.
  /// Encrypted messages (file comment, "End-to-end encryption"). A request with any of ciphertext, report_commitment,
  /// mls_generation, mls_epoch or mls_init set is an encrypted request:
  /// - Validation of the FORMAT of the encrypted fields, before any lookup: text and shared_post_id must be empty
  ///   (VALIDATION "text" / "shared_post_id"; the text and any shared post id travel inside the ciphertext as
  ///   MessageContent); ciphertext 1-8192 bytes (VALIDATION "ciphertext"); report_commitment exactly 32 bytes
  ///   (VALIDATION "report_commitment"); mls_generation and mls_epoch 1 to 2^63 - 1, and exactly (1, 1) with mls_init
  ///   (VALIDATION "mls_generation" / "mls_epoch"); with mls_init the MlsInit format rules (VALIDATION "commit",
  ///   "welcome" or "welcome_device_ids").
  /// - Order of answers: every existing refusal (verified email, NOT_FOUND, CANNOT_MESSAGE for gone, blocks, policy or
  ///   flag, LIMIT_REACHED, rate limits) keeps its order and bytes and comes first. Then, in this order and before any
  ///   write: the welcome-device (active) check (VALIDATION "welcome_device_ids"); ENCRYPTION_REQUIRED or VALIDATION
  ///   "ciphertext" (an encrypted send without mls_init into a NONE or new conversation), which cannot both apply;
  ///   STALE_EPOCH. Only the device check and STALE_EPOCH can both apply (on mls_init); the device check answers first.
  ///   A replay (the message of this idempotency_key already stored with the same request) wins over all of them.
  /// - Into an MLS conversation without mls_init: the pair must equal the conversation's current pair, compared inside
  ///   the send transaction, else STALE_EPOCH (current pair in metadata), storing nothing.
  /// - Into a NONE conversation, or opening a new one, without mls_init => VALIDATION "ciphertext".
  /// - A plaintext request (none of those fields) into an MLS conversation, by conversation_id or by recipient_user_id
  ///   => FAILED_PRECONDITION + ENCRYPTION_REQUIRED, storing nothing (entries and unread counts untouched).
  /// - A plaintext request into a NONE conversation or opening a new one, while "e2ee_required" is effective for the
  ///   caller or the recipient (file comment, "Encryption policy") => FAILED_PRECONDITION + ENCRYPTION_REQUIRED, storing
  ///   nothing; for a new conversation it answers before the recipient status re-read and "dm_new_daily".
  /// - STALE_EPOCH and ENCRYPTION_REQUIRED for a request that addressed recipient_user_id also carry
  ///   metadata["conversation_id"] (for STALE_EPOCH and the encrypted-conversation case the caller is then a participant
  ///   of that existing conversation; under "Encryption policy" it is the pair's derived id, which may not exist yet), so
  ///   the client can continue by conversation id.
  /// - mls_init starts encryption: it creates the conversation as MLS (no conversation yet) or converts a NONE one (the
  ///   caller must be a participant; else the one NOT_FOUND). Flag e2ee_dm on for the caller (FEATURE_DISABLED
  ///   "e2ee_dm", before any lookup) and the recipient (CANNOT_MESSAGE). All existing send rules (blocks, DM policy,
  ///   requests and their cap, verified email, rate limits, dm_new_daily) apply unchanged and their refusals stay
  ///   byte-identical. In the transaction: a retried mls_init whose message already exists (same idempotency_key, same
  ///   request) is a replay and returns the stored message; any other mls_init that finds the conversation already MLS
  ///   => STALE_EPOCH with its pair (another device started first: join through ListWelcomes); else the conversation
  ///   becomes MLS at generation 1, epoch 1, the commit record (1, 0) is created with mls_init.commit, the welcomes are
  ///   stored (MlsInit), and the message is stored at (1, 1); all in the one send transaction, or none of it.
  ///   The retry is recognised inside the transaction, so the refusals before it still answer first: FEATURE_DISABLED
  ///   "e2ee_dm" if the caller has since lost the flag, CANNOT_MESSAGE if the recipient has (or blocked the caller),
  ///   although the message is stored. The client treats the init as possibly stored and checks ListMessages.
  /// - Stored and returned: text empty, ciphertext, report_commitment, the pair; no shared post id. The server cannot
  ///   check a shared post's visibility or the protected-author rule for an encrypted message: the sending app applies
  ///   them through CheckPostShare (and FEATURE_DM_POST_SHARE), the reader's app opens the card through
  ///   PostService.GetPost, which decides for the reader; Post.share_count does not count encrypted shares. Previews:
  ///   snippet empty, encrypted = true, shared_post false. Unread, silent, request routing and push are unchanged (the push carries no content).
  /// - Idempotency: unchanged rule, the message id derives from (caller, idempotency_key); the request identity of an
  ///   encrypted send covers the conversation, the pair, the ciphertext and the report commitment. A lost response is
  ///   retried with the SAME key and the IDENTICAL saved ciphertext, commitment and pair, and returns the stored message
  ///   even if the epoch has moved on since (a replay wins over STALE_EPOCH). The same key with a request differing in
  ///   any of them => VALIDATION "idempotency_key" as for a different text, except that a message a moderator took down
  ///   replays as its REMOVED tombstone (ciphertext_removed = true) whatever the request, as for plaintext. A
  ///   STALE_EPOCH refusal stores nothing, so the key is not consumed; the
  ///   message re-encrypted after it is a new request: send it with a NEW idempotency key (the client saves the new
  ///   bytes and key together before calling).
  /// - Cost: an encrypted send in an MLS conversation reads and writes exactly what a plaintext send does. "No
  ///   conversation write" holds only in an ACCEPTED conversation: in a REQUEST conversation the send still writes
  ///   requestCount, and a reply by the recipient that accepts the request still writes state, as for plaintext. A
  ///   refusal on an existing conversation (ENCRYPTION_REQUIRED, VALIDATION "ciphertext", STALE_EPOCH) adds 1 read,
  ///   the replay check of the message id. mls_init adds the device checks (at most 2 queries of at most 5 device
  ///   documents) and, in the transaction, at most 11 reads (the earlier welcome of each addressed device, to replace
  ///   it, and the (1, 0) commit record) and at most 2 + 20 = 22 more writes (the conversation's encryption fields, 0 when the send already creates
  ///   or updates the conversation; the commit record; per device one welcome and the delete of the earlier one).
  $async.Future<SendMessageResponse> sendMessage(
          $pb.ClientContext? ctx, SendMessageRequest request) =>
      _client.invoke<SendMessageResponse>(ctx, 'MessagingService',
          'SendMessage', request, SendMessageResponse());

  /// Answers whether the caller may share a post in a direct message, by the very rules SendMessage applies to
  /// shared_post_id (same function, same order, same bytes), without a recipient or a conversation and writing
  /// nothing. For an ENCRYPTED share the post id travels inside the ciphertext, so the sending app calls this once per
  /// share action before encrypting, and sends only on success. A plaintext share does not need it (SendMessage checks).
  /// Gates, in SendMessage's order, all before any lookup: "messaging" on for the caller; FEATURE_DM_SHARE_CHECK
  /// ("dm_share_check") on for the caller; a verified email (EMAIL_NOT_VERIFIED); "posts" and "dm_post_share" on for the
  /// caller (FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = the off flag); post_id 19 digits (VALIDATION
  /// "post_id").
  /// Answers, byte-identical to SendMessage with shared_post_id except one: a raw read failure (a timeout or contention
  /// reading the post or the directory) is INTERNAL here (SendMessage: UNAVAILABLE "busy, please retry"), so the client's
  /// automatic retry of NO_SIDE_EFFECTS calls on UNAVAILABLE does not fire on it. NOT_FOUND "post not found" when the caller may not see
  /// the post by the GetPost rules or a block stands either way between the caller and its author (or a QUOTE's or the
  /// REPOST original's embedded author); FAILED_PRECONDITION + PROTECTED_ACCOUNT for a protected author's post shared by
  /// anyone else; UNAVAILABLE "temporarily busy, please retry" when the protected set cannot be read. A REPOST id is
  /// checked on itself and on its original, and shared_post_id names the original.
  /// Success is not a promise: the post or the graph can change before the send; the reader's app decides the card again.
  /// Rate limit: RATE_LIMIT_MESSAGES_SHARE_CHECK_PER_MIN 10/min/uid per instance; MESSAGES_SHARE_CHECKS_PER_DAY 300 per
  /// instance (RATE_LIMITED metadata["limit"] = "messages_share_checks_daily"). Answers under DEGRADED_MODE=readonly.
  /// Cost: SendMessage's share check, cache-first: 0-3 reads (the post and, for a REPOST, its original; author status
  /// through the directory, 60 s; caller graph, 60 s; the protected set). Writes nothing; never records a share.
  $async.Future<CheckPostShareResponse> checkPostShare(
          $pb.ClientContext? ctx, CheckPostShareRequest request) =>
      _client.invoke<CheckPostShareResponse>(ctx, 'MessagingService',
          'CheckPostShare', request, CheckPostShareResponse());

  /// The caller's conversations in one folder, most recent activity first. The path comes from the caller's token;
  /// there is no user id parameter. folder must be INBOX or REQUESTS, else VALIDATION "folder".
  /// Read-time rules (caller graph, cached 60 s): REQUESTS drops entries whose peer the caller blocks or mutes, or who
  /// blocks the caller (a caller past the blockedBy cap also checks each REQUESTS peer's graph, cached 60 s); INBOX
  /// keeps every entry, with can_reply = false when either side blocks. Filtering runs after
  /// the page query, so a page may be short or empty while next_page_token is non-empty: keep following it.
  /// request_count is set on every INBOX first page and since refresh (an empty refresh included); 0 on an older page and
  /// on REQUESTS. Clients treat the INBOX value as authoritative, 0 included.
  /// There is no gap_page_token here: a since refresh returns at most page_size entries.
  /// Flag: not globally off. Rate limit: RATE_LIMIT_MESSAGES_READ_PER_MIN 30/min/uid per instance (180/min at 6),
  /// shared with ListMessages.
  $async.Future<ListConversationsResponse> listConversations(
          $pb.ClientContext? ctx, ListConversationsRequest request) =>
      _client.invoke<ListConversationsResponse>(ctx, 'MessagingService',
          'ListConversations', request, ListConversationsResponse());

  /// Messages of one conversation, newest first. Messages at or before the caller's own DeleteConversation time are
  /// not returned. Tombstones (state DELETED_ACCOUNT or REMOVED) are returned with empty text.
  /// conversation is set on a first or older page (live peer snapshot from the identity directory, 60 s; can_reply
  /// from the caller graph, 60 s) and UNSET on a since response, so a poll reads no peer profile or graph.
  /// On the first page only, conversation.unread_count and conversation.silent come from the caller's own entry (0 and
  /// false when it is gone); on an older page they are unset. When the peer blocked the caller, conversation.peer is the
  /// snapshot frozen on the caller's entry, not the live profile ("Deleted account" on an older page or when the entry is
  /// gone), and can_reply is false.
  /// A since refresh whose page was full returns gap_page_token: keep the cache and fill the gap with page_token =
  /// gap_page_token (bounded below by the old since_token).
  /// Client polling: only on a visible thread; web 15 s while hot, Android 30 s while hot, 45 s while
  /// quiet, stopped after 5 min idle or when hidden; a push for the conversation triggers an immediate pull; a
  /// RATE_LIMITED answer pauses polling.
  /// Flag: not globally off. Rate limit: RATE_LIMIT_MESSAGES_READ_PER_MIN 30/min/uid per instance (180/min at 6),
  /// shared with ListConversations.
  /// Shared posts: every returned VISIBLE message that carries a post gets Message.shared_post, decided for the CALLER
  /// (the reader, sender or recipient alike) by the GetPost rules at read time, on every page kind including a since
  /// poll. Only the page's shared post ids are hydrated, in one batched cache-first read (posts.GetMany: at most one
  /// read per distinct post not in the instance cache, plus its author's status through the identity directory, 60 s);
  /// the caller's graph snapshot (60 s) is read only when the page carries a shared post; a caller past the blockedBy
  /// cap also consults each card author's graph (60 s, at most one per distinct author), as GetPost does. A since poll with no new
  /// shared post therefore still reads no post, profile or graph. While FEATURE_DM_POST_SHARE is globally off every
  /// card is the unavailable form.
  $async.Future<ListMessagesResponse> listMessages(
          $pb.ClientContext? ctx, ListMessagesRequest request) =>
      _client.invoke<ListMessagesResponse>(ctx, 'MessagingService',
          'ListMessages', request, ListMessagesResponse());

  /// Marks the conversation read for the caller: unread count 0 and the read time on the caller's own entry (a field
  /// update with an Exists precondition). The read time (last_read_at) is never shown to the peer. When the caller's "Read
  /// receipts" setting is on (identity Profile.read_receipts, FEATURE_READ_RECEIPTS on for the caller; read from the 60 s
  /// profile cache, no extra Firestore read) the same update also stores read_receipt_at on the caller's entry, which the
  /// peer can see as Conversation.peer_read_at only while both sides have receipts on (F3: opt-in, reciprocal, never
  /// retroactive: a read made while the setting was off stores no receipt). A missing
  /// entry (unknown id, non-participant, deleted for the caller) => success, writing nothing. Evicts the caller's
  /// unread_conversation_count cache on this instance. Call only when the client holds unread_count > 0.
  /// Flag: not globally off. Refused under DEGRADED_MODE=readonly.
  $async.Future<MarkConversationReadResponse> markConversationRead(
          $pb.ClientContext? ctx, MarkConversationReadRequest request) =>
      _client.invoke<MarkConversationReadResponse>(ctx, 'MessagingService',
          'MarkConversationRead', request, MarkConversationReadResponse());

  /// Accepts a message request: the conversation becomes ACCEPTED and the caller's entry moves from REQUESTS to INBOX
  /// (unread count kept). Only the recipient of the request may accept; the requester (or a non-participant) gets
  /// NOT_FOUND. Already accepted => success, writing nothing. Emits nothing.
  /// Flag: per caller AND per recipient (the peer); peer off => CANNOT_MESSAGE. Refused under DEGRADED_MODE=readonly.
  /// The caller needs a verified email (FAILED_PRECONDITION EMAIL_NOT_VERIFIED, before any lookup), as for posts.
  /// Accepting updates the conversation state, the dmInbox entry and the requester's entry (request flag cleared,
  /// changedAt moved; skipped when the requester deleted that entry), and deletes the dmRequests entry.
  $async.Future<AcceptMessageRequestResponse> acceptMessageRequest(
          $pb.ClientContext? ctx, AcceptMessageRequestRequest request) =>
      _client.invoke<AcceptMessageRequestResponse>(ctx, 'MessagingService',
          'AcceptMessageRequest', request, AcceptMessageRequestResponse());

  /// Deletes the conversation for the caller only (also "delete request"): removes the caller's entry from either
  /// folder and hides every message up to now from the caller. The peer keeps the conversation. A deleted request stays
  /// a REQUEST for the sender, whose cap still applies; a later message recreates the caller's entry showing only newer
  /// messages. Blocking from a thread uses GraphService.Block and does not delete the conversation.
  /// Flag: not globally off. Refused under DEGRADED_MODE=readonly.
  /// Sets clearedAt on the conversation and deletes the caller's entry.
  $async.Future<DeleteConversationResponse> deleteConversation(
          $pb.ClientContext? ctx, DeleteConversationRequest request) =>
      _client.invoke<DeleteConversationResponse>(ctx, 'MessagingService',
          'DeleteConversation', request, DeleteConversationResponse());

  /// People the caller is likely to message (F30), for the new-message screen. Computed on every call; nothing is stored.
  /// Sources, in this order (a person appears once, with the first reason that found them):
  /// 1. RECENT_CONVERSATION: the peers of the caller's newest 8 INBOX entries.
  /// 2. MET_ON_PLAN: the organiser and ACCEPTED participants of the caller's 2 most recent ended plans (FEATURE_BEACONS on
  ///    for the caller; the caller was the organiser or ACCEPTED; not hidden; ended within the last 30 days, the
  ///    beacons TTL), at most 4 rows read per plan. plan_activity is that plan's activity.
  /// 3. MUTUAL_FOLLOW: among the caller's 10 newest followees, those who follow the caller back.
  /// 4. COMMUNITY_MEMBER: the 6 newest JOINED members of the community the caller joined most recently (FEATURE_COMMUNITIES
  ///    on for the caller; an ACTIVE community). community_id and community_name name it.
  /// Every row is someone SendMessage would not refuse with CANNOT_MESSAGE at the time of the call, by the same rules:
  /// never the caller; not ACTIVE, messaging off for them, either side blocks the other (the caller's 60 s graph snapshot),
  /// or their "who can message me" policy is FOLLOWING_ONLY (with FEATURE_DM_POLICY on for them) and they do not follow
  /// the caller (an existing ACCEPTED conversation is exempt, as on send) => left out. Accounts the caller mutes are left
  /// out too. A caller past the blockedBy cap gets an empty list (fail closed). The reason chip is computed, never stored.
  /// limit 0 => 10, max 20 (clamped); negative => VALIDATION "limit". No pagination, by design (the ListSuggestedUsers
  /// precedent): one bounded call, no page token.
  /// Flags: "messaging" and "dm_suggestions" on for the caller (file comment). Rate limit: RATE_LIMIT_DM_SUGGESTIONS_PER_MIN
  /// 10/min/uid per instance; no daily cap. Answers under DEGRADED_MODE=readonly.
  /// Cost: at most 8 + 2 + 2 + 8 + 1 + 6 = 27 documents from the sources (inbox entries, plan memberships, plans,
  /// participant rows, community memberships, community members; the community doc is cached 60 s), then cache-first
  /// profile and follow-edge reads for at most 20 candidates (60 s caches). Writes nothing.
  $async.Future<ListMessageSuggestionsResponse> listMessageSuggestions(
          $pb.ClientContext? ctx, ListMessageSuggestionsRequest request) =>
      _client.invoke<ListMessageSuggestionsResponse>(ctx, 'MessagingService',
          'ListMessageSuggestions', request, ListMessageSuggestionsResponse());

  /// Store an MLS commit for an encrypted conversation and advance its epoch, or reset the group (file comment,
  /// "Ordering"). A commit changes the group (adds or removes devices, renews keys); it is a record, not a message.
  /// Flag: "messaging" on for the caller (per caller, as SendMessage's caller check; the peer's flag is not checked;
  /// FEATURE_DISABLED before any lookup); e2ee_dm is not needed.
  /// The caller needs a verified email (EMAIL_NOT_VERIFIED, before any lookup). Refused under DEGRADED_MODE=readonly.
  /// Answers, in this order (nothing is written on any refusal):
  /// 0. The per-minute bucket and the per-user daily call cap "messages_commits_daily" (below) are applied by the
  ///    interceptor before the service runs, before the flag, so a retry counts against them like any call.
  /// 1. After the flag and the verified email, before any lookup: idempotency_key format and conversation_id (32
  ///    lower-case hex), VALIDATION; the pair's form: mls_generation 1 to 2^63 - 2, and mls_epoch 1 to 2^63 - 1 unless
  ///    reset (VALIDATION "mls_generation" / "mls_epoch"). Then, still before any lookup, the per-(caller, conversation)
  ///    cap "messages_commits_per_conversation_daily" (every call, a reset included), then for a reset the reset cap
  ///    "messages_resets_daily": a malformed call burns neither; a retry and a call later refused count against both;
  ///    the per-conversation cap is keyed by the conversation id as sent, so it answers the same for an unknown
  ///    conversation, one the caller is not in and a real one.
  /// 2. Existing refusals: an unknown conversation or a non-participant => the one NOT_FOUND; a NONE conversation =>
  ///    VALIDATION "conversation_id" (start encryption with SendMessage mls_init); a conversation whose peer is gone, or
  ///    a block in either direction (the recipient's graph read in the transaction, as a send) => CANNOT_MESSAGE,
  ///    byte-identical to SendMessage's. Only these refuse: unlike SendMessage, a commit or reset is NOT refused because
  ///    the peer is not ACTIVE or has messaging off, by the peer's who-can-message policy, or because the conversation is
  ///    still a REQUEST (the request cap counts messages, not commits). The CANNOT_MESSAGE bytes are SendMessage's. What
  ///    bounds a commit into such a conversation is the per-conversation cap (20 a day per caller, above).
  /// 3. Retry recognition: a commit whose record for its pair (for a reset: (mls_generation + 1, 0)) already exists from
  ///    the same user with identical commit bytes is a retry: it returns the current pair (possibly later than
  ///    (generation, epoch + 1) by then) and writes nothing, before every check below. A record for that pair with other
  ///    bytes or from the other user is not a retry: the request goes on to 4 and 5 (at the latest STALE_EPOCH).
  /// 4. Field validation: commit 1-16384 bytes (VALIDATION "commit"); welcome at most 65536 bytes (VALIDATION
  ///    "welcome"); welcome and welcome_device_ids go together and the ids are 1-10, distinct, well-formed (VALIDATION
  ///    "welcome_device_ids"); a reset requires both (VALIDATION "welcome_device_ids"). Then the welcome-device
  ///    (active) check, which runs during the transaction, after the conversation read that names the peer (its
  ///    key-directory reads are not transactional): each device must be an
  ///    active registered device of the caller or the peer, and a reset must address at least one device of the PEER
  ///    (the caller's other devices are optional; the sending device creates the group and needs no welcome), else
  ///    VALIDATION "welcome_device_ids" without saying which.
  /// 5. The pair: STALE_EPOCH with the current pair.
  /// Normal commit: (mls_generation, mls_epoch) is the pair it is built on and must be the current pair; the commit
  /// record for that pair is created (the first accepted wins: a second commit on the same pair is STALE_EPOCH) and the
  /// conversation moves to (generation, epoch + 1).
  /// Reset (reset = true): used when a device cannot recover (see the file comment, "Catch-up"). mls_generation names
  /// the generation being REPLACED and mls_epoch is ignored; it must be the current generation, else STALE_EPOCH with
  /// the current pair (a device that knows nothing reads it from ListConversationCommits). The server creates the
  /// commit record (generation + 1, 0) and the welcomes of the fresh group, and the conversation moves to
  /// (generation + 1, 1). Two resets of the same generation: the first wins, the other is STALE_EPOCH. A reset SHOULD
  /// address every active key device of both users the resetter can obtain a key package for (its own other devices
  /// included). Every device shows "Encryption was reset". Limited per day (below).
  /// Welcomes: one per welcome_device_ids entry, stored for that device with the commit's pair, replacing that device's
  /// earlier welcome for this conversation (file comment, "Welcomes"), delivered by ListWelcomes, kept at least 30 days
  /// after creation and may be deleted at any time after that (deletion is not immediate; a client must not rely on an
  /// old welcome or commit having disappeared).
  /// Neither a commit nor a reset changes rev or any message, and no since_token is retired by them.
  /// Idempotency: the commit record's pair is the natural key (3. above); idempotency_key is format-checked only.
  /// Caps: RATE_LIMIT_MESSAGES_COMMIT_PER_MIN 20/min/uid per instance; daily caps per instance MESSAGES_COMMITS_PER_DAY
  /// 500 per user (metadata["limit"] = "messages_commits_daily"), MESSAGES_COMMITS_PER_CONVERSATION_PER_DAY 20 per
  /// caller and conversation ("messages_commits_per_conversation_daily") and MESSAGES_RESETS_PER_DAY 10 per user
  /// ("messages_resets_daily"); a reset counts against all three. Order in step 0 and 1 above. RATE_LIMITED, honour
  /// retry_after (the next IST day for a daily cap).
  /// Cost: one transaction reads the conversation (which names the peer for the device check), the recipient graph,
  /// the commit record (retry recognition) and at most 10 earlier welcomes = at most 13 reads; the device check runs
  /// during the transaction, after the conversation read, and adds at most 2 queries of at most 5 device documents
  /// through the key directory, whose reads are not transactional; at most 2 + 20 writes (the conversation's pair, the
  /// commit record, per device one welcome and the delete of the earlier one). Emits nothing; no push.
  $async.Future<CommitConversationResponse> commitConversation(
          $pb.ClientContext? ctx, CommitConversationRequest request) =>
      _client.invoke<CommitConversationResponse>(ctx, 'MessagingService',
          'CommitConversation', request, CommitConversationResponse());

  /// Commits of an encrypted conversation after a given pair, ascending by (generation, epoch), plus the conversation's
  /// current pair read fresh (never the instance cache). This is how a device catches up after STALE_EPOCH, on app
  /// open, and after joining through a welcome.
  /// The commits and the current pair are read in ONE consistent snapshot (a read-only transaction), so "no commit
  /// returned while the current pair is ahead" is a real gap, never a race between two reads.
  /// after_generation, after_epoch: the device's after-pair (file comment, "Catch-up"): the pair of the last commit it
  /// applied (a commit's pair is the one it was built on), exclusive. A device that joined through a Welcome passes the
  /// welcome's pair; the creator of the mls_init passes (1, 0), the creator of a reset of generation g passes
  /// (g + 1, 0). (0, 0) lists everything still stored.
  /// Follows on, for a device whose after-pair is (g, e), so whose own epoch is (g, e + 1): the next commit must be
  /// (g, e + 1) (built on the device's epoch), or (g + 1, 0) when generation g was ended by a reset (the device then
  /// joins generation g + 1 through its welcome, it never applies an epoch-0 record). A gap is: the first commit
  /// returned is anything else (the needed one was deleted: commits are kept at least 30 days, then may be deleted at any time), or no commit is returned
  /// while the returned current pair is not (g, e + 1). What the device does then (join from a welcome, wait to be
  /// added, or reset) is in the file comment, "Catch-up".
  /// more = true when a full page was read and at least one commit is returned: call again with the last returned
  /// commit's pair. The current pair can be ahead of the last commit returned while more is true.
  /// Flag: "messaging" not globally off (a user dropped from an allowlist can still read). Participant check and the one
  /// NOT_FOUND as ListMessages; a NONE conversation answers an empty list with the pair (0, 0). Validation:
  /// conversation_id; page_size as the file comment. Rate limit: RATE_LIMIT_MESSAGES_SYNC_PER_MIN 60/min/uid per
  /// instance, shared with ListEpochMessages, ListMessageTombstones, ListWelcomes and AckWelcomes.
  /// Cost: one read-only transaction: 1 conversation read + 1 query of at most page_size (max 50) commit records.
  /// Writes nothing.
  $async.Future<ListConversationCommitsResponse> listConversationCommits(
          $pb.ClientContext? ctx, ListConversationCommitsRequest request) =>
      _client.invoke<ListConversationCommitsResponse>(
          ctx,
          'MessagingService',
          'ListConversationCommits',
          request,
          ListConversationCommitsResponse());

  /// Every message of one (generation, epoch) of an encrypted conversation, in message id order unless
  /// order = CREATED_AT, which lists oldest first and adds a resume token; completeness still needs a listing begun
  /// after the epoch closed. Paged with an opaque page_token. Once the epoch is closed (it has a commit, or a later
  /// generation exists after a reset; ListConversationCommits) no message can join it, so the full list is complete: a
  /// device calls this before applying the commit that ends an epoch, to prove it holds every message of the epoch (MLS
  /// deletes the epoch's keys on commit). In message id order it is a completeness set, not a decryption order: collect
  /// every page, then decrypt in created_at order, then by id (file comment, "Processing order"). Skip ids already
  /// processed.
  /// Messages at or before the caller's own DeleteConversation time (cleared_at in the response) ARE returned, unlike
  /// ListMessages, for completeness counting only: the client does not show or store them (it may decrypt and discard
  /// them; skipping their decryption would spend the forward limit). The tombstone rules are the same (DELETED_ACCOUNT
  /// and REMOVED carry no ciphertext), and a message whose ciphertext the retention sweep has removed has
  /// ciphertext_removed = true (30 days after created_at, possibly later: the sweep can lag).
  /// shared_post is never set (the post id is inside the ciphertext).
  /// page_token: sealed, bound to the caller, the conversation and the pair, expires after 30 days; an expired, foreign
  /// or tampered token, or one for another pair => VALIDATION "page_token": call again without it. next_page_token "" =>
  /// the end of the epoch's messages as of now.
  /// Flag: "messaging" not globally off. Participant check and the one NOT_FOUND as ListMessages (the conversation
  /// through the 60 s instance copy). Validation: conversation_id; mls_generation >= 1 and mls_epoch >= 1 (VALIDATION
  /// "mls_generation" / "mls_epoch"); page_size as the file comment. A NONE conversation or a pair with no messages is
  /// an empty list. Rate limit: RATE_LIMIT_MESSAGES_SYNC_PER_MIN (shared, see ListConversationCommits).
  /// Cost: at most 1 conversation read (cache-first) + 1 query of at most page_size (max 50) messages. Writes nothing.
  $async.Future<ListEpochMessagesResponse> listEpochMessages(
          $pb.ClientContext? ctx, ListEpochMessagesRequest request) =>
      _client.invoke<ListEpochMessagesResponse>(ctx, 'MessagingService',
          'ListEpochMessages', request, ListEpochMessagesResponse());

  /// Welcomes waiting for one of the caller's devices: how a device joins an encrypted conversation's group (after
  /// mls_init, a commit that adds it, or a reset). Process each, then AckWelcomes it; a welcome stays listed until
  /// acknowledged, replaced by a later welcome for the same conversation and device, or deleted after its retention: it
  /// is kept at least 30 days after creation and may be deleted at any time after that (deletion is not immediate; a
  /// client must not rely on an old welcome having disappeared). At most one per conversation per device (file comment,
  /// "Welcomes").
  /// There is no cursor: acknowledging is how the list advances. more = true when a full page was returned:
  /// acknowledge, then call again. Acknowledge also a welcome the device cannot use (it will not become usable), else
  /// it keeps its place on the page until it is deleted. A welcome whose mls_generation is below the conversation's
  /// current generation (ListConversationCommits) is useless: acknowledge it and wait for one of the current
  /// generation. Old-generation welcomes remain for devices a reset did not address. A welcome the device cannot process
  /// is acknowledged too and counts as no welcome (file comment, "Catch-up").
  /// Order: by welcome id (ids are hashes, so not time order). The server keeps at most one welcome per conversation
  /// per device, so a page holds at most one per conversation.
  /// device_id: [A-Za-z0-9_-]{16,64} and one of the caller's own registered devices (an inactive one included), else
  /// VALIDATION "device_id" (one answer for both). It is a filter, not an authentication (file comment, "Devices").
  /// Flag: "messaging" not globally off. Validation: device_id; page_size as the file comment. Rate limit:
  /// RATE_LIMIT_MESSAGES_SYNC_PER_MIN (shared, see ListConversationCommits).
  /// Cost: the device check (1 query of at most 5 device documents) + 1 query of at most page_size (max 10) welcomes.
  /// Writes nothing.
  $async.Future<ListWelcomesResponse> listWelcomes(
          $pb.ClientContext? ctx, ListWelcomesRequest request) =>
      _client.invoke<ListWelcomesResponse>(ctx, 'MessagingService',
          'ListWelcomes', request, ListWelcomesResponse());

  /// Delete welcomes the caller's device has processed. device_id as ListWelcomes (VALIDATION "device_id"); ids: 1-50
  /// welcome ids, each 32 lower-case hex, else VALIDATION "ids". Deletes by id among the caller's own welcomes:
  /// device_id does not further scope it (any of the caller's welcome ids is deleted), and ids that do not belong to
  /// the caller or are missing (already acknowledged, replaced, deleted after its retention, never existed) are ignored silently, so a
  /// replay is a success writing nothing new. Naturally idempotent; idempotency_key is format-checked only.
  /// Flag: "messaging" not globally off. Refused under DEGRADED_MODE=readonly. Rate limit:
  /// RATE_LIMIT_MESSAGES_SYNC_PER_MIN (shared, see ListConversationCommits).
  /// Cost: the device check (1 query of at most 5 device documents) + at most 50 deletes, no other read.
  $async.Future<AckWelcomesResponse> ackWelcomes(
          $pb.ClientContext? ctx, AckWelcomesRequest request) =>
      _client.invoke<AckWelcomesResponse>(ctx, 'MessagingService',
          'AckWelcomes', request, AckWelcomesResponse());

  /// The tombstones of one conversation: every message whose state is REMOVED or DELETED_ACCOUNT, as ids and states
  /// only (never when or why it was removed, never a sender), in ascending message id, so a device that keeps
  /// decrypted copies clears them after a retired since token in O(tombstones). Messages at or before the caller's
  /// cleared_at are included.
  /// Flag: "messaging" not globally off AND "e2ee_dm" not globally off (FEATURE_DISABLED with feature = the flag
  /// name, before any read). Validation: conversation_id (32 lower-case hex); page_size 0 or negative => 50, max 100
  /// (clamped); page_token: sealed, bound to the caller and the conversation, 30 days; an expired, foreign or tampered
  /// token => VALIDATION "page_token". Participant check and the one NOT_FOUND as ListEpochMessages (the 60 s
  /// instance copy). Rate limit: RATE_LIMIT_MESSAGES_SYNC_PER_MIN (shared, see ListConversationCommits).
  /// next_page_token "" => no more tombstones as of now.
  /// Cost: at most 1 conversation read (cache-first) + 2 queries of at most page_size documents each (max 200
  /// reads). Writes nothing.
  $async.Future<ListMessageTombstonesResponse> listMessageTombstones(
          $pb.ClientContext? ctx, ListMessageTombstonesRequest request) =>
      _client.invoke<ListMessageTombstonesResponse>(ctx, 'MessagingService',
          'ListMessageTombstones', request, ListMessageTombstonesResponse());

  /// Tombstones a message previously sent by the authenticated caller ("Delete for Everyone" server-side ciphertext
  /// purge). Blanks ciphertext and report_commitment, sets state = REMOVED and ct_removed = true, bumps conversation
  /// revision, and emits a silent TypeMessageSync nudge so offline devices never download the deleted ciphertext.
  /// Works for plaintext messages too (unsend): the text and any shared post id are deleted the same way. The message then
  /// reads unsent = true, and each participant preview pointing at it reads "Message deleted".
  $async.Future<TombstoneOwnMessageResponse> tombstoneOwnMessage(
          $pb.ClientContext? ctx, TombstoneOwnMessageRequest request) =>
      _client.invoke<TombstoneOwnMessageResponse>(ctx, 'MessagingService',
          'TombstoneOwnMessage', request, TombstoneOwnMessageResponse());

  /// Mints a short-lived, single-use opaque ticket for authenticating the /ws/messaging real-time WebSocket stream
  /// without passing Firebase ID tokens in query strings.
  $async.Future<CreateRealtimeTicketResponse> createRealtimeTicket(
          $pb.ClientContext? ctx, CreateRealtimeTicketRequest request) =>
      _client.invoke<CreateRealtimeTicketResponse>(ctx, 'MessagingService',
          'CreateRealtimeTicket', request, CreateRealtimeTicketResponse());

  /// Edits the text of a plaintext message the caller sent (message controls). Encrypted conversations edit inside the
  /// encryption instead (MessageContent.edit, sent as a control message): the server never sees that text.
  /// Flag: "messaging" on for the caller (FEATURE_DISABLED before any lookup); a verified email, as for SendMessage.
  /// Validation before any read: idempotency_key (format only: the edit is idempotent by state), conversation_id and
  /// message_id (32 lower-case hex), text (the post grammar, as SendMessage; VALIDATION "text").
  /// Refusals, in this order, inside one transaction: an unknown conversation, a non-participant, an unknown message and a
  /// message the caller did not send are the one NOT_FOUND; a conversation whose peer is gone => CANNOT_MESSAGE; an
  /// encrypted message (or conversation) => FAILED_PRECONDITION + ENCRYPTION_REQUIRED; a message that is not VISIBLE, that
  /// has disappeared, whose text was purged, or that is older than MESSAGES_EDIT_WINDOW (15 minutes after created_at)
  /// => FAILED_PRECONDITION + LIMIT_REACHED, metadata["limit"] = "edit_window". The same text again is a success that
  /// writes nothing. request_hash keeps the original send's digest, so a retried SendMessage still replays.
  /// Writes (an accepted edit): the message (text, editedAt), the conversation (rev + 1, which retires every since token
  /// of the thread so both sides reload it, and updatedAt) and the preview of each participant entry whose last message
  /// it is. A silent sync nudge goes to both participants; no push, no unread change.
  /// Cost: 2 reads + at most 2 entry reads; at most 4 writes. Rate limit: the messaging per-minute default and the
  /// shared "messages_mutation_daily" cap.
  $async.Future<EditMessageResponse> editMessage(
          $pb.ClientContext? ctx, EditMessageRequest request) =>
      _client.invoke<EditMessageResponse>(ctx, 'MessagingService',
          'EditMessage', request, EditMessageResponse());

  /// Sets the disappearing-messages timer of a plaintext conversation (message controls). Every message sent after it
  /// carries expires_at = created_at + ttl_seconds; once that passes the message is hidden from ListMessages at once and
  /// its text is deleted by the daily sweep (the record stays, as for a takedown). Messages sent before the change keep
  /// their own expiry. Encrypted conversations set their timer inside the encryption (MessageContent.ttl_update), so this
  /// RPC refuses them with FAILED_PRECONDITION + ENCRYPTION_REQUIRED.
  /// ttl_seconds: 0 (off), 86400 (24 hours), 604800 (7 days) or 7776000 (90 days); anything else => VALIDATION
  /// "ttl_seconds". Either participant may set it; the same value again writes nothing.
  /// Flag, validation of idempotency_key and conversation_id, verified email, NOT_FOUND and CANNOT_MESSAGE as EditMessage.
  /// Writes: the conversation (msgTtl, msgTtlBy, updatedAt); a silent sync nudge to both participants. The peer sees the
  /// new value as Conversation.message_ttl_seconds on the next first page of ListMessages (the 60 s instance copy).
  /// Cost: 1 read, at most 1 write. Rate limit as EditMessage.
  $async.Future<SetMessageTimerResponse> setMessageTimer(
          $pb.ClientContext? ctx, SetMessageTimerRequest request) =>
      _client.invoke<SetMessageTimerResponse>(ctx, 'MessagingService',
          'SetMessageTimer', request, SetMessageTimerResponse());

  /// Pins, archives or mutes one of the caller's chats: a conversation in their inbox, or a group they are in. The
  /// caller's own setting: the other people never see it, and nothing is sent to them. It reaches the caller's other
  /// devices with their next list refresh. Each field left unset is kept.
  /// - pinned: the chat is listed first. At most 5 pinned chats, conversations and groups together, else
  ///   FAILED_PRECONDITION + LIMIT_REACHED "pinned_chats". Pinning takes a chat out of the archive.
  /// - archived: the chat leaves the inbox for the archive and is unpinned. It comes back when a message is sent or
  ///   received in it, except that a message received in a muted chat leaves it there.
  /// - mute: messages arrive without an alert, the unread count still grows. Counted from the server's clock.
  /// Flags: "messaging" (and "groups" for a group) not globally off, then "inbox_organize" (FEATURE_INBOX_ORGANIZE,
  /// default off) on for the caller. While it is off nothing below is answered, and a timed mute does not hold back
  /// alerts; what was set is kept.
  /// Exactly one of conversation_id and group_id (VALIDATION "conversation_id"). NOT_FOUND for a chat the caller is not
  /// in, a conversation they deleted and a message request they have not accepted. Cost: at most 4 reads, 2 writes; a
  /// setting already at its value writes nothing. Rate limit: "messages_mutation_daily".
  $async.Future<UpdateChatSettingsResponse> updateChatSettings(
          $pb.ClientContext? ctx, UpdateChatSettingsRequest request) =>
      _client.invoke<UpdateChatSettingsResponse>(ctx, 'MessagingService',
          'UpdateChatSettings', request, UpdateChatSettingsResponse());

  /// Creates a group with the caller (admin) and 1-31 other people, 1-63 with "groups_large" on (member_ids, deduplicated, never the caller).
  /// name: 1-64 code points after NFC and trimming (VALIDATION "name"). The group id is derived from the caller and
  /// idempotency_key, so a retry returns the same group. Rate limit: "messages_mutation_daily".
  $async.Future<CreateGroupResponse> createGroup(
          $pb.ClientContext? ctx, CreateGroupRequest request) =>
      _client.invoke<CreateGroupResponse>(ctx, 'MessagingService',
          'CreateGroup', request, CreateGroupResponse());

  /// One group with its members (live profiles, 60 s). Rate limit: the messaging read bucket.
  $async.Future<GetGroupResponse> getGroup(
          $pb.ClientContext? ctx, GetGroupRequest request) =>
      _client.invoke<GetGroupResponse>(
          ctx, 'MessagingService', 'GetGroup', request, GetGroupResponse());

  /// The caller's groups, most recent activity first, 20 per page (max 50). Rate limit: the messaging read bucket.
  $async.Future<ListGroupsResponse> listGroups(
          $pb.ClientContext? ctx, ListGroupsRequest request) =>
      _client.invoke<ListGroupsResponse>(
          ctx, 'MessagingService', 'ListGroups', request, ListGroupsResponse());

  /// Renames the group (any member; admins only while info_admins_only, else PERMISSION_DENIED). Same name again writes nothing. Rate limit: "messages_mutation_daily".
  $async.Future<RenameGroupResponse> renameGroup(
          $pb.ClientContext? ctx, RenameGroupRequest request) =>
      _client.invoke<RenameGroupResponse>(ctx, 'MessagingService',
          'RenameGroup', request, RenameGroupResponse());

  /// Adds 1-31 people, 1-63 with "groups_large" on (admins only, else PERMISSION_DENIED).
  /// Members already in the group are skipped. Rate limit: "messages_mutation_daily".
  $async.Future<AddGroupMembersResponse> addGroupMembers(
          $pb.ClientContext? ctx, AddGroupMembersRequest request) =>
      _client.invoke<AddGroupMembersResponse>(ctx, 'MessagingService',
          'AddGroupMembers', request, AddGroupMembersResponse());

  /// Removes a member (admins only) or, with user_id = the caller, leaves the group (anyone). A person no longer in
  /// the group is a success that writes nothing. Rate limit: "messages_mutation_daily".
  $async.Future<RemoveGroupMemberResponse> removeGroupMember(
          $pb.ClientContext? ctx, RemoveGroupMemberRequest request) =>
      _client.invoke<RemoveGroupMemberResponse>(ctx, 'MessagingService',
          'RemoveGroupMember', request, RemoveGroupMemberResponse());

  /// Makes a member an admin or takes it away (admins only). The last admin cannot drop themselves (LIMIT_REACHED,
  /// metadata["limit"] = "group_admins"): make someone else admin first, or leave. Rate limit: "messages_mutation_daily".
  $async.Future<SetGroupAdminResponse> setGroupAdmin(
          $pb.ClientContext? ctx, SetGroupAdminRequest request) =>
      _client.invoke<SetGroupAdminResponse>(ctx, 'MessagingService',
          'SetGroupAdmin', request, SetGroupAdminResponse());

  /// Sends a text message to the group. The message id is the first 32 hex characters of SHA-256(sender uid ||
  /// "|SendGroupMessage|" || group_id || "|" || idempotency_key): a retry returns the stored message. text: the post
  /// grammar. Every other member's unread count grows by one and gets a push. Rate limit: as SendMessage
  /// ("messages_daily").
  $async.Future<SendGroupMessageResponse> sendGroupMessage(
          $pb.ClientContext? ctx, SendGroupMessageRequest request) =>
      _client.invoke<SendGroupMessageResponse>(ctx, 'MessagingService',
          'SendGroupMessage', request, SendGroupMessageResponse());

  /// A page of the group's messages, newest first (page_token), or what changed since a since_token (oldest change
  /// first: new, edited and unsent messages). Messages from people the caller blocked are left out. Only messages sent
  /// after the caller joined. Rate limit: the messaging read bucket.
  $async.Future<ListGroupMessagesResponse> listGroupMessages(
          $pb.ClientContext? ctx, ListGroupMessagesRequest request) =>
      _client.invoke<ListGroupMessagesResponse>(ctx, 'MessagingService',
          'ListGroupMessages', request, ListGroupMessagesResponse());

  /// Clears the caller's unread count of the group. Rate limit: "messages_mark_read_daily".
  $async.Future<MarkGroupReadResponse> markGroupRead(
          $pb.ClientContext? ctx, MarkGroupReadRequest request) =>
      _client.invoke<MarkGroupReadResponse>(ctx, 'MessagingService',
          'MarkGroupRead', request, MarkGroupReadResponse());

  /// Edits a text message the caller sent, within MESSAGES_EDIT_WINDOW (15 minutes); later => LIMIT_REACHED,
  /// metadata["limit"] = "edit_window". Rate limit: "messages_mutation_daily".
  $async.Future<EditGroupMessageResponse> editGroupMessage(
          $pb.ClientContext? ctx, EditGroupMessageRequest request) =>
      _client.invoke<EditGroupMessageResponse>(ctx, 'MessagingService',
          'EditGroupMessage', request, EditGroupMessageResponse());

  /// Unsends (deletes for everyone) a message the caller sent: its text is deleted and members see "Message unsent".
  /// Rate limit: "messages_mutation_daily".
  $async.Future<UnsendGroupMessageResponse> unsendGroupMessage(
          $pb.ClientContext? ctx, UnsendGroupMessageRequest request) =>
      _client.invoke<UnsendGroupMessageResponse>(ctx, 'MessagingService',
          'UnsendGroupMessage', request, UnsendGroupMessageResponse());

  /// Stores a commit to an encrypted group built on its current pair (STALE_EPOCH otherwise), with an optional welcome
  /// for new devices of current members, and clears the pending removals it declares. Any member. Rate limit:
  /// "messages_commits_daily".
  $async.Future<CommitGroupResponse> commitGroup(
          $pb.ClientContext? ctx, CommitGroupRequest request) =>
      _client.invoke<CommitGroupResponse>(ctx, 'MessagingService',
          'CommitGroup', request, CommitGroupResponse());

  /// The commits of an encrypted group after a pair, oldest first, 50 per page. Members only. Rate limit: the sync bucket.
  $async.Future<ListGroupCommitsResponse> listGroupCommits(
          $pb.ClientContext? ctx, ListGroupCommitsRequest request) =>
      _client.invoke<ListGroupCommitsResponse>(ctx, 'MessagingService',
          'ListGroupCommits', request, ListGroupCommitsResponse());

  /// The pending group welcomes of one of the caller's devices, oldest first, at most 50. Rate limit: the sync bucket.
  $async.Future<ListGroupWelcomesResponse> listGroupWelcomes(
          $pb.ClientContext? ctx, ListGroupWelcomesRequest request) =>
      _client.invoke<ListGroupWelcomesResponse>(ctx, 'MessagingService',
          'ListGroupWelcomes', request, ListGroupWelcomesResponse());

  /// Deletes processed group welcomes of one of the caller's devices. Rate limit: the sync bucket.
  $async.Future<AckGroupWelcomesResponse> ackGroupWelcomes(
          $pb.ClientContext? ctx, AckGroupWelcomesRequest request) =>
      _client.invoke<AckGroupWelcomesResponse>(ctx, 'MessagingService',
          'AckGroupWelcomes', request, AckGroupWelcomesResponse());

  /// Asks the other members to add one of the caller's devices to an encrypted group again, after it lost its group state
  /// (a gap past commit retention, a removal, a reinstall). The device must be a registered device of the caller. If the
  /// group still lists it, it becomes a pending removal (its stale leaf must go before anyone sends); either way it is
  /// listed in GroupMember.rejoin_device_ids until a commit welcomes it. Already listed is a success that writes nothing.
  /// Members only (NOT_FOUND otherwise); FAILED_PRECONDITION for a plaintext group. Messages sent while the device was
  /// out stay unreadable on it. Rate limit: "messages_mutation_daily".
  $async.Future<RejoinGroupResponse> rejoinGroup(
          $pb.ClientContext? ctx, RejoinGroupRequest request) =>
      _client.invoke<RejoinGroupResponse>(ctx, 'MessagingService',
          'RejoinGroup', request, RejoinGroupResponse());

  /// Starts the group's encryption again with new keys, when a commit no member can apply stopped it. Flag "groups_reset"
  /// (FEATURE_GROUPS_RESET, default off), checked after "messaging" and "groups". Admins only (PERMISSION_DENIED; NOT_FOUND
  /// for a non-member; VALIDATION for a plaintext group). expected_generation must be the group's current generation, else
  /// STALE_EPOCH with the current pair. The group moves to (expected_generation + 1, 1): the commit is stored built on
  /// (expected_generation + 1, 0), every pending removal is dropped, and a member's device that was in the group (or
  /// waiting to rejoin) and is not welcomed by this commit is listed in rejoin_device_ids, so any member's app adds it.
  /// At least one device of another member must be welcomed. Adds the system line ENCRYPTION_RESET. Messages of the old
  /// generation that a device had not opened stay unreadable on it. A retry with the same bytes answers the group as it
  /// is. Rate limit: "messages_mutation_daily".
  $async.Future<ResetGroupEncryptionResponse> resetGroupEncryption(
          $pb.ClientContext? ctx, ResetGroupEncryptionRequest request) =>
      _client.invoke<ResetGroupEncryptionResponse>(ctx, 'MessagingService',
          'ResetGroupEncryption', request, ResetGroupEncryptionResponse());

  /// Changes the group's settings; each field left unset is kept. description: 0-512 code points (VALIDATION
  /// "description"), any member (admins only while info_admins_only). info_admins_only: admins only. muted: the caller's
  /// own setting, any member, no system line and no sync nudge. beacon_id: the group's plan, under description's rule for
  /// who may change it; a new one must be a plan the caller hosts or is accepted to that has not ended (VALIDATION
  /// "beacon_id" otherwise, the same answer for every cause); "" takes it off and asks nothing. Adds the system line
  /// PLAN_CHANGED. avatar_media_id: the group's photo, under description's rule for who may change it; any id the caller
  /// may not set is FAILED_PRECONDITION + MEDIA_NOT_READY (one answer for every cause). A new photo adds one read and one
  /// write of media/{id}; a replaced or removed one is handed to the profile_media_retired job. Adds the system line
  /// PHOTO_CHANGED. A field already at its value writes nothing. Members
  /// only (NOT_FOUND otherwise); PERMISSION_DENIED for a field the caller may not change (nothing is written). Rate
  /// limit: "messages_mutation_daily".
  $async.Future<UpdateGroupSettingsResponse> updateGroupSettings(
          $pb.ClientContext? ctx, UpdateGroupSettingsRequest request) =>
      _client.invoke<UpdateGroupSettingsResponse>(ctx, 'MessagingService',
          'UpdateGroupSettings', request, UpdateGroupSettingsResponse());

  /// A one-time V4 signed PUT URL for one ciphertext: size_bytes 1-1048604, with FEATURE_CHAT_FILES up to 26215100,
  /// with FEATURE_CHAT_VIDEO up to 100665984, and 1000 MiB of those larger ones a day ("chat_files_daily") (VALIDATION "size_bytes"), content_md5 the
  /// base64 MD5 of exactly those bytes (VALIDATION "content_md5"); the URL is valid 15 minutes, create-only, bound to the
  /// size range and the MD5, and the headers must be sent as given. The object id is derived from the caller and
  /// idempotency_key, so a retry answers the same object. Rate limit: "messages_mutation_daily".
  $async.Future<CreateChatMediaUploadResponse> createChatMediaUpload(
          $pb.ClientContext? ctx, CreateChatMediaUploadRequest request) =>
      _client.invoke<CreateChatMediaUploadResponse>(ctx, 'MessagingService',
          'CreateChatMediaUpload', request, CreateChatMediaUploadResponse());

  /// A V4 signed GET URL (15 minutes) for an object of the named chat (an object id of another chat is NOT_FOUND).
  /// Rate limit: the messaging read bucket.
  $async.Future<GetChatMediaDownloadResponse> getChatMediaDownload(
          $pb.ClientContext? ctx, GetChatMediaDownloadRequest request) =>
      _client.invoke<GetChatMediaDownloadResponse>(ctx, 'MessagingService',
          'GetChatMediaDownload', request, GetChatMediaDownloadResponse());

  /// A one-time V4 signed PUT URL for file number `file` (0-63) of the caller's archive archive_id (32 lower-case hex the
  /// app chose at random). size_bytes 1-26215100, content_md5 and the headers as for CreateChatMediaUpload, whose daily
  /// 1000 MiB ("chat_files_daily") it draws on. The same archive and file answers the same object. Rate limit:
  /// "messages_mutation_daily".
  $async.Future<CreateArchiveUploadResponse> createArchiveUpload(
          $pb.ClientContext? ctx, CreateArchiveUploadRequest request) =>
      _client.invoke<CreateArchiveUploadResponse>(ctx, 'MessagingService',
          'CreateArchiveUpload', request, CreateArchiveUploadResponse());

  /// Offers an uploaded archive to target_device_id. welcome 1-16384 bytes, header 1-8192 bytes, files 1-64. The same
  /// archive_id again replaces it. At most 5 are kept: the oldest goes. Rate limit: "messages_mutation_daily".
  $async.Future<OfferArchiveResponse> offerArchive(
          $pb.ClientContext? ctx, OfferArchiveRequest request) =>
      _client.invoke<OfferArchiveResponse>(ctx, 'MessagingService',
          'OfferArchive', request, OfferArchiveResponse());

  /// The archives offered to one of the caller's devices, newest first. Rate limit: the messaging read bucket.
  $async.Future<ListArchivesResponse> listArchives(
          $pb.ClientContext? ctx, ListArchivesRequest request) =>
      _client.invoke<ListArchivesResponse>(ctx, 'MessagingService',
          'ListArchives', request, ListArchivesResponse());

  /// A V4 signed GET URL (15 minutes) for one file of an archive offered to device_id. Unknown => NOT_FOUND. Rate limit:
  /// the messaging read bucket.
  $async.Future<GetArchiveDownloadResponse> getArchiveDownload(
          $pb.ClientContext? ctx, GetArchiveDownloadRequest request) =>
      _client.invoke<GetArchiveDownloadResponse>(ctx, 'MessagingService',
          'GetArchiveDownload', request, GetArchiveDownloadResponse());

  /// Ends an archive the caller has taken or does not want: the offer, and the key in it, is gone at once, its files too
  /// when they can be. An unknown id is a success. Rate limit: "messages_mutation_daily".
  $async.Future<DeleteArchiveResponse> deleteArchive(
          $pb.ClientContext? ctx, DeleteArchiveRequest request) =>
      _client.invoke<DeleteArchiveResponse>(ctx, 'MessagingService',
          'DeleteArchive', request, DeleteArchiveResponse());

  /// Keeps an uploaded backup as the one of device_id (an active device of the caller, VALIDATION "device_id"), and
  /// deletes the one it replaces. header 1-8192 bytes, files 1-64. Rate limit: "messages_mutation_daily".
  $async.Future<PutBackupResponse> putBackup(
          $pb.ClientContext? ctx, PutBackupRequest request) =>
      _client.invoke<PutBackupResponse>(
          ctx, 'MessagingService', 'PutBackup', request, PutBackupResponse());

  /// The caller's backups, newest first. Rate limit: the messaging read bucket.
  $async.Future<ListBackupsResponse> listBackups(
          $pb.ClientContext? ctx, ListBackupsRequest request) =>
      _client.invoke<ListBackupsResponse>(ctx, 'MessagingService',
          'ListBackups', request, ListBackupsResponse());
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
