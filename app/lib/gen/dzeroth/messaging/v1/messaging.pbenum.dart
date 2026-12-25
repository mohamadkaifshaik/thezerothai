// This is a generated file - do not edit.
//
// Generated from dzeroth/messaging/v1/messaging.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// Additive: a group conversation would be a new value (stage ladder).
class ConversationKind extends $pb.ProtobufEnum {
  static const ConversationKind CONVERSATION_KIND_UNSPECIFIED =
      ConversationKind._(
          0, _omitEnumNames ? '' : 'CONVERSATION_KIND_UNSPECIFIED');

  /// 1:1 between the caller and Conversation.peer.
  static const ConversationKind CONVERSATION_KIND_DIRECT =
      ConversationKind._(1, _omitEnumNames ? '' : 'CONVERSATION_KIND_DIRECT');

  static const $core.List<ConversationKind> values = <ConversationKind>[
    CONVERSATION_KIND_UNSPECIFIED,
    CONVERSATION_KIND_DIRECT,
  ];

  static final $core.List<ConversationKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static ConversationKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ConversationKind._(super.value, super.name);
}

class ConversationState extends $pb.ProtobufEnum {
  static const ConversationState CONVERSATION_STATE_UNSPECIFIED =
      ConversationState._(
          0, _omitEnumNames ? '' : 'CONVERSATION_STATE_UNSPECIFIED');

  /// A request from a non-mutual that the recipient has not accepted yet (capped at 3 messages from the requester).
  static const ConversationState CONVERSATION_STATE_REQUEST =
      ConversationState._(
          1, _omitEnumNames ? '' : 'CONVERSATION_STATE_REQUEST');
  static const ConversationState CONVERSATION_STATE_ACCEPTED =
      ConversationState._(
          2, _omitEnumNames ? '' : 'CONVERSATION_STATE_ACCEPTED');

  static const $core.List<ConversationState> values = <ConversationState>[
    CONVERSATION_STATE_UNSPECIFIED,
    CONVERSATION_STATE_REQUEST,
    CONVERSATION_STATE_ACCEPTED,
  ];

  static final $core.List<ConversationState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ConversationState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ConversationState._(super.value, super.name);
}

/// Where the caller's entry for a conversation lives. Additive.
class Folder extends $pb.ProtobufEnum {
  static const Folder FOLDER_UNSPECIFIED =
      Folder._(0, _omitEnumNames ? '' : 'FOLDER_UNSPECIFIED');

  /// Accepted conversations, and requests the caller sent.
  static const Folder FOLDER_INBOX =
      Folder._(1, _omitEnumNames ? '' : 'FOLDER_INBOX');

  /// Message requests the caller received and has not accepted.
  static const Folder FOLDER_REQUESTS =
      Folder._(2, _omitEnumNames ? '' : 'FOLDER_REQUESTS');

  /// The conversations the caller archived (UpdateChatSettings). Only a ListConversations request names it: an archived
  /// conversation is still an INBOX one, marked settings.archived.
  static const Folder FOLDER_ARCHIVED =
      Folder._(3, _omitEnumNames ? '' : 'FOLDER_ARCHIVED');

  static const $core.List<Folder> values = <Folder>[
    FOLDER_UNSPECIFIED,
    FOLDER_INBOX,
    FOLDER_REQUESTS,
    FOLDER_ARCHIVED,
  ];

  static final $core.List<Folder?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static Folder? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Folder._(super.value, super.name);
}

class ChatMute extends $pb.ProtobufEnum {
  /// Keep the setting.
  static const ChatMute CHAT_MUTE_UNSPECIFIED =
      ChatMute._(0, _omitEnumNames ? '' : 'CHAT_MUTE_UNSPECIFIED');
  static const ChatMute CHAT_MUTE_OFF =
      ChatMute._(1, _omitEnumNames ? '' : 'CHAT_MUTE_OFF');
  static const ChatMute CHAT_MUTE_8_HOURS =
      ChatMute._(2, _omitEnumNames ? '' : 'CHAT_MUTE_8_HOURS');
  static const ChatMute CHAT_MUTE_1_WEEK =
      ChatMute._(3, _omitEnumNames ? '' : 'CHAT_MUTE_1_WEEK');
  static const ChatMute CHAT_MUTE_ALWAYS =
      ChatMute._(4, _omitEnumNames ? '' : 'CHAT_MUTE_ALWAYS');

  static const $core.List<ChatMute> values = <ChatMute>[
    CHAT_MUTE_UNSPECIFIED,
    CHAT_MUTE_OFF,
    CHAT_MUTE_8_HOURS,
    CHAT_MUTE_1_WEEK,
    CHAT_MUTE_ALWAYS,
  ];

  static final $core.List<ChatMute?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ChatMute? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChatMute._(super.value, super.name);
}

/// Whether a conversation is end-to-end encrypted. One-way: NONE becomes MLS once and never returns (file comment).
/// Additive.
class ConversationEncryption extends $pb.ProtobufEnum {
  /// Not reported: a ListConversations row (the folder entry does not carry it; use MessagePreview.encrypted there,
  /// and ListMessages for the conversation's own value), a ListMessages since response, or a server older than this
  /// field (treat as NONE).
  static const ConversationEncryption CONVERSATION_ENCRYPTION_UNSPECIFIED =
      ConversationEncryption._(
          0, _omitEnumNames ? '' : 'CONVERSATION_ENCRYPTION_UNSPECIFIED');

  /// Plaintext: the server holds the text.
  static const ConversationEncryption CONVERSATION_ENCRYPTION_NONE =
      ConversationEncryption._(
          1, _omitEnumNames ? '' : 'CONVERSATION_ENCRYPTION_NONE');

  /// An MLS group of all devices of both participants; messages are ciphertext only. Plaintext sends are refused
  /// (ENCRYPTION_REQUIRED).
  static const ConversationEncryption CONVERSATION_ENCRYPTION_MLS =
      ConversationEncryption._(
          2, _omitEnumNames ? '' : 'CONVERSATION_ENCRYPTION_MLS');

  static const $core.List<ConversationEncryption> values =
      <ConversationEncryption>[
    CONVERSATION_ENCRYPTION_UNSPECIFIED,
    CONVERSATION_ENCRYPTION_NONE,
    CONVERSATION_ENCRYPTION_MLS,
  ];

  static final $core.List<ConversationEncryption?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ConversationEncryption? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ConversationEncryption._(super.value, super.name);
}

class MessageState extends $pb.ProtobufEnum {
  static const MessageState MESSAGE_STATE_UNSPECIFIED =
      MessageState._(0, _omitEnumNames ? '' : 'MESSAGE_STATE_UNSPECIFIED');
  static const MessageState MESSAGE_STATE_VISIBLE =
      MessageState._(1, _omitEnumNames ? '' : 'MESSAGE_STATE_VISIBLE');

  /// The sender deleted the account; text is empty. Render "Message deleted".
  static const MessageState MESSAGE_STATE_DELETED_ACCOUNT =
      MessageState._(2, _omitEnumNames ? '' : 'MESSAGE_STATE_DELETED_ACCOUNT');

  /// Taken down by a moderator; text is empty.
  static const MessageState MESSAGE_STATE_REMOVED =
      MessageState._(3, _omitEnumNames ? '' : 'MESSAGE_STATE_REMOVED');

  static const $core.List<MessageState> values = <MessageState>[
    MESSAGE_STATE_UNSPECIFIED,
    MESSAGE_STATE_VISIBLE,
    MESSAGE_STATE_DELETED_ACCOUNT,
    MESSAGE_STATE_REMOVED,
  ];

  static final $core.List<MessageState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static MessageState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageState._(super.value, super.name);
}

/// New values: 8-63 are content (something to show), 64 and above are control payloads. An app that meets a value it does
/// not know says "Update the app to see this message" for content and shows nothing for a control payload, so a new type
/// can ship before every app knows it.
class MessageContentType extends $pb.ProtobufEnum {
  static const MessageContentType MESSAGE_CONTENT_TYPE_UNSPECIFIED =
      MessageContentType._(
          0, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_UNSPECIFIED');
  static const MessageContentType MESSAGE_CONTENT_TYPE_TEXT =
      MessageContentType._(
          1, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_TEXT');
  static const MessageContentType MESSAGE_CONTENT_TYPE_MEDIA =
      MessageContentType._(
          2, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_MEDIA');
  static const MessageContentType MESSAGE_CONTENT_TYPE_DELETE =
      MessageContentType._(
          3, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_DELETE');
  static const MessageContentType MESSAGE_CONTENT_TYPE_EDIT =
      MessageContentType._(
          4, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_EDIT');
  static const MessageContentType MESSAGE_CONTENT_TYPE_RECEIPT =
      MessageContentType._(
          5, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_RECEIPT');
  static const MessageContentType MESSAGE_CONTENT_TYPE_TTL_UPDATE =
      MessageContentType._(
          6, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_TTL_UPDATE');
  static const MessageContentType MESSAGE_CONTENT_TYPE_REACTION =
      MessageContentType._(
          7, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_REACTION');
  static const MessageContentType MESSAGE_CONTENT_TYPE_ATTACHMENTS =
      MessageContentType._(
          8, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_ATTACHMENTS');
  static const MessageContentType MESSAGE_CONTENT_TYPE_PIN =
      MessageContentType._(
          64, _omitEnumNames ? '' : 'MESSAGE_CONTENT_TYPE_PIN');

  static const $core.List<MessageContentType> values = <MessageContentType>[
    MESSAGE_CONTENT_TYPE_UNSPECIFIED,
    MESSAGE_CONTENT_TYPE_TEXT,
    MESSAGE_CONTENT_TYPE_MEDIA,
    MESSAGE_CONTENT_TYPE_DELETE,
    MESSAGE_CONTENT_TYPE_EDIT,
    MESSAGE_CONTENT_TYPE_RECEIPT,
    MESSAGE_CONTENT_TYPE_TTL_UPDATE,
    MESSAGE_CONTENT_TYPE_REACTION,
    MESSAGE_CONTENT_TYPE_ATTACHMENTS,
    MESSAGE_CONTENT_TYPE_PIN,
  ];

  static final $core.Map<$core.int, MessageContentType> _byValue =
      $pb.ProtobufEnum.initByValue(values);
  static MessageContentType? valueOf($core.int value) => _byValue[value];

  const MessageContentType._(super.value, super.name);
}

class MessageAttachmentKind extends $pb.ProtobufEnum {
  static const MessageAttachmentKind MESSAGE_ATTACHMENT_KIND_UNSPECIFIED =
      MessageAttachmentKind._(
          0, _omitEnumNames ? '' : 'MESSAGE_ATTACHMENT_KIND_UNSPECIFIED');
  static const MessageAttachmentKind MESSAGE_ATTACHMENT_KIND_IMAGE =
      MessageAttachmentKind._(
          1, _omitEnumNames ? '' : 'MESSAGE_ATTACHMENT_KIND_IMAGE');
  static const MessageAttachmentKind MESSAGE_ATTACHMENT_KIND_VIDEO =
      MessageAttachmentKind._(
          2, _omitEnumNames ? '' : 'MESSAGE_ATTACHMENT_KIND_VIDEO');
  static const MessageAttachmentKind MESSAGE_ATTACHMENT_KIND_VOICE =
      MessageAttachmentKind._(
          3, _omitEnumNames ? '' : 'MESSAGE_ATTACHMENT_KIND_VOICE');
  static const MessageAttachmentKind MESSAGE_ATTACHMENT_KIND_FILE =
      MessageAttachmentKind._(
          4, _omitEnumNames ? '' : 'MESSAGE_ATTACHMENT_KIND_FILE');

  static const $core.List<MessageAttachmentKind> values =
      <MessageAttachmentKind>[
    MESSAGE_ATTACHMENT_KIND_UNSPECIFIED,
    MESSAGE_ATTACHMENT_KIND_IMAGE,
    MESSAGE_ATTACHMENT_KIND_VIDEO,
    MESSAGE_ATTACHMENT_KIND_VOICE,
    MESSAGE_ATTACHMENT_KIND_FILE,
  ];

  static final $core.List<MessageAttachmentKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static MessageAttachmentKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageAttachmentKind._(super.value, super.name);
}

class MessageReceiptKind extends $pb.ProtobufEnum {
  static const MessageReceiptKind MESSAGE_RECEIPT_KIND_UNSPECIFIED =
      MessageReceiptKind._(
          0, _omitEnumNames ? '' : 'MESSAGE_RECEIPT_KIND_UNSPECIFIED');
  static const MessageReceiptKind MESSAGE_RECEIPT_KIND_DELIVERED =
      MessageReceiptKind._(
          1, _omitEnumNames ? '' : 'MESSAGE_RECEIPT_KIND_DELIVERED');
  static const MessageReceiptKind MESSAGE_RECEIPT_KIND_READ =
      MessageReceiptKind._(
          2, _omitEnumNames ? '' : 'MESSAGE_RECEIPT_KIND_READ');

  static const $core.List<MessageReceiptKind> values = <MessageReceiptKind>[
    MESSAGE_RECEIPT_KIND_UNSPECIFIED,
    MESSAGE_RECEIPT_KIND_DELIVERED,
    MESSAGE_RECEIPT_KIND_READ,
  ];

  static final $core.List<MessageReceiptKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MessageReceiptKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageReceiptKind._(super.value, super.name);
}

/// Why a person is suggested; the client renders the chip from it. Additive: a new source is a new value, and a client
/// that does not know a value shows no chip.
class MessageSuggestionReason extends $pb.ProtobufEnum {
  static const MessageSuggestionReason MESSAGE_SUGGESTION_REASON_UNSPECIFIED =
      MessageSuggestionReason._(
          0, _omitEnumNames ? '' : 'MESSAGE_SUGGESTION_REASON_UNSPECIFIED');

  /// One of the caller's most recent conversations.
  static const MessageSuggestionReason
      MESSAGE_SUGGESTION_REASON_RECENT_CONVERSATION = MessageSuggestionReason._(
          1,
          _omitEnumNames
              ? ''
              : 'MESSAGE_SUGGESTION_REASON_RECENT_CONVERSATION');

  /// Was in a recent plan with the caller ("Met on a coffee plan"); plan_activity is set.
  static const MessageSuggestionReason MESSAGE_SUGGESTION_REASON_MET_ON_PLAN =
      MessageSuggestionReason._(
          2, _omitEnumNames ? '' : 'MESSAGE_SUGGESTION_REASON_MET_ON_PLAN');

  /// The caller and this person follow each other.
  static const MessageSuggestionReason MESSAGE_SUGGESTION_REASON_MUTUAL_FOLLOW =
      MessageSuggestionReason._(
          3, _omitEnumNames ? '' : 'MESSAGE_SUGGESTION_REASON_MUTUAL_FOLLOW');

  /// A member of a community the caller joined; community_id and community_name are set.
  static const MessageSuggestionReason
      MESSAGE_SUGGESTION_REASON_COMMUNITY_MEMBER = MessageSuggestionReason._(4,
          _omitEnumNames ? '' : 'MESSAGE_SUGGESTION_REASON_COMMUNITY_MEMBER');

  static const $core.List<MessageSuggestionReason> values =
      <MessageSuggestionReason>[
    MESSAGE_SUGGESTION_REASON_UNSPECIFIED,
    MESSAGE_SUGGESTION_REASON_RECENT_CONVERSATION,
    MESSAGE_SUGGESTION_REASON_MET_ON_PLAN,
    MESSAGE_SUGGESTION_REASON_MUTUAL_FOLLOW,
    MESSAGE_SUGGESTION_REASON_COMMUNITY_MEMBER,
  ];

  static final $core.List<MessageSuggestionReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static MessageSuggestionReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MessageSuggestionReason._(super.value, super.name);
}

/// Order of a ListEpochMessages listing.
class EpochMessageOrder extends $pb.ProtobufEnum {
  /// Message-id order (not time order): the original behaviour, a completeness set only.
  static const EpochMessageOrder EPOCH_MESSAGE_ORDER_UNSPECIFIED =
      EpochMessageOrder._(
          0, _omitEnumNames ? '' : 'EPOCH_MESSAGE_ORDER_UNSPECIFIED');

  /// created_at ascending, then message id ascending: oldest first (the reverse of ListMessages), resumable.
  static const EpochMessageOrder EPOCH_MESSAGE_ORDER_CREATED_AT =
      EpochMessageOrder._(
          1, _omitEnumNames ? '' : 'EPOCH_MESSAGE_ORDER_CREATED_AT');

  static const $core.List<EpochMessageOrder> values = <EpochMessageOrder>[
    EPOCH_MESSAGE_ORDER_UNSPECIFIED,
    EPOCH_MESSAGE_ORDER_CREATED_AT,
  ];

  static final $core.List<EpochMessageOrder?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static EpochMessageOrder? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EpochMessageOrder._(super.value, super.name);
}

/// What a group system line records. TEXT is an ordinary message.
class GroupEventKind extends $pb.ProtobufEnum {
  static const GroupEventKind GROUP_EVENT_KIND_UNSPECIFIED =
      GroupEventKind._(0, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_UNSPECIFIED');
  static const GroupEventKind GROUP_EVENT_KIND_TEXT =
      GroupEventKind._(1, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_TEXT');
  static const GroupEventKind GROUP_EVENT_KIND_CREATED =
      GroupEventKind._(2, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_CREATED');
  static const GroupEventKind GROUP_EVENT_KIND_RENAMED =
      GroupEventKind._(3, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_RENAMED');
  static const GroupEventKind GROUP_EVENT_KIND_MEMBERS_ADDED = GroupEventKind._(
      4, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_MEMBERS_ADDED');
  static const GroupEventKind GROUP_EVENT_KIND_MEMBER_REMOVED =
      GroupEventKind._(
          5, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_MEMBER_REMOVED');
  static const GroupEventKind GROUP_EVENT_KIND_MEMBER_LEFT =
      GroupEventKind._(6, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_MEMBER_LEFT');
  static const GroupEventKind GROUP_EVENT_KIND_ADMIN_GRANTED = GroupEventKind._(
      7, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_ADMIN_GRANTED');
  static const GroupEventKind GROUP_EVENT_KIND_ADMIN_REVOKED = GroupEventKind._(
      8, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_ADMIN_REVOKED');

  /// The description changed (the text is in Group.description, not in the line).
  static const GroupEventKind GROUP_EVENT_KIND_DESCRIPTION_CHANGED =
      GroupEventKind._(
          9, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_DESCRIPTION_CHANGED');

  /// info_admins_only was turned on (INFO_LOCKED) or off (INFO_UNLOCKED).
  static const GroupEventKind GROUP_EVENT_KIND_INFO_LOCKED = GroupEventKind._(
      10, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_INFO_LOCKED');
  static const GroupEventKind GROUP_EVENT_KIND_INFO_UNLOCKED = GroupEventKind._(
      11, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_INFO_UNLOCKED');

  /// An admin reset the group's encryption (ResetGroupEncryption): messages after this line use new keys.
  static const GroupEventKind GROUP_EVENT_KIND_ENCRYPTION_RESET =
      GroupEventKind._(
          12, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_ENCRYPTION_RESET');

  /// The group's plan was chosen, changed or taken off (Group.beacon_id says which it is now).
  static const GroupEventKind GROUP_EVENT_KIND_PLAN_CHANGED = GroupEventKind._(
      13, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_PLAN_CHANGED');

  /// The group's photo was set, changed or removed (Group.avatar_url says which it is now).
  static const GroupEventKind GROUP_EVENT_KIND_PHOTO_CHANGED = GroupEventKind._(
      14, _omitEnumNames ? '' : 'GROUP_EVENT_KIND_PHOTO_CHANGED');

  static const $core.List<GroupEventKind> values = <GroupEventKind>[
    GROUP_EVENT_KIND_UNSPECIFIED,
    GROUP_EVENT_KIND_TEXT,
    GROUP_EVENT_KIND_CREATED,
    GROUP_EVENT_KIND_RENAMED,
    GROUP_EVENT_KIND_MEMBERS_ADDED,
    GROUP_EVENT_KIND_MEMBER_REMOVED,
    GROUP_EVENT_KIND_MEMBER_LEFT,
    GROUP_EVENT_KIND_ADMIN_GRANTED,
    GROUP_EVENT_KIND_ADMIN_REVOKED,
    GROUP_EVENT_KIND_DESCRIPTION_CHANGED,
    GROUP_EVENT_KIND_INFO_LOCKED,
    GROUP_EVENT_KIND_INFO_UNLOCKED,
    GROUP_EVENT_KIND_ENCRYPTION_RESET,
    GROUP_EVENT_KIND_PLAN_CHANGED,
    GROUP_EVENT_KIND_PHOTO_CHANGED,
  ];

  static final $core.List<GroupEventKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 14);
  static GroupEventKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const GroupEventKind._(super.value, super.name);
}

class GroupEncryption extends $pb.ProtobufEnum {
  static const GroupEncryption GROUP_ENCRYPTION_UNSPECIFIED = GroupEncryption._(
      0, _omitEnumNames ? '' : 'GROUP_ENCRYPTION_UNSPECIFIED');

  /// Plaintext: the server holds the text.
  static const GroupEncryption GROUP_ENCRYPTION_NONE =
      GroupEncryption._(1, _omitEnumNames ? '' : 'GROUP_ENCRYPTION_NONE');

  /// End-to-end encrypted with MLS.
  static const GroupEncryption GROUP_ENCRYPTION_MLS =
      GroupEncryption._(2, _omitEnumNames ? '' : 'GROUP_ENCRYPTION_MLS');

  static const $core.List<GroupEncryption> values = <GroupEncryption>[
    GROUP_ENCRYPTION_UNSPECIFIED,
    GROUP_ENCRYPTION_NONE,
    GROUP_ENCRYPTION_MLS,
  ];

  static final $core.List<GroupEncryption?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static GroupEncryption? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const GroupEncryption._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
