// This is a generated file - do not edit.
//
// Generated from dzeroth/messaging/v1/messaging.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pbjson.dart'
    as $0;

import '../../common/v1/common.pbjson.dart' as $1;
import '../../posts/v1/posts.pbjson.dart' as $2;
import '../../stories/v1/stories.pbjson.dart' as $4;

@$core.Deprecated('Use conversationKindDescriptor instead')
const ConversationKind$json = {
  '1': 'ConversationKind',
  '2': [
    {'1': 'CONVERSATION_KIND_UNSPECIFIED', '2': 0},
    {'1': 'CONVERSATION_KIND_DIRECT', '2': 1},
  ],
};

/// Descriptor for `ConversationKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List conversationKindDescriptor = $convert.base64Decode(
    'ChBDb252ZXJzYXRpb25LaW5kEiEKHUNPTlZFUlNBVElPTl9LSU5EX1VOU1BFQ0lGSUVEEAASHA'
    'oYQ09OVkVSU0FUSU9OX0tJTkRfRElSRUNUEAE=');

@$core.Deprecated('Use conversationStateDescriptor instead')
const ConversationState$json = {
  '1': 'ConversationState',
  '2': [
    {'1': 'CONVERSATION_STATE_UNSPECIFIED', '2': 0},
    {'1': 'CONVERSATION_STATE_REQUEST', '2': 1},
    {'1': 'CONVERSATION_STATE_ACCEPTED', '2': 2},
  ],
};

/// Descriptor for `ConversationState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List conversationStateDescriptor = $convert.base64Decode(
    'ChFDb252ZXJzYXRpb25TdGF0ZRIiCh5DT05WRVJTQVRJT05fU1RBVEVfVU5TUEVDSUZJRUQQAB'
    'IeChpDT05WRVJTQVRJT05fU1RBVEVfUkVRVUVTVBABEh8KG0NPTlZFUlNBVElPTl9TVEFURV9B'
    'Q0NFUFRFRBAC');

@$core.Deprecated('Use folderDescriptor instead')
const Folder$json = {
  '1': 'Folder',
  '2': [
    {'1': 'FOLDER_UNSPECIFIED', '2': 0},
    {'1': 'FOLDER_INBOX', '2': 1},
    {'1': 'FOLDER_REQUESTS', '2': 2},
    {'1': 'FOLDER_ARCHIVED', '2': 3},
  ],
};

/// Descriptor for `Folder`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List folderDescriptor = $convert.base64Decode(
    'CgZGb2xkZXISFgoSRk9MREVSX1VOU1BFQ0lGSUVEEAASEAoMRk9MREVSX0lOQk9YEAESEwoPRk'
    '9MREVSX1JFUVVFU1RTEAISEwoPRk9MREVSX0FSQ0hJVkVEEAM=');

@$core.Deprecated('Use chatMuteDescriptor instead')
const ChatMute$json = {
  '1': 'ChatMute',
  '2': [
    {'1': 'CHAT_MUTE_UNSPECIFIED', '2': 0},
    {'1': 'CHAT_MUTE_OFF', '2': 1},
    {'1': 'CHAT_MUTE_8_HOURS', '2': 2},
    {'1': 'CHAT_MUTE_1_WEEK', '2': 3},
    {'1': 'CHAT_MUTE_ALWAYS', '2': 4},
  ],
};

/// Descriptor for `ChatMute`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List chatMuteDescriptor = $convert.base64Decode(
    'CghDaGF0TXV0ZRIZChVDSEFUX01VVEVfVU5TUEVDSUZJRUQQABIRCg1DSEFUX01VVEVfT0ZGEA'
    'ESFQoRQ0hBVF9NVVRFXzhfSE9VUlMQAhIUChBDSEFUX01VVEVfMV9XRUVLEAMSFAoQQ0hBVF9N'
    'VVRFX0FMV0FZUxAE');

@$core.Deprecated('Use conversationEncryptionDescriptor instead')
const ConversationEncryption$json = {
  '1': 'ConversationEncryption',
  '2': [
    {'1': 'CONVERSATION_ENCRYPTION_UNSPECIFIED', '2': 0},
    {'1': 'CONVERSATION_ENCRYPTION_NONE', '2': 1},
    {'1': 'CONVERSATION_ENCRYPTION_MLS', '2': 2},
  ],
};

/// Descriptor for `ConversationEncryption`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List conversationEncryptionDescriptor = $convert.base64Decode(
    'ChZDb252ZXJzYXRpb25FbmNyeXB0aW9uEicKI0NPTlZFUlNBVElPTl9FTkNSWVBUSU9OX1VOU1'
    'BFQ0lGSUVEEAASIAocQ09OVkVSU0FUSU9OX0VOQ1JZUFRJT05fTk9ORRABEh8KG0NPTlZFUlNB'
    'VElPTl9FTkNSWVBUSU9OX01MUxAC');

@$core.Deprecated('Use messageStateDescriptor instead')
const MessageState$json = {
  '1': 'MessageState',
  '2': [
    {'1': 'MESSAGE_STATE_UNSPECIFIED', '2': 0},
    {'1': 'MESSAGE_STATE_VISIBLE', '2': 1},
    {'1': 'MESSAGE_STATE_DELETED_ACCOUNT', '2': 2},
    {'1': 'MESSAGE_STATE_REMOVED', '2': 3},
  ],
};

/// Descriptor for `MessageState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List messageStateDescriptor = $convert.base64Decode(
    'CgxNZXNzYWdlU3RhdGUSHQoZTUVTU0FHRV9TVEFURV9VTlNQRUNJRklFRBAAEhkKFU1FU1NBR0'
    'VfU1RBVEVfVklTSUJMRRABEiEKHU1FU1NBR0VfU1RBVEVfREVMRVRFRF9BQ0NPVU5UEAISGQoV'
    'TUVTU0FHRV9TVEFURV9SRU1PVkVEEAM=');

@$core.Deprecated('Use messageContentTypeDescriptor instead')
const MessageContentType$json = {
  '1': 'MessageContentType',
  '2': [
    {'1': 'MESSAGE_CONTENT_TYPE_UNSPECIFIED', '2': 0},
    {'1': 'MESSAGE_CONTENT_TYPE_TEXT', '2': 1},
    {'1': 'MESSAGE_CONTENT_TYPE_MEDIA', '2': 2},
    {'1': 'MESSAGE_CONTENT_TYPE_DELETE', '2': 3},
    {'1': 'MESSAGE_CONTENT_TYPE_EDIT', '2': 4},
    {'1': 'MESSAGE_CONTENT_TYPE_RECEIPT', '2': 5},
    {'1': 'MESSAGE_CONTENT_TYPE_TTL_UPDATE', '2': 6},
    {'1': 'MESSAGE_CONTENT_TYPE_REACTION', '2': 7},
    {'1': 'MESSAGE_CONTENT_TYPE_ATTACHMENTS', '2': 8},
    {'1': 'MESSAGE_CONTENT_TYPE_PIN', '2': 64},
  ],
};

/// Descriptor for `MessageContentType`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List messageContentTypeDescriptor = $convert.base64Decode(
    'ChJNZXNzYWdlQ29udGVudFR5cGUSJAogTUVTU0FHRV9DT05URU5UX1RZUEVfVU5TUEVDSUZJRU'
    'QQABIdChlNRVNTQUdFX0NPTlRFTlRfVFlQRV9URVhUEAESHgoaTUVTU0FHRV9DT05URU5UX1RZ'
    'UEVfTUVESUEQAhIfChtNRVNTQUdFX0NPTlRFTlRfVFlQRV9ERUxFVEUQAxIdChlNRVNTQUdFX0'
    'NPTlRFTlRfVFlQRV9FRElUEAQSIAocTUVTU0FHRV9DT05URU5UX1RZUEVfUkVDRUlQVBAFEiMK'
    'H01FU1NBR0VfQ09OVEVOVF9UWVBFX1RUTF9VUERBVEUQBhIhCh1NRVNTQUdFX0NPTlRFTlRfVF'
    'lQRV9SRUFDVElPThAHEiQKIE1FU1NBR0VfQ09OVEVOVF9UWVBFX0FUVEFDSE1FTlRTEAgSHAoY'
    'TUVTU0FHRV9DT05URU5UX1RZUEVfUElOEEA=');

@$core.Deprecated('Use messageAttachmentKindDescriptor instead')
const MessageAttachmentKind$json = {
  '1': 'MessageAttachmentKind',
  '2': [
    {'1': 'MESSAGE_ATTACHMENT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'MESSAGE_ATTACHMENT_KIND_IMAGE', '2': 1},
    {'1': 'MESSAGE_ATTACHMENT_KIND_VIDEO', '2': 2},
    {'1': 'MESSAGE_ATTACHMENT_KIND_VOICE', '2': 3},
    {'1': 'MESSAGE_ATTACHMENT_KIND_FILE', '2': 4},
  ],
};

/// Descriptor for `MessageAttachmentKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List messageAttachmentKindDescriptor = $convert.base64Decode(
    'ChVNZXNzYWdlQXR0YWNobWVudEtpbmQSJwojTUVTU0FHRV9BVFRBQ0hNRU5UX0tJTkRfVU5TUE'
    'VDSUZJRUQQABIhCh1NRVNTQUdFX0FUVEFDSE1FTlRfS0lORF9JTUFHRRABEiEKHU1FU1NBR0Vf'
    'QVRUQUNITUVOVF9LSU5EX1ZJREVPEAISIQodTUVTU0FHRV9BVFRBQ0hNRU5UX0tJTkRfVk9JQ0'
    'UQAxIgChxNRVNTQUdFX0FUVEFDSE1FTlRfS0lORF9GSUxFEAQ=');

@$core.Deprecated('Use messageReceiptKindDescriptor instead')
const MessageReceiptKind$json = {
  '1': 'MessageReceiptKind',
  '2': [
    {'1': 'MESSAGE_RECEIPT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'MESSAGE_RECEIPT_KIND_DELIVERED', '2': 1},
    {'1': 'MESSAGE_RECEIPT_KIND_READ', '2': 2},
  ],
};

/// Descriptor for `MessageReceiptKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List messageReceiptKindDescriptor = $convert.base64Decode(
    'ChJNZXNzYWdlUmVjZWlwdEtpbmQSJAogTUVTU0FHRV9SRUNFSVBUX0tJTkRfVU5TUEVDSUZJRU'
    'QQABIiCh5NRVNTQUdFX1JFQ0VJUFRfS0lORF9ERUxJVkVSRUQQARIdChlNRVNTQUdFX1JFQ0VJ'
    'UFRfS0lORF9SRUFEEAI=');

@$core.Deprecated('Use messageSuggestionReasonDescriptor instead')
const MessageSuggestionReason$json = {
  '1': 'MessageSuggestionReason',
  '2': [
    {'1': 'MESSAGE_SUGGESTION_REASON_UNSPECIFIED', '2': 0},
    {'1': 'MESSAGE_SUGGESTION_REASON_RECENT_CONVERSATION', '2': 1},
    {'1': 'MESSAGE_SUGGESTION_REASON_MET_ON_PLAN', '2': 2},
    {'1': 'MESSAGE_SUGGESTION_REASON_MUTUAL_FOLLOW', '2': 3},
    {'1': 'MESSAGE_SUGGESTION_REASON_COMMUNITY_MEMBER', '2': 4},
  ],
};

/// Descriptor for `MessageSuggestionReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List messageSuggestionReasonDescriptor = $convert.base64Decode(
    'ChdNZXNzYWdlU3VnZ2VzdGlvblJlYXNvbhIpCiVNRVNTQUdFX1NVR0dFU1RJT05fUkVBU09OX1'
    'VOU1BFQ0lGSUVEEAASMQotTUVTU0FHRV9TVUdHRVNUSU9OX1JFQVNPTl9SRUNFTlRfQ09OVkVS'
    'U0FUSU9OEAESKQolTUVTU0FHRV9TVUdHRVNUSU9OX1JFQVNPTl9NRVRfT05fUExBThACEisKJ0'
    '1FU1NBR0VfU1VHR0VTVElPTl9SRUFTT05fTVVUVUFMX0ZPTExPVxADEi4KKk1FU1NBR0VfU1VH'
    'R0VTVElPTl9SRUFTT05fQ09NTVVOSVRZX01FTUJFUhAE');

@$core.Deprecated('Use epochMessageOrderDescriptor instead')
const EpochMessageOrder$json = {
  '1': 'EpochMessageOrder',
  '2': [
    {'1': 'EPOCH_MESSAGE_ORDER_UNSPECIFIED', '2': 0},
    {'1': 'EPOCH_MESSAGE_ORDER_CREATED_AT', '2': 1},
  ],
};

/// Descriptor for `EpochMessageOrder`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List epochMessageOrderDescriptor = $convert.base64Decode(
    'ChFFcG9jaE1lc3NhZ2VPcmRlchIjCh9FUE9DSF9NRVNTQUdFX09SREVSX1VOU1BFQ0lGSUVEEA'
    'ASIgoeRVBPQ0hfTUVTU0FHRV9PUkRFUl9DUkVBVEVEX0FUEAE=');

@$core.Deprecated('Use groupEventKindDescriptor instead')
const GroupEventKind$json = {
  '1': 'GroupEventKind',
  '2': [
    {'1': 'GROUP_EVENT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'GROUP_EVENT_KIND_TEXT', '2': 1},
    {'1': 'GROUP_EVENT_KIND_CREATED', '2': 2},
    {'1': 'GROUP_EVENT_KIND_RENAMED', '2': 3},
    {'1': 'GROUP_EVENT_KIND_MEMBERS_ADDED', '2': 4},
    {'1': 'GROUP_EVENT_KIND_MEMBER_REMOVED', '2': 5},
    {'1': 'GROUP_EVENT_KIND_MEMBER_LEFT', '2': 6},
    {'1': 'GROUP_EVENT_KIND_ADMIN_GRANTED', '2': 7},
    {'1': 'GROUP_EVENT_KIND_ADMIN_REVOKED', '2': 8},
    {'1': 'GROUP_EVENT_KIND_DESCRIPTION_CHANGED', '2': 9},
    {'1': 'GROUP_EVENT_KIND_INFO_LOCKED', '2': 10},
    {'1': 'GROUP_EVENT_KIND_INFO_UNLOCKED', '2': 11},
    {'1': 'GROUP_EVENT_KIND_ENCRYPTION_RESET', '2': 12},
    {'1': 'GROUP_EVENT_KIND_PLAN_CHANGED', '2': 13},
    {'1': 'GROUP_EVENT_KIND_PHOTO_CHANGED', '2': 14},
  ],
};

/// Descriptor for `GroupEventKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List groupEventKindDescriptor = $convert.base64Decode(
    'Cg5Hcm91cEV2ZW50S2luZBIgChxHUk9VUF9FVkVOVF9LSU5EX1VOU1BFQ0lGSUVEEAASGQoVR1'
    'JPVVBfRVZFTlRfS0lORF9URVhUEAESHAoYR1JPVVBfRVZFTlRfS0lORF9DUkVBVEVEEAISHAoY'
    'R1JPVVBfRVZFTlRfS0lORF9SRU5BTUVEEAMSIgoeR1JPVVBfRVZFTlRfS0lORF9NRU1CRVJTX0'
    'FEREVEEAQSIwofR1JPVVBfRVZFTlRfS0lORF9NRU1CRVJfUkVNT1ZFRBAFEiAKHEdST1VQX0VW'
    'RU5UX0tJTkRfTUVNQkVSX0xFRlQQBhIiCh5HUk9VUF9FVkVOVF9LSU5EX0FETUlOX0dSQU5URU'
    'QQBxIiCh5HUk9VUF9FVkVOVF9LSU5EX0FETUlOX1JFVk9LRUQQCBIoCiRHUk9VUF9FVkVOVF9L'
    'SU5EX0RFU0NSSVBUSU9OX0NIQU5HRUQQCRIgChxHUk9VUF9FVkVOVF9LSU5EX0lORk9fTE9DS0'
    'VEEAoSIgoeR1JPVVBfRVZFTlRfS0lORF9JTkZPX1VOTE9DS0VEEAsSJQohR1JPVVBfRVZFTlRf'
    'S0lORF9FTkNSWVBUSU9OX1JFU0VUEAwSIQodR1JPVVBfRVZFTlRfS0lORF9QTEFOX0NIQU5HRU'
    'QQDRIiCh5HUk9VUF9FVkVOVF9LSU5EX1BIT1RPX0NIQU5HRUQQDg==');

@$core.Deprecated('Use groupEncryptionDescriptor instead')
const GroupEncryption$json = {
  '1': 'GroupEncryption',
  '2': [
    {'1': 'GROUP_ENCRYPTION_UNSPECIFIED', '2': 0},
    {'1': 'GROUP_ENCRYPTION_NONE', '2': 1},
    {'1': 'GROUP_ENCRYPTION_MLS', '2': 2},
  ],
};

/// Descriptor for `GroupEncryption`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List groupEncryptionDescriptor = $convert.base64Decode(
    'Cg9Hcm91cEVuY3J5cHRpb24SIAocR1JPVVBfRU5DUllQVElPTl9VTlNQRUNJRklFRBAAEhkKFU'
    'dST1VQX0VOQ1JZUFRJT05fTk9ORRABEhgKFEdST1VQX0VOQ1JZUFRJT05fTUxTEAI=');

@$core.Deprecated('Use chatSettingsDescriptor instead')
const ChatSettings$json = {
  '1': 'ChatSettings',
  '2': [
    {'1': 'pinned', '3': 1, '4': 1, '5': 8, '10': 'pinned'},
    {'1': 'archived', '3': 2, '4': 1, '5': 8, '10': 'archived'},
    {'1': 'muted', '3': 3, '4': 1, '5': 8, '10': 'muted'},
    {
      '1': 'muted_until',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'mutedUntil'
    },
  ],
};

/// Descriptor for `ChatSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List chatSettingsDescriptor = $convert.base64Decode(
    'CgxDaGF0U2V0dGluZ3MSFgoGcGlubmVkGAEgASgIUgZwaW5uZWQSGgoIYXJjaGl2ZWQYAiABKA'
    'hSCGFyY2hpdmVkEhQKBW11dGVkGAMgASgIUgVtdXRlZBI7CgttdXRlZF91bnRpbBgEIAEoCzIa'
    'Lmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCm11dGVkVW50aWw=');

@$core.Deprecated('Use conversationDescriptor instead')
const Conversation$json = {
  '1': 'Conversation',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.ConversationKind',
      '10': 'kind'
    },
    {
      '1': 'peer',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'peer'
    },
    {
      '1': 'state',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.ConversationState',
      '10': 'state'
    },
    {
      '1': 'folder',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.Folder',
      '10': 'folder'
    },
    {
      '1': 'last_message',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessagePreview',
      '10': 'lastMessage'
    },
    {'1': 'unread_count', '3': 7, '4': 1, '5': 3, '10': 'unreadCount'},
    {'1': 'can_reply', '3': 8, '4': 1, '5': 8, '10': 'canReply'},
    {'1': 'silent', '3': 9, '4': 1, '5': 8, '10': 'silent'},
    {
      '1': 'updated_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
    {
      '1': 'peer_read_at',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'peerReadAt'
    },
    {
      '1': 'encryption',
      '3': 12,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.ConversationEncryption',
      '10': 'encryption'
    },
    {'1': 'mls_generation', '3': 13, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 14, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'message_ttl_seconds',
      '3': 15,
      '4': 1,
      '5': 3,
      '10': 'messageTtlSeconds'
    },
    {
      '1': 'settings',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.ChatSettings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `Conversation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List conversationDescriptor = $convert.base64Decode(
    'CgxDb252ZXJzYXRpb24SDgoCaWQYASABKAlSAmlkEjoKBGtpbmQYAiABKA4yJi5kemVyb3RoLm'
    '1lc3NhZ2luZy52MS5Db252ZXJzYXRpb25LaW5kUgRraW5kEjUKBHBlZXIYAyABKAsyIS5kemVy'
    'b3RoLmNvbW1vbi52MS5BdXRob3JTbmFwc2hvdFIEcGVlchI9CgVzdGF0ZRgEIAEoDjInLmR6ZX'
    'JvdGgubWVzc2FnaW5nLnYxLkNvbnZlcnNhdGlvblN0YXRlUgVzdGF0ZRI0CgZmb2xkZXIYBSAB'
    'KA4yHC5kemVyb3RoLm1lc3NhZ2luZy52MS5Gb2xkZXJSBmZvbGRlchJHCgxsYXN0X21lc3NhZ2'
    'UYBiABKAsyJC5kemVyb3RoLm1lc3NhZ2luZy52MS5NZXNzYWdlUHJldmlld1ILbGFzdE1lc3Nh'
    'Z2USIQoMdW5yZWFkX2NvdW50GAcgASgDUgt1bnJlYWRDb3VudBIbCgljYW5fcmVwbHkYCCABKA'
    'hSCGNhblJlcGx5EhYKBnNpbGVudBgJIAEoCFIGc2lsZW50EjkKCnVwZGF0ZWRfYXQYCiABKAsy'
    'Gi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgl1cGRhdGVkQXQSPAoMcGVlcl9yZWFkX2F0GA'
    'sgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKcGVlclJlYWRBdBJMCgplbmNyeXB0'
    'aW9uGAwgASgOMiwuZHplcm90aC5tZXNzYWdpbmcudjEuQ29udmVyc2F0aW9uRW5jcnlwdGlvbl'
    'IKZW5jcnlwdGlvbhIlCg5tbHNfZ2VuZXJhdGlvbhgNIAEoBFINbWxzR2VuZXJhdGlvbhIbCglt'
    'bHNfZXBvY2gYDiABKARSCG1sc0Vwb2NoEi4KE21lc3NhZ2VfdHRsX3NlY29uZHMYDyABKANSEW'
    '1lc3NhZ2VUdGxTZWNvbmRzEj4KCHNldHRpbmdzGBAgASgLMiIuZHplcm90aC5tZXNzYWdpbmcu'
    'djEuQ2hhdFNldHRpbmdzUghzZXR0aW5ncw==');

@$core.Deprecated('Use messagePreviewDescriptor instead')
const MessagePreview$json = {
  '1': 'MessagePreview',
  '2': [
    {'1': 'snippet', '3': 1, '4': 1, '5': 9, '10': 'snippet'},
    {'1': 'from_self', '3': 2, '4': 1, '5': 8, '10': 'fromSelf'},
    {
      '1': 'state',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageState',
      '10': 'state'
    },
    {
      '1': 'created_at',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'shared_post', '3': 5, '4': 1, '5': 8, '10': 'sharedPost'},
    {'1': 'encrypted', '3': 6, '4': 1, '5': 8, '10': 'encrypted'},
  ],
};

/// Descriptor for `MessagePreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messagePreviewDescriptor = $convert.base64Decode(
    'Cg5NZXNzYWdlUHJldmlldxIYCgdzbmlwcGV0GAEgASgJUgdzbmlwcGV0EhsKCWZyb21fc2VsZh'
    'gCIAEoCFIIZnJvbVNlbGYSOAoFc3RhdGUYAyABKA4yIi5kemVyb3RoLm1lc3NhZ2luZy52MS5N'
    'ZXNzYWdlU3RhdGVSBXN0YXRlEjkKCmNyZWF0ZWRfYXQYBCABKAsyGi5nb29nbGUucHJvdG9idW'
    'YuVGltZXN0YW1wUgljcmVhdGVkQXQSHwoLc2hhcmVkX3Bvc3QYBSABKAhSCnNoYXJlZFBvc3QS'
    'HAoJZW5jcnlwdGVkGAYgASgIUgllbmNyeXB0ZWQ=');

@$core.Deprecated('Use messageDescriptor instead')
const Message$json = {
  '1': 'Message',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'from_self', '3': 3, '4': 1, '5': 8, '10': 'fromSelf'},
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
    {
      '1': 'state',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageState',
      '10': 'state'
    },
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'shared_post',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.posts.v1.EmbeddedPost',
      '10': 'sharedPost'
    },
    {'1': 'ciphertext', '3': 9, '4': 1, '5': 12, '10': 'ciphertext'},
    {'1': 'mls_generation', '3': 10, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 11, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'report_commitment',
      '3': 12,
      '4': 1,
      '5': 12,
      '10': 'reportCommitment'
    },
    {
      '1': 'ciphertext_removed',
      '3': 13,
      '4': 1,
      '5': 8,
      '10': 'ciphertextRemoved'
    },
    {'1': 'text_removed', '3': 14, '4': 1, '5': 8, '10': 'textRemoved'},
    {
      '1': 'edited_at',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'editedAt'
    },
    {
      '1': 'expires_at',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
    {'1': 'unsent', '3': 17, '4': 1, '5': 8, '10': 'unsent'},
    {'1': 'control_message', '3': 18, '4': 1, '5': 8, '10': 'controlMessage'},
  ],
  '9': [
    {'1': 7, '2': 8},
  ],
};

/// Descriptor for `Message`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageDescriptor = $convert.base64Decode(
    'CgdNZXNzYWdlEg4KAmlkGAEgASgJUgJpZBInCg9jb252ZXJzYXRpb25faWQYAiABKAlSDmNvbn'
    'ZlcnNhdGlvbklkEhsKCWZyb21fc2VsZhgDIAEoCFIIZnJvbVNlbGYSEgoEdGV4dBgEIAEoCVIE'
    'dGV4dBI4CgVzdGF0ZRgFIAEoDjIiLmR6ZXJvdGgubWVzc2FnaW5nLnYxLk1lc3NhZ2VTdGF0ZV'
    'IFc3RhdGUSOQoKY3JlYXRlZF9hdBgGIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBS'
    'CWNyZWF0ZWRBdBI/CgtzaGFyZWRfcG9zdBgIIAEoCzIeLmR6ZXJvdGgucG9zdHMudjEuRW1iZW'
    'RkZWRQb3N0UgpzaGFyZWRQb3N0Eh4KCmNpcGhlcnRleHQYCSABKAxSCmNpcGhlcnRleHQSJQoO'
    'bWxzX2dlbmVyYXRpb24YCiABKARSDW1sc0dlbmVyYXRpb24SGwoJbWxzX2Vwb2NoGAsgASgEUg'
    'htbHNFcG9jaBIrChFyZXBvcnRfY29tbWl0bWVudBgMIAEoDFIQcmVwb3J0Q29tbWl0bWVudBIt'
    'ChJjaXBoZXJ0ZXh0X3JlbW92ZWQYDSABKAhSEWNpcGhlcnRleHRSZW1vdmVkEiEKDHRleHRfcm'
    'Vtb3ZlZBgOIAEoCFILdGV4dFJlbW92ZWQSNwoJZWRpdGVkX2F0GA8gASgLMhouZ29vZ2xlLnBy'
    'b3RvYnVmLlRpbWVzdGFtcFIIZWRpdGVkQXQSOQoKZXhwaXJlc19hdBgQIAEoCzIaLmdvb2dsZS'
    '5wcm90b2J1Zi5UaW1lc3RhbXBSCWV4cGlyZXNBdBIWCgZ1bnNlbnQYESABKAhSBnVuc2VudBIn'
    'Cg9jb250cm9sX21lc3NhZ2UYEiABKAhSDmNvbnRyb2xNZXNzYWdlSgQIBxAI');

@$core.Deprecated('Use messageContentDescriptor instead')
const MessageContent$json = {
  '1': 'MessageContent',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '10': 'text'},
    {'1': 'shared_post_id', '3': 2, '4': 1, '5': 9, '10': 'sharedPostId'},
    {'1': 'report_key', '3': 3, '4': 1, '5': 12, '10': 'reportKey'},
    {
      '1': 'reply_to_message_id',
      '3': 4,
      '4': 1,
      '5': 9,
      '10': 'replyToMessageId'
    },
    {
      '1': 'reaction',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageReaction',
      '10': 'reaction'
    },
    {
      '1': 'edit',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageEdit',
      '10': 'edit'
    },
    {
      '1': 'delete',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageDelete',
      '10': 'delete'
    },
    {'1': 'schema_version', '3': 8, '4': 1, '5': 13, '10': 'schemaVersion'},
    {
      '1': 'type',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageContentType',
      '10': 'type'
    },
    {'1': 'ttl_seconds', '3': 10, '4': 1, '5': 3, '10': 'ttlSeconds'},
    {
      '1': 'expires_at_unix_ms',
      '3': 11,
      '4': 1,
      '5': 3,
      '10': 'expiresAtUnixMs'
    },
    {
      '1': 'receipt',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageReceipt',
      '10': 'receipt'
    },
    {
      '1': 'ttl_update',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageTtlUpdate',
      '10': 'ttlUpdate'
    },
    {
      '1': 'media',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageMedia',
      '10': 'media'
    },
    {'1': 'forwarded', '3': 15, '4': 1, '5': 8, '10': 'forwarded'},
    {
      '1': 'pin',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessagePin',
      '10': 'pin'
    },
    {
      '1': 'attachments',
      '3': 17,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageAttachment',
      '10': 'attachments'
    },
  ],
};

/// Descriptor for `MessageContent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageContentDescriptor = $convert.base64Decode(
    'Cg5NZXNzYWdlQ29udGVudBISCgR0ZXh0GAEgASgJUgR0ZXh0EiQKDnNoYXJlZF9wb3N0X2lkGA'
    'IgASgJUgxzaGFyZWRQb3N0SWQSHQoKcmVwb3J0X2tleRgDIAEoDFIJcmVwb3J0S2V5Ei0KE3Jl'
    'cGx5X3RvX21lc3NhZ2VfaWQYBCABKAlSEHJlcGx5VG9NZXNzYWdlSWQSQQoIcmVhY3Rpb24YBS'
    'ABKAsyJS5kemVyb3RoLm1lc3NhZ2luZy52MS5NZXNzYWdlUmVhY3Rpb25SCHJlYWN0aW9uEjUK'
    'BGVkaXQYBiABKAsyIS5kemVyb3RoLm1lc3NhZ2luZy52MS5NZXNzYWdlRWRpdFIEZWRpdBI7Cg'
    'ZkZWxldGUYByABKAsyIy5kemVyb3RoLm1lc3NhZ2luZy52MS5NZXNzYWdlRGVsZXRlUgZkZWxl'
    'dGUSJQoOc2NoZW1hX3ZlcnNpb24YCCABKA1SDXNjaGVtYVZlcnNpb24SPAoEdHlwZRgJIAEoDj'
    'IoLmR6ZXJvdGgubWVzc2FnaW5nLnYxLk1lc3NhZ2VDb250ZW50VHlwZVIEdHlwZRIfCgt0dGxf'
    'c2Vjb25kcxgKIAEoA1IKdHRsU2Vjb25kcxIrChJleHBpcmVzX2F0X3VuaXhfbXMYCyABKANSD2'
    'V4cGlyZXNBdFVuaXhNcxI+CgdyZWNlaXB0GAwgASgLMiQuZHplcm90aC5tZXNzYWdpbmcudjEu'
    'TWVzc2FnZVJlY2VpcHRSB3JlY2VpcHQSRQoKdHRsX3VwZGF0ZRgNIAEoCzImLmR6ZXJvdGgubW'
    'Vzc2FnaW5nLnYxLk1lc3NhZ2VUdGxVcGRhdGVSCXR0bFVwZGF0ZRI4CgVtZWRpYRgOIAEoCzIi'
    'LmR6ZXJvdGgubWVzc2FnaW5nLnYxLk1lc3NhZ2VNZWRpYVIFbWVkaWESHAoJZm9yd2FyZGVkGA'
    '8gASgIUglmb3J3YXJkZWQSMgoDcGluGBAgASgLMiAuZHplcm90aC5tZXNzYWdpbmcudjEuTWVz'
    'c2FnZVBpblIDcGluEkkKC2F0dGFjaG1lbnRzGBEgAygLMicuZHplcm90aC5tZXNzYWdpbmcudj'
    'EuTWVzc2FnZUF0dGFjaG1lbnRSC2F0dGFjaG1lbnRz');

@$core.Deprecated('Use messagePinDescriptor instead')
const MessagePin$json = {
  '1': 'MessagePin',
  '2': [
    {'1': 'target_message_id', '3': 1, '4': 1, '5': 9, '10': 'targetMessageId'},
    {'1': 'pinned', '3': 2, '4': 1, '5': 8, '10': 'pinned'},
  ],
};

/// Descriptor for `MessagePin`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messagePinDescriptor = $convert.base64Decode(
    'CgpNZXNzYWdlUGluEioKEXRhcmdldF9tZXNzYWdlX2lkGAEgASgJUg90YXJnZXRNZXNzYWdlSW'
    'QSFgoGcGlubmVkGAIgASgIUgZwaW5uZWQ=');

@$core.Deprecated('Use messageAttachmentDescriptor instead')
const MessageAttachment$json = {
  '1': 'MessageAttachment',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageAttachmentKind',
      '10': 'kind'
    },
    {
      '1': 'media',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageMedia',
      '10': 'media'
    },
    {'1': 'file_name', '3': 3, '4': 1, '5': 9, '10': 'fileName'},
    {'1': 'duration_ms', '3': 4, '4': 1, '5': 13, '10': 'durationMs'},
    {'1': 'waveform', '3': 5, '4': 1, '5': 12, '10': 'waveform'},
    {'1': 'poster_bytes', '3': 6, '4': 1, '5': 13, '10': 'posterBytes'},
  ],
};

/// Descriptor for `MessageAttachment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageAttachmentDescriptor = $convert.base64Decode(
    'ChFNZXNzYWdlQXR0YWNobWVudBI/CgRraW5kGAEgASgOMisuZHplcm90aC5tZXNzYWdpbmcudj'
    'EuTWVzc2FnZUF0dGFjaG1lbnRLaW5kUgRraW5kEjgKBW1lZGlhGAIgASgLMiIuZHplcm90aC5t'
    'ZXNzYWdpbmcudjEuTWVzc2FnZU1lZGlhUgVtZWRpYRIbCglmaWxlX25hbWUYAyABKAlSCGZpbG'
    'VOYW1lEh8KC2R1cmF0aW9uX21zGAQgASgNUgpkdXJhdGlvbk1zEhoKCHdhdmVmb3JtGAUgASgM'
    'Ugh3YXZlZm9ybRIhCgxwb3N0ZXJfYnl0ZXMYBiABKA1SC3Bvc3RlckJ5dGVz');

@$core.Deprecated('Use messageReceiptDescriptor instead')
const MessageReceipt$json = {
  '1': 'MessageReceipt',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageReceiptKind',
      '10': 'kind'
    },
    {'1': 'message_ids', '3': 2, '4': 3, '5': 9, '10': 'messageIds'},
    {'1': 'watermark_unix_ms', '3': 3, '4': 1, '5': 3, '10': 'watermarkUnixMs'},
  ],
};

/// Descriptor for `MessageReceipt`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageReceiptDescriptor = $convert.base64Decode(
    'Cg5NZXNzYWdlUmVjZWlwdBI8CgRraW5kGAEgASgOMiguZHplcm90aC5tZXNzYWdpbmcudjEuTW'
    'Vzc2FnZVJlY2VpcHRLaW5kUgRraW5kEh8KC21lc3NhZ2VfaWRzGAIgAygJUgptZXNzYWdlSWRz'
    'EioKEXdhdGVybWFya191bml4X21zGAMgASgDUg93YXRlcm1hcmtVbml4TXM=');

@$core.Deprecated('Use messageTtlUpdateDescriptor instead')
const MessageTtlUpdate$json = {
  '1': 'MessageTtlUpdate',
  '2': [
    {'1': 'ttl_seconds', '3': 1, '4': 1, '5': 3, '10': 'ttlSeconds'},
  ],
};

/// Descriptor for `MessageTtlUpdate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageTtlUpdateDescriptor = $convert.base64Decode(
    'ChBNZXNzYWdlVHRsVXBkYXRlEh8KC3R0bF9zZWNvbmRzGAEgASgDUgp0dGxTZWNvbmRz');

@$core.Deprecated('Use messageMediaDescriptor instead')
const MessageMedia$json = {
  '1': 'MessageMedia',
  '2': [
    {'1': 'object_id', '3': 1, '4': 1, '5': 9, '10': 'objectId'},
    {'1': 'media_key', '3': 2, '4': 1, '5': 12, '10': 'mediaKey'},
    {'1': 'nonce', '3': 3, '4': 1, '5': 12, '10': 'nonce'},
    {'1': 'mime_type', '3': 4, '4': 1, '5': 9, '10': 'mimeType'},
    {'1': 'size_bytes', '3': 5, '4': 1, '5': 3, '10': 'sizeBytes'},
    {'1': 'blurhash', '3': 6, '4': 1, '5': 9, '10': 'blurhash'},
    {'1': 'width', '3': 7, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 8, '4': 1, '5': 13, '10': 'height'},
  ],
};

/// Descriptor for `MessageMedia`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageMediaDescriptor = $convert.base64Decode(
    'CgxNZXNzYWdlTWVkaWESGwoJb2JqZWN0X2lkGAEgASgJUghvYmplY3RJZBIbCgltZWRpYV9rZX'
    'kYAiABKAxSCG1lZGlhS2V5EhQKBW5vbmNlGAMgASgMUgVub25jZRIbCgltaW1lX3R5cGUYBCAB'
    'KAlSCG1pbWVUeXBlEh0KCnNpemVfYnl0ZXMYBSABKANSCXNpemVCeXRlcxIaCghibHVyaGFzaB'
    'gGIAEoCVIIYmx1cmhhc2gSFAoFd2lkdGgYByABKA1SBXdpZHRoEhYKBmhlaWdodBgIIAEoDVIG'
    'aGVpZ2h0');

@$core.Deprecated('Use messageReactionDescriptor instead')
const MessageReaction$json = {
  '1': 'MessageReaction',
  '2': [
    {'1': 'target_message_id', '3': 1, '4': 1, '5': 9, '10': 'targetMessageId'},
    {'1': 'emoji', '3': 2, '4': 1, '5': 9, '10': 'emoji'},
    {'1': 'remove', '3': 3, '4': 1, '5': 8, '10': 'remove'},
  ],
};

/// Descriptor for `MessageReaction`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageReactionDescriptor = $convert.base64Decode(
    'Cg9NZXNzYWdlUmVhY3Rpb24SKgoRdGFyZ2V0X21lc3NhZ2VfaWQYASABKAlSD3RhcmdldE1lc3'
    'NhZ2VJZBIUCgVlbW9qaRgCIAEoCVIFZW1vamkSFgoGcmVtb3ZlGAMgASgIUgZyZW1vdmU=');

@$core.Deprecated('Use messageEditDescriptor instead')
const MessageEdit$json = {
  '1': 'MessageEdit',
  '2': [
    {'1': 'target_message_id', '3': 1, '4': 1, '5': 9, '10': 'targetMessageId'},
    {'1': 'new_text', '3': 2, '4': 1, '5': 9, '10': 'newText'},
  ],
};

/// Descriptor for `MessageEdit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageEditDescriptor = $convert.base64Decode(
    'CgtNZXNzYWdlRWRpdBIqChF0YXJnZXRfbWVzc2FnZV9pZBgBIAEoCVIPdGFyZ2V0TWVzc2FnZU'
    'lkEhkKCG5ld190ZXh0GAIgASgJUgduZXdUZXh0');

@$core.Deprecated('Use messageDeleteDescriptor instead')
const MessageDelete$json = {
  '1': 'MessageDelete',
  '2': [
    {'1': 'target_message_id', '3': 1, '4': 1, '5': 9, '10': 'targetMessageId'},
  ],
};

/// Descriptor for `MessageDelete`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageDeleteDescriptor = $convert.base64Decode(
    'Cg1NZXNzYWdlRGVsZXRlEioKEXRhcmdldF9tZXNzYWdlX2lkGAEgASgJUg90YXJnZXRNZXNzYW'
    'dlSWQ=');

@$core.Deprecated('Use sendMessageRequestDescriptor instead')
const SendMessageRequest$json = {
  '1': 'SendMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {
      '1': 'conversation_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'conversationId'
    },
    {
      '1': 'recipient_user_id',
      '3': 3,
      '4': 1,
      '5': 9,
      '8': {},
      '9': 0,
      '10': 'recipientUserId'
    },
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
    {'1': 'shared_post_id', '3': 5, '4': 1, '5': 9, '10': 'sharedPostId'},
    {'1': 'ciphertext', '3': 6, '4': 1, '5': 12, '10': 'ciphertext'},
    {'1': 'mls_generation', '3': 7, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 8, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'report_commitment',
      '3': 9,
      '4': 1,
      '5': 12,
      '10': 'reportCommitment'
    },
    {
      '1': 'mls_init',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MlsInit',
      '10': 'mlsInit'
    },
    {'1': 'control_message', '3': 11, '4': 1, '5': 8, '10': 'controlMessage'},
    {'1': 'ttl_seconds', '3': 12, '4': 1, '5': 3, '10': 'ttlSeconds'},
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `SendMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sendMessageRequestDescriptor = $convert.base64Decode(
    'ChJTZW5kTWVzc2FnZVJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRIpCg9jb252ZXJzYXRpb25faWQYAiABKAlIAFIOY29udmVyc2F0aW9uSWQSMgoRcmVj'
    'aXBpZW50X3VzZXJfaWQYAyABKAlCBOjgGAFIAFIPcmVjaXBpZW50VXNlcklkEhIKBHRleHQYBC'
    'ABKAlSBHRleHQSJAoOc2hhcmVkX3Bvc3RfaWQYBSABKAlSDHNoYXJlZFBvc3RJZBIeCgpjaXBo'
    'ZXJ0ZXh0GAYgASgMUgpjaXBoZXJ0ZXh0EiUKDm1sc19nZW5lcmF0aW9uGAcgASgEUg1tbHNHZW'
    '5lcmF0aW9uEhsKCW1sc19lcG9jaBgIIAEoBFIIbWxzRXBvY2gSKwoRcmVwb3J0X2NvbW1pdG1l'
    'bnQYCSABKAxSEHJlcG9ydENvbW1pdG1lbnQSOAoIbWxzX2luaXQYCiABKAsyHS5kemVyb3RoLm'
    '1lc3NhZ2luZy52MS5NbHNJbml0UgdtbHNJbml0EicKD2NvbnRyb2xfbWVzc2FnZRgLIAEoCFIO'
    'Y29udHJvbE1lc3NhZ2USHwoLdHRsX3NlY29uZHMYDCABKANSCnR0bFNlY29uZHNCCAoGdGFyZ2'
    'V0');

@$core.Deprecated('Use editMessageRequestDescriptor instead')
const EditMessageRequest$json = {
  '1': 'EditMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'message_id', '3': 3, '4': 1, '5': 9, '10': 'messageId'},
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `EditMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editMessageRequestDescriptor = $convert.base64Decode(
    'ChJFZGl0TWVzc2FnZVJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRInCg9jb252ZXJzYXRpb25faWQYAiABKAlSDmNvbnZlcnNhdGlvbklkEh0KCm1lc3Nh'
    'Z2VfaWQYAyABKAlSCW1lc3NhZ2VJZBISCgR0ZXh0GAQgASgJUgR0ZXh0');

@$core.Deprecated('Use editMessageResponseDescriptor instead')
const EditMessageResponse$json = {
  '1': 'EditMessageResponse',
  '2': [
    {
      '1': 'message',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Message',
      '10': 'message'
    },
  ],
};

/// Descriptor for `EditMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editMessageResponseDescriptor = $convert.base64Decode(
    'ChNFZGl0TWVzc2FnZVJlc3BvbnNlEjcKB21lc3NhZ2UYASABKAsyHS5kemVyb3RoLm1lc3NhZ2'
    'luZy52MS5NZXNzYWdlUgdtZXNzYWdl');

@$core.Deprecated('Use setMessageTimerRequestDescriptor instead')
const SetMessageTimerRequest$json = {
  '1': 'SetMessageTimerRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'ttl_seconds', '3': 3, '4': 1, '5': 3, '10': 'ttlSeconds'},
  ],
};

/// Descriptor for `SetMessageTimerRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMessageTimerRequestDescriptor = $convert.base64Decode(
    'ChZTZXRNZXNzYWdlVGltZXJSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSJwoPY29udmVyc2F0aW9uX2lkGAIgASgJUg5jb252ZXJzYXRpb25JZBIfCgt0'
    'dGxfc2Vjb25kcxgDIAEoA1IKdHRsU2Vjb25kcw==');

@$core.Deprecated('Use setMessageTimerResponseDescriptor instead')
const SetMessageTimerResponse$json = {
  '1': 'SetMessageTimerResponse',
  '2': [
    {'1': 'ttl_seconds', '3': 1, '4': 1, '5': 3, '10': 'ttlSeconds'},
  ],
};

/// Descriptor for `SetMessageTimerResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMessageTimerResponseDescriptor =
    $convert.base64Decode(
        'ChdTZXRNZXNzYWdlVGltZXJSZXNwb25zZRIfCgt0dGxfc2Vjb25kcxgBIAEoA1IKdHRsU2Vjb2'
        '5kcw==');

@$core.Deprecated('Use tombstoneOwnMessageRequestDescriptor instead')
const TombstoneOwnMessageRequest$json = {
  '1': 'TombstoneOwnMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'message_id', '3': 3, '4': 1, '5': 9, '10': 'messageId'},
  ],
};

/// Descriptor for `TombstoneOwnMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tombstoneOwnMessageRequestDescriptor =
    $convert.base64Decode(
        'ChpUb21ic3RvbmVPd25NZXNzYWdlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDm'
        'lkZW1wb3RlbmN5S2V5EicKD2NvbnZlcnNhdGlvbl9pZBgCIAEoCVIOY29udmVyc2F0aW9uSWQS'
        'HQoKbWVzc2FnZV9pZBgDIAEoCVIJbWVzc2FnZUlk');

@$core.Deprecated('Use tombstoneOwnMessageResponseDescriptor instead')
const TombstoneOwnMessageResponse$json = {
  '1': 'TombstoneOwnMessageResponse',
};

/// Descriptor for `TombstoneOwnMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tombstoneOwnMessageResponseDescriptor =
    $convert.base64Decode('ChtUb21ic3RvbmVPd25NZXNzYWdlUmVzcG9uc2U=');

@$core.Deprecated('Use createRealtimeTicketRequestDescriptor instead')
const CreateRealtimeTicketRequest$json = {
  '1': 'CreateRealtimeTicketRequest',
};

/// Descriptor for `CreateRealtimeTicketRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createRealtimeTicketRequestDescriptor =
    $convert.base64Decode('ChtDcmVhdGVSZWFsdGltZVRpY2tldFJlcXVlc3Q=');

@$core.Deprecated('Use createRealtimeTicketResponseDescriptor instead')
const CreateRealtimeTicketResponse$json = {
  '1': 'CreateRealtimeTicketResponse',
  '2': [
    {'1': 'ticket', '3': 1, '4': 1, '5': 9, '10': 'ticket'},
    {
      '1': 'expires_in_seconds',
      '3': 2,
      '4': 1,
      '5': 3,
      '10': 'expiresInSeconds'
    },
  ],
};

/// Descriptor for `CreateRealtimeTicketResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createRealtimeTicketResponseDescriptor =
    $convert.base64Decode(
        'ChxDcmVhdGVSZWFsdGltZVRpY2tldFJlc3BvbnNlEhYKBnRpY2tldBgBIAEoCVIGdGlja2V0Ei'
        'wKEmV4cGlyZXNfaW5fc2Vjb25kcxgCIAEoA1IQZXhwaXJlc0luU2Vjb25kcw==');

@$core.Deprecated('Use mlsInitDescriptor instead')
const MlsInit$json = {
  '1': 'MlsInit',
  '2': [
    {'1': 'commit', '3': 1, '4': 1, '5': 12, '10': 'commit'},
    {'1': 'welcome', '3': 2, '4': 1, '5': 12, '10': 'welcome'},
    {
      '1': 'welcome_device_ids',
      '3': 3,
      '4': 3,
      '5': 9,
      '10': 'welcomeDeviceIds'
    },
  ],
};

/// Descriptor for `MlsInit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mlsInitDescriptor = $convert.base64Decode(
    'CgdNbHNJbml0EhYKBmNvbW1pdBgBIAEoDFIGY29tbWl0EhgKB3dlbGNvbWUYAiABKAxSB3dlbG'
    'NvbWUSLAoSd2VsY29tZV9kZXZpY2VfaWRzGAMgAygJUhB3ZWxjb21lRGV2aWNlSWRz');

@$core.Deprecated('Use sendMessageResponseDescriptor instead')
const SendMessageResponse$json = {
  '1': 'SendMessageResponse',
  '2': [
    {
      '1': 'message',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Message',
      '10': 'message'
    },
    {
      '1': 'conversation',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Conversation',
      '10': 'conversation'
    },
  ],
};

/// Descriptor for `SendMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sendMessageResponseDescriptor = $convert.base64Decode(
    'ChNTZW5kTWVzc2FnZVJlc3BvbnNlEjcKB21lc3NhZ2UYASABKAsyHS5kemVyb3RoLm1lc3NhZ2'
    'luZy52MS5NZXNzYWdlUgdtZXNzYWdlEkYKDGNvbnZlcnNhdGlvbhgCIAEoCzIiLmR6ZXJvdGgu'
    'bWVzc2FnaW5nLnYxLkNvbnZlcnNhdGlvblIMY29udmVyc2F0aW9u');

@$core.Deprecated('Use checkPostShareRequestDescriptor instead')
const CheckPostShareRequest$json = {
  '1': 'CheckPostShareRequest',
  '2': [
    {'1': 'post_id', '3': 1, '4': 1, '5': 9, '10': 'postId'},
  ],
};

/// Descriptor for `CheckPostShareRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkPostShareRequestDescriptor =
    $convert.base64Decode(
        'ChVDaGVja1Bvc3RTaGFyZVJlcXVlc3QSFwoHcG9zdF9pZBgBIAEoCVIGcG9zdElk');

@$core.Deprecated('Use checkPostShareResponseDescriptor instead')
const CheckPostShareResponse$json = {
  '1': 'CheckPostShareResponse',
  '2': [
    {'1': 'shared_post_id', '3': 1, '4': 1, '5': 9, '10': 'sharedPostId'},
  ],
};

/// Descriptor for `CheckPostShareResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkPostShareResponseDescriptor =
    $convert.base64Decode(
        'ChZDaGVja1Bvc3RTaGFyZVJlc3BvbnNlEiQKDnNoYXJlZF9wb3N0X2lkGAEgASgJUgxzaGFyZW'
        'RQb3N0SWQ=');

@$core.Deprecated('Use listConversationsRequestDescriptor instead')
const ListConversationsRequest$json = {
  '1': 'ListConversationsRequest',
  '2': [
    {
      '1': 'folder',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.Folder',
      '10': 'folder'
    },
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'since_token', '3': 4, '4': 1, '5': 9, '10': 'sinceToken'},
  ],
};

/// Descriptor for `ListConversationsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listConversationsRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0Q29udmVyc2F0aW9uc1JlcXVlc3QSNAoGZm9sZGVyGAEgASgOMhwuZHplcm90aC5tZX'
    'NzYWdpbmcudjEuRm9sZGVyUgZmb2xkZXISGwoJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRId'
    'CgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9rZW4SHwoLc2luY2VfdG9rZW4YBCABKAlSCnNpbm'
    'NlVG9rZW4=');

@$core.Deprecated('Use listConversationsResponseDescriptor instead')
const ListConversationsResponse$json = {
  '1': 'ListConversationsResponse',
  '2': [
    {
      '1': 'conversations',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Conversation',
      '10': 'conversations'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'since_token', '3': 3, '4': 1, '5': 9, '10': 'sinceToken'},
    {'1': 'request_count', '3': 4, '4': 1, '5': 3, '10': 'requestCount'},
    {
      '1': 'pinned',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Conversation',
      '10': 'pinned'
    },
    {'1': 'archived_count', '3': 6, '4': 1, '5': 3, '10': 'archivedCount'},
  ],
};

/// Descriptor for `ListConversationsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listConversationsResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0Q29udmVyc2F0aW9uc1Jlc3BvbnNlEkgKDWNvbnZlcnNhdGlvbnMYASADKAsyIi5kem'
    'Vyb3RoLm1lc3NhZ2luZy52MS5Db252ZXJzYXRpb25SDWNvbnZlcnNhdGlvbnMSJgoPbmV4dF9w'
    'YWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2VuEh8KC3NpbmNlX3Rva2VuGAMgASgJUgpzaW'
    '5jZVRva2VuEiMKDXJlcXVlc3RfY291bnQYBCABKANSDHJlcXVlc3RDb3VudBI6CgZwaW5uZWQY'
    'BSADKAsyIi5kemVyb3RoLm1lc3NhZ2luZy52MS5Db252ZXJzYXRpb25SBnBpbm5lZBIlCg5hcm'
    'NoaXZlZF9jb3VudBgGIAEoA1INYXJjaGl2ZWRDb3VudA==');

@$core.Deprecated('Use listMessagesRequestDescriptor instead')
const ListMessagesRequest$json = {
  '1': 'ListMessagesRequest',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'since_token', '3': 4, '4': 1, '5': 9, '10': 'sinceToken'},
  ],
};

/// Descriptor for `ListMessagesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessagesRequestDescriptor = $convert.base64Decode(
    'ChNMaXN0TWVzc2FnZXNSZXF1ZXN0EicKD2NvbnZlcnNhdGlvbl9pZBgBIAEoCVIOY29udmVyc2'
    'F0aW9uSWQSGwoJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAMgASgJ'
    'UglwYWdlVG9rZW4SHwoLc2luY2VfdG9rZW4YBCABKAlSCnNpbmNlVG9rZW4=');

@$core.Deprecated('Use listMessagesResponseDescriptor instead')
const ListMessagesResponse$json = {
  '1': 'ListMessagesResponse',
  '2': [
    {
      '1': 'messages',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Message',
      '10': 'messages'
    },
    {
      '1': 'conversation',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Conversation',
      '10': 'conversation'
    },
    {'1': 'next_page_token', '3': 3, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'since_token', '3': 4, '4': 1, '5': 9, '10': 'sinceToken'},
    {'1': 'gap_page_token', '3': 5, '4': 1, '5': 9, '10': 'gapPageToken'},
  ],
};

/// Descriptor for `ListMessagesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessagesResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0TWVzc2FnZXNSZXNwb25zZRI5CghtZXNzYWdlcxgBIAMoCzIdLmR6ZXJvdGgubWVzc2'
    'FnaW5nLnYxLk1lc3NhZ2VSCG1lc3NhZ2VzEkYKDGNvbnZlcnNhdGlvbhgCIAEoCzIiLmR6ZXJv'
    'dGgubWVzc2FnaW5nLnYxLkNvbnZlcnNhdGlvblIMY29udmVyc2F0aW9uEiYKD25leHRfcGFnZV'
    '90b2tlbhgDIAEoCVINbmV4dFBhZ2VUb2tlbhIfCgtzaW5jZV90b2tlbhgEIAEoCVIKc2luY2VU'
    'b2tlbhIkCg5nYXBfcGFnZV90b2tlbhgFIAEoCVIMZ2FwUGFnZVRva2Vu');

@$core.Deprecated('Use markConversationReadRequestDescriptor instead')
const MarkConversationReadRequest$json = {
  '1': 'MarkConversationReadRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
  ],
};

/// Descriptor for `MarkConversationReadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markConversationReadRequestDescriptor =
    $convert.base64Decode(
        'ChtNYXJrQ29udmVyc2F0aW9uUmVhZFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
        '5pZGVtcG90ZW5jeUtleRInCg9jb252ZXJzYXRpb25faWQYAiABKAlSDmNvbnZlcnNhdGlvbklk');

@$core.Deprecated('Use markConversationReadResponseDescriptor instead')
const MarkConversationReadResponse$json = {
  '1': 'MarkConversationReadResponse',
};

/// Descriptor for `MarkConversationReadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markConversationReadResponseDescriptor =
    $convert.base64Decode('ChxNYXJrQ29udmVyc2F0aW9uUmVhZFJlc3BvbnNl');

@$core.Deprecated('Use acceptMessageRequestRequestDescriptor instead')
const AcceptMessageRequestRequest$json = {
  '1': 'AcceptMessageRequestRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
  ],
};

/// Descriptor for `AcceptMessageRequestRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List acceptMessageRequestRequestDescriptor =
    $convert.base64Decode(
        'ChtBY2NlcHRNZXNzYWdlUmVxdWVzdFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
        '5pZGVtcG90ZW5jeUtleRInCg9jb252ZXJzYXRpb25faWQYAiABKAlSDmNvbnZlcnNhdGlvbklk');

@$core.Deprecated('Use acceptMessageRequestResponseDescriptor instead')
const AcceptMessageRequestResponse$json = {
  '1': 'AcceptMessageRequestResponse',
};

/// Descriptor for `AcceptMessageRequestResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List acceptMessageRequestResponseDescriptor =
    $convert.base64Decode('ChxBY2NlcHRNZXNzYWdlUmVxdWVzdFJlc3BvbnNl');

@$core.Deprecated('Use deleteConversationRequestDescriptor instead')
const DeleteConversationRequest$json = {
  '1': 'DeleteConversationRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
  ],
};

/// Descriptor for `DeleteConversationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteConversationRequestDescriptor = $convert.base64Decode(
    'ChlEZWxldGVDb252ZXJzYXRpb25SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSJwoPY29udmVyc2F0aW9uX2lkGAIgASgJUg5jb252ZXJzYXRpb25JZA==');

@$core.Deprecated('Use deleteConversationResponseDescriptor instead')
const DeleteConversationResponse$json = {
  '1': 'DeleteConversationResponse',
};

/// Descriptor for `DeleteConversationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteConversationResponseDescriptor =
    $convert.base64Decode('ChpEZWxldGVDb252ZXJzYXRpb25SZXNwb25zZQ==');

@$core.Deprecated('Use listMessageSuggestionsRequestDescriptor instead')
const ListMessageSuggestionsRequest$json = {
  '1': 'ListMessageSuggestionsRequest',
  '2': [
    {'1': 'limit', '3': 1, '4': 1, '5': 5, '10': 'limit'},
  ],
};

/// Descriptor for `ListMessageSuggestionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessageSuggestionsRequestDescriptor =
    $convert.base64Decode(
        'Ch1MaXN0TWVzc2FnZVN1Z2dlc3Rpb25zUmVxdWVzdBIUCgVsaW1pdBgBIAEoBVIFbGltaXQ=');

@$core.Deprecated('Use messageSuggestionDescriptor instead')
const MessageSuggestion$json = {
  '1': 'MessageSuggestion',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'user'
    },
    {
      '1': 'reason',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageSuggestionReason',
      '10': 'reason'
    },
    {
      '1': 'plan_activity',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.beacons.v1.BeaconActivity',
      '10': 'planActivity'
    },
    {'1': 'community_id', '3': 4, '4': 1, '5': 9, '10': 'communityId'},
    {'1': 'community_name', '3': 5, '4': 1, '5': 9, '10': 'communityName'},
  ],
};

/// Descriptor for `MessageSuggestion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageSuggestionDescriptor = $convert.base64Decode(
    'ChFNZXNzYWdlU3VnZ2VzdGlvbhI1CgR1c2VyGAEgASgLMiEuZHplcm90aC5jb21tb24udjEuQX'
    'V0aG9yU25hcHNob3RSBHVzZXISRQoGcmVhc29uGAIgASgOMi0uZHplcm90aC5tZXNzYWdpbmcu'
    'djEuTWVzc2FnZVN1Z2dlc3Rpb25SZWFzb25SBnJlYXNvbhJHCg1wbGFuX2FjdGl2aXR5GAMgAS'
    'gOMiIuZHplcm90aC5iZWFjb25zLnYxLkJlYWNvbkFjdGl2aXR5UgxwbGFuQWN0aXZpdHkSIQoM'
    'Y29tbXVuaXR5X2lkGAQgASgJUgtjb21tdW5pdHlJZBIlCg5jb21tdW5pdHlfbmFtZRgFIAEoCV'
    'INY29tbXVuaXR5TmFtZQ==');

@$core.Deprecated('Use listMessageSuggestionsResponseDescriptor instead')
const ListMessageSuggestionsResponse$json = {
  '1': 'ListMessageSuggestionsResponse',
  '2': [
    {
      '1': 'suggestions',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageSuggestion',
      '10': 'suggestions'
    },
  ],
};

/// Descriptor for `ListMessageSuggestionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessageSuggestionsResponseDescriptor =
    $convert.base64Decode(
        'Ch5MaXN0TWVzc2FnZVN1Z2dlc3Rpb25zUmVzcG9uc2USSQoLc3VnZ2VzdGlvbnMYASADKAsyJy'
        '5kemVyb3RoLm1lc3NhZ2luZy52MS5NZXNzYWdlU3VnZ2VzdGlvblILc3VnZ2VzdGlvbnM=');

@$core.Deprecated('Use commitConversationRequestDescriptor instead')
const CommitConversationRequest$json = {
  '1': 'CommitConversationRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'mls_generation', '3': 3, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 4, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'commit', '3': 5, '4': 1, '5': 12, '10': 'commit'},
    {'1': 'welcome', '3': 6, '4': 1, '5': 12, '10': 'welcome'},
    {
      '1': 'welcome_device_ids',
      '3': 7,
      '4': 3,
      '5': 9,
      '10': 'welcomeDeviceIds'
    },
    {'1': 'reset', '3': 8, '4': 1, '5': 8, '10': 'reset'},
  ],
};

/// Descriptor for `CommitConversationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commitConversationRequestDescriptor = $convert.base64Decode(
    'ChlDb21taXRDb252ZXJzYXRpb25SZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSJwoPY29udmVyc2F0aW9uX2lkGAIgASgJUg5jb252ZXJzYXRpb25JZBIl'
    'Cg5tbHNfZ2VuZXJhdGlvbhgDIAEoBFINbWxzR2VuZXJhdGlvbhIbCgltbHNfZXBvY2gYBCABKA'
    'RSCG1sc0Vwb2NoEhYKBmNvbW1pdBgFIAEoDFIGY29tbWl0EhgKB3dlbGNvbWUYBiABKAxSB3dl'
    'bGNvbWUSLAoSd2VsY29tZV9kZXZpY2VfaWRzGAcgAygJUhB3ZWxjb21lRGV2aWNlSWRzEhQKBX'
    'Jlc2V0GAggASgIUgVyZXNldA==');

@$core.Deprecated('Use commitConversationResponseDescriptor instead')
const CommitConversationResponse$json = {
  '1': 'CommitConversationResponse',
  '2': [
    {'1': 'mls_generation', '3': 1, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 2, '4': 1, '5': 4, '10': 'mlsEpoch'},
  ],
};

/// Descriptor for `CommitConversationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commitConversationResponseDescriptor =
    $convert.base64Decode(
        'ChpDb21taXRDb252ZXJzYXRpb25SZXNwb25zZRIlCg5tbHNfZ2VuZXJhdGlvbhgBIAEoBFINbW'
        'xzR2VuZXJhdGlvbhIbCgltbHNfZXBvY2gYAiABKARSCG1sc0Vwb2No');

@$core.Deprecated('Use conversationCommitDescriptor instead')
const ConversationCommit$json = {
  '1': 'ConversationCommit',
  '2': [
    {'1': 'mls_generation', '3': 1, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 2, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'commit', '3': 3, '4': 1, '5': 12, '10': 'commit'},
    {'1': 'from_self', '3': 4, '4': 1, '5': 8, '10': 'fromSelf'},
    {
      '1': 'created_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
  ],
};

/// Descriptor for `ConversationCommit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List conversationCommitDescriptor = $convert.base64Decode(
    'ChJDb252ZXJzYXRpb25Db21taXQSJQoObWxzX2dlbmVyYXRpb24YASABKARSDW1sc0dlbmVyYX'
    'Rpb24SGwoJbWxzX2Vwb2NoGAIgASgEUghtbHNFcG9jaBIWCgZjb21taXQYAyABKAxSBmNvbW1p'
    'dBIbCglmcm9tX3NlbGYYBCABKAhSCGZyb21TZWxmEjkKCmNyZWF0ZWRfYXQYBSABKAsyGi5nb2'
    '9nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQ=');

@$core.Deprecated('Use listConversationCommitsRequestDescriptor instead')
const ListConversationCommitsRequest$json = {
  '1': 'ListConversationCommitsRequest',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'after_generation', '3': 2, '4': 1, '5': 4, '10': 'afterGeneration'},
    {'1': 'after_epoch', '3': 3, '4': 1, '5': 4, '10': 'afterEpoch'},
    {'1': 'page_size', '3': 4, '4': 1, '5': 5, '10': 'pageSize'},
  ],
};

/// Descriptor for `ListConversationCommitsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listConversationCommitsRequestDescriptor =
    $convert.base64Decode(
        'Ch5MaXN0Q29udmVyc2F0aW9uQ29tbWl0c1JlcXVlc3QSJwoPY29udmVyc2F0aW9uX2lkGAEgAS'
        'gJUg5jb252ZXJzYXRpb25JZBIpChBhZnRlcl9nZW5lcmF0aW9uGAIgASgEUg9hZnRlckdlbmVy'
        'YXRpb24SHwoLYWZ0ZXJfZXBvY2gYAyABKARSCmFmdGVyRXBvY2gSGwoJcGFnZV9zaXplGAQgAS'
        'gFUghwYWdlU2l6ZQ==');

@$core.Deprecated('Use listConversationCommitsResponseDescriptor instead')
const ListConversationCommitsResponse$json = {
  '1': 'ListConversationCommitsResponse',
  '2': [
    {
      '1': 'commits',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.ConversationCommit',
      '10': 'commits'
    },
    {'1': 'more', '3': 2, '4': 1, '5': 8, '10': 'more'},
    {'1': 'mls_generation', '3': 3, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 4, '4': 1, '5': 4, '10': 'mlsEpoch'},
  ],
};

/// Descriptor for `ListConversationCommitsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listConversationCommitsResponseDescriptor =
    $convert.base64Decode(
        'Ch9MaXN0Q29udmVyc2F0aW9uQ29tbWl0c1Jlc3BvbnNlEkIKB2NvbW1pdHMYASADKAsyKC5kem'
        'Vyb3RoLm1lc3NhZ2luZy52MS5Db252ZXJzYXRpb25Db21taXRSB2NvbW1pdHMSEgoEbW9yZRgC'
        'IAEoCFIEbW9yZRIlCg5tbHNfZ2VuZXJhdGlvbhgDIAEoBFINbWxzR2VuZXJhdGlvbhIbCgltbH'
        'NfZXBvY2gYBCABKARSCG1sc0Vwb2No');

@$core.Deprecated('Use listEpochMessagesRequestDescriptor instead')
const ListEpochMessagesRequest$json = {
  '1': 'ListEpochMessagesRequest',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'mls_generation', '3': 2, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 3, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'page_size', '3': 4, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 5, '4': 1, '5': 9, '10': 'pageToken'},
    {
      '1': 'order',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.EpochMessageOrder',
      '10': 'order'
    },
  ],
};

/// Descriptor for `ListEpochMessagesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listEpochMessagesRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0RXBvY2hNZXNzYWdlc1JlcXVlc3QSJwoPY29udmVyc2F0aW9uX2lkGAEgASgJUg5jb2'
    '52ZXJzYXRpb25JZBIlCg5tbHNfZ2VuZXJhdGlvbhgCIAEoBFINbWxzR2VuZXJhdGlvbhIbCglt'
    'bHNfZXBvY2gYAyABKARSCG1sc0Vwb2NoEhsKCXBhZ2Vfc2l6ZRgEIAEoBVIIcGFnZVNpemUSHQ'
    'oKcGFnZV90b2tlbhgFIAEoCVIJcGFnZVRva2VuEj0KBW9yZGVyGAYgASgOMicuZHplcm90aC5t'
    'ZXNzYWdpbmcudjEuRXBvY2hNZXNzYWdlT3JkZXJSBW9yZGVy');

@$core.Deprecated('Use listEpochMessagesResponseDescriptor instead')
const ListEpochMessagesResponse$json = {
  '1': 'ListEpochMessagesResponse',
  '2': [
    {
      '1': 'messages',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Message',
      '10': 'messages'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'cleared_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'clearedAt'
    },
    {
      '1': 'order',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.EpochMessageOrder',
      '10': 'order'
    },
    {'1': 'resume_page_token', '3': 5, '4': 1, '5': 9, '10': 'resumePageToken'},
    {'1': 'resume_settled', '3': 6, '4': 1, '5': 8, '10': 'resumeSettled'},
  ],
};

/// Descriptor for `ListEpochMessagesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listEpochMessagesResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0RXBvY2hNZXNzYWdlc1Jlc3BvbnNlEjkKCG1lc3NhZ2VzGAEgAygLMh0uZHplcm90aC'
    '5tZXNzYWdpbmcudjEuTWVzc2FnZVIIbWVzc2FnZXMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJ'
    'Ug1uZXh0UGFnZVRva2VuEjkKCmNsZWFyZWRfYXQYAyABKAsyGi5nb29nbGUucHJvdG9idWYuVG'
    'ltZXN0YW1wUgljbGVhcmVkQXQSPQoFb3JkZXIYBCABKA4yJy5kemVyb3RoLm1lc3NhZ2luZy52'
    'MS5FcG9jaE1lc3NhZ2VPcmRlclIFb3JkZXISKgoRcmVzdW1lX3BhZ2VfdG9rZW4YBSABKAlSD3'
    'Jlc3VtZVBhZ2VUb2tlbhIlCg5yZXN1bWVfc2V0dGxlZBgGIAEoCFINcmVzdW1lU2V0dGxlZA==');

@$core.Deprecated('Use listMessageTombstonesRequestDescriptor instead')
const ListMessageTombstonesRequest$json = {
  '1': 'ListMessageTombstonesRequest',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListMessageTombstonesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessageTombstonesRequestDescriptor =
    $convert.base64Decode(
        'ChxMaXN0TWVzc2FnZVRvbWJzdG9uZXNSZXF1ZXN0EicKD2NvbnZlcnNhdGlvbl9pZBgBIAEoCV'
        'IOY29udmVyc2F0aW9uSWQSGwoJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rv'
        'a2VuGAMgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use messageTombstoneDescriptor instead')
const MessageTombstone$json = {
  '1': 'MessageTombstone',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'state',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.MessageState',
      '10': 'state'
    },
  ],
};

/// Descriptor for `MessageTombstone`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List messageTombstoneDescriptor = $convert.base64Decode(
    'ChBNZXNzYWdlVG9tYnN0b25lEg4KAmlkGAEgASgJUgJpZBI4CgVzdGF0ZRgCIAEoDjIiLmR6ZX'
    'JvdGgubWVzc2FnaW5nLnYxLk1lc3NhZ2VTdGF0ZVIFc3RhdGU=');

@$core.Deprecated('Use listMessageTombstonesResponseDescriptor instead')
const ListMessageTombstonesResponse$json = {
  '1': 'ListMessageTombstonesResponse',
  '2': [
    {
      '1': 'tombstones',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.MessageTombstone',
      '10': 'tombstones'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListMessageTombstonesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMessageTombstonesResponseDescriptor =
    $convert.base64Decode(
        'Ch1MaXN0TWVzc2FnZVRvbWJzdG9uZXNSZXNwb25zZRJGCgp0b21ic3RvbmVzGAEgAygLMiYuZH'
        'plcm90aC5tZXNzYWdpbmcudjEuTWVzc2FnZVRvbWJzdG9uZVIKdG9tYnN0b25lcxImCg9uZXh0'
        'X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4=');

@$core.Deprecated('Use welcomeDescriptor instead')
const Welcome$json = {
  '1': 'Welcome',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'mls_generation', '3': 3, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 4, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'welcome', '3': 5, '4': 1, '5': 12, '10': 'welcome'},
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
  ],
};

/// Descriptor for `Welcome`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List welcomeDescriptor = $convert.base64Decode(
    'CgdXZWxjb21lEg4KAmlkGAEgASgJUgJpZBInCg9jb252ZXJzYXRpb25faWQYAiABKAlSDmNvbn'
    'ZlcnNhdGlvbklkEiUKDm1sc19nZW5lcmF0aW9uGAMgASgEUg1tbHNHZW5lcmF0aW9uEhsKCW1s'
    'c19lcG9jaBgEIAEoBFIIbWxzRXBvY2gSGAoHd2VsY29tZRgFIAEoDFIHd2VsY29tZRI5Cgpjcm'
    'VhdGVkX2F0GAYgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0');

@$core.Deprecated('Use listWelcomesRequestDescriptor instead')
const ListWelcomesRequest$json = {
  '1': 'ListWelcomesRequest',
  '2': [
    {'1': 'device_id', '3': 1, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
  ],
};

/// Descriptor for `ListWelcomesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listWelcomesRequestDescriptor = $convert.base64Decode(
    'ChNMaXN0V2VsY29tZXNSZXF1ZXN0EhsKCWRldmljZV9pZBgBIAEoCVIIZGV2aWNlSWQSGwoJcG'
    'FnZV9zaXplGAIgASgFUghwYWdlU2l6ZQ==');

@$core.Deprecated('Use listWelcomesResponseDescriptor instead')
const ListWelcomesResponse$json = {
  '1': 'ListWelcomesResponse',
  '2': [
    {
      '1': 'welcomes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Welcome',
      '10': 'welcomes'
    },
    {'1': 'more', '3': 2, '4': 1, '5': 8, '10': 'more'},
  ],
};

/// Descriptor for `ListWelcomesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listWelcomesResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0V2VsY29tZXNSZXNwb25zZRI5Cgh3ZWxjb21lcxgBIAMoCzIdLmR6ZXJvdGgubWVzc2'
    'FnaW5nLnYxLldlbGNvbWVSCHdlbGNvbWVzEhIKBG1vcmUYAiABKAhSBG1vcmU=');

@$core.Deprecated('Use ackWelcomesRequestDescriptor instead')
const AckWelcomesRequest$json = {
  '1': 'AckWelcomesRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'ids', '3': 3, '4': 3, '5': 9, '10': 'ids'},
  ],
};

/// Descriptor for `AckWelcomesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ackWelcomesRequestDescriptor = $convert.base64Decode(
    'ChJBY2tXZWxjb21lc1JlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRIbCglkZXZpY2VfaWQYAiABKAlSCGRldmljZUlkEhAKA2lkcxgDIAMoCVIDaWRz');

@$core.Deprecated('Use ackWelcomesResponseDescriptor instead')
const AckWelcomesResponse$json = {
  '1': 'AckWelcomesResponse',
};

/// Descriptor for `AckWelcomesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ackWelcomesResponseDescriptor =
    $convert.base64Decode('ChNBY2tXZWxjb21lc1Jlc3BvbnNl');

@$core.Deprecated('Use groupMlsChangeDescriptor instead')
const GroupMlsChange$json = {
  '1': 'GroupMlsChange',
  '2': [
    {'1': 'commit', '3': 1, '4': 1, '5': 12, '10': 'commit'},
    {'1': 'welcome', '3': 2, '4': 1, '5': 12, '10': 'welcome'},
    {
      '1': 'welcome_device_ids',
      '3': 3,
      '4': 3,
      '5': 9,
      '10': 'welcomeDeviceIds'
    },
    {'1': 'sender_device_id', '3': 4, '4': 1, '5': 9, '10': 'senderDeviceId'},
  ],
};

/// Descriptor for `GroupMlsChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupMlsChangeDescriptor = $convert.base64Decode(
    'Cg5Hcm91cE1sc0NoYW5nZRIWCgZjb21taXQYASABKAxSBmNvbW1pdBIYCgd3ZWxjb21lGAIgAS'
    'gMUgd3ZWxjb21lEiwKEndlbGNvbWVfZGV2aWNlX2lkcxgDIAMoCVIQd2VsY29tZURldmljZUlk'
    'cxIoChBzZW5kZXJfZGV2aWNlX2lkGAQgASgJUg5zZW5kZXJEZXZpY2VJZA==');

@$core.Deprecated('Use groupMemberDescriptor instead')
const GroupMember$json = {
  '1': 'GroupMember',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'user'
    },
    {'1': 'admin', '3': 2, '4': 1, '5': 8, '10': 'admin'},
    {
      '1': 'joined_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'joinedAt'
    },
    {'1': 'device_ids', '3': 4, '4': 3, '5': 9, '10': 'deviceIds'},
    {'1': 'rejoin_device_ids', '3': 5, '4': 3, '5': 9, '10': 'rejoinDeviceIds'},
  ],
};

/// Descriptor for `GroupMember`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupMemberDescriptor = $convert.base64Decode(
    'CgtHcm91cE1lbWJlchI1CgR1c2VyGAEgASgLMiEuZHplcm90aC5jb21tb24udjEuQXV0aG9yU2'
    '5hcHNob3RSBHVzZXISFAoFYWRtaW4YAiABKAhSBWFkbWluEjcKCWpvaW5lZF9hdBgDIAEoCzIa'
    'Lmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCGpvaW5lZEF0Eh0KCmRldmljZV9pZHMYBCADKA'
    'lSCWRldmljZUlkcxIqChFyZWpvaW5fZGV2aWNlX2lkcxgFIAMoCVIPcmVqb2luRGV2aWNlSWRz');

@$core.Deprecated('Use groupDescriptor instead')
const Group$json = {
  '1': 'Group',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'members',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMember',
      '10': 'members'
    },
    {'1': 'member_count', '3': 4, '4': 1, '5': 5, '10': 'memberCount'},
    {'1': 'caller_is_admin', '3': 5, '4': 1, '5': 8, '10': 'callerIsAdmin'},
    {'1': 'last_snippet', '3': 6, '4': 1, '5': 9, '10': 'lastSnippet'},
    {
      '1': 'last_sender_id',
      '3': 7,
      '4': 1,
      '5': 9,
      '8': {},
      '10': 'lastSenderId'
    },
    {
      '1': 'last_message_at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastMessageAt'
    },
    {'1': 'unread_count', '3': 9, '4': 1, '5': 3, '10': 'unreadCount'},
    {
      '1': 'created_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'updated_at',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
    {
      '1': 'last_event',
      '3': 12,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.GroupEventKind',
      '10': 'lastEvent'
    },
    {
      '1': 'encryption',
      '3': 13,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.GroupEncryption',
      '10': 'encryption'
    },
    {'1': 'mls_generation', '3': 14, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 15, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'pending_removal_device_ids',
      '3': 16,
      '4': 3,
      '5': 9,
      '10': 'pendingRemovalDeviceIds'
    },
    {'1': 'description', '3': 17, '4': 1, '5': 9, '10': 'description'},
    {'1': 'info_admins_only', '3': 18, '4': 1, '5': 8, '10': 'infoAdminsOnly'},
    {'1': 'caller_muted', '3': 19, '4': 1, '5': 8, '10': 'callerMuted'},
    {
      '1': 'settings',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.ChatSettings',
      '10': 'settings'
    },
    {'1': 'beacon_id', '3': 21, '4': 1, '5': 9, '10': 'beaconId'},
    {
      '1': 'faces',
      '3': 22,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.common.v1.AuthorSnapshot',
      '10': 'faces'
    },
    {'1': 'avatar_url', '3': 23, '4': 1, '5': 9, '10': 'avatarUrl'},
    {'1': 'avatar_thumb_url', '3': 24, '4': 1, '5': 9, '10': 'avatarThumbUrl'},
  ],
};

/// Descriptor for `Group`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupDescriptor = $convert.base64Decode(
    'CgVHcm91cBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRI7CgdtZW1iZXJzGA'
    'MgAygLMiEuZHplcm90aC5tZXNzYWdpbmcudjEuR3JvdXBNZW1iZXJSB21lbWJlcnMSIQoMbWVt'
    'YmVyX2NvdW50GAQgASgFUgttZW1iZXJDb3VudBImCg9jYWxsZXJfaXNfYWRtaW4YBSABKAhSDW'
    'NhbGxlcklzQWRtaW4SIQoMbGFzdF9zbmlwcGV0GAYgASgJUgtsYXN0U25pcHBldBIqCg5sYXN0'
    'X3NlbmRlcl9pZBgHIAEoCUIE6OAYAVIMbGFzdFNlbmRlcklkEkIKD2xhc3RfbWVzc2FnZV9hdB'
    'gIIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSDWxhc3RNZXNzYWdlQXQSIQoMdW5y'
    'ZWFkX2NvdW50GAkgASgDUgt1bnJlYWRDb3VudBI5CgpjcmVhdGVkX2F0GAogASgLMhouZ29vZ2'
    'xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0EjkKCnVwZGF0ZWRfYXQYCyABKAsyGi5n'
    'b29nbGUucHJvdG9idWYuVGltZXN0YW1wUgl1cGRhdGVkQXQSQwoKbGFzdF9ldmVudBgMIAEoDj'
    'IkLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdyb3VwRXZlbnRLaW5kUglsYXN0RXZlbnQSRQoKZW5j'
    'cnlwdGlvbhgNIAEoDjIlLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdyb3VwRW5jcnlwdGlvblIKZW'
    '5jcnlwdGlvbhIlCg5tbHNfZ2VuZXJhdGlvbhgOIAEoBFINbWxzR2VuZXJhdGlvbhIbCgltbHNf'
    'ZXBvY2gYDyABKARSCG1sc0Vwb2NoEjsKGnBlbmRpbmdfcmVtb3ZhbF9kZXZpY2VfaWRzGBAgAy'
    'gJUhdwZW5kaW5nUmVtb3ZhbERldmljZUlkcxIgCgtkZXNjcmlwdGlvbhgRIAEoCVILZGVzY3Jp'
    'cHRpb24SKAoQaW5mb19hZG1pbnNfb25seRgSIAEoCFIOaW5mb0FkbWluc09ubHkSIQoMY2FsbG'
    'VyX211dGVkGBMgASgIUgtjYWxsZXJNdXRlZBI+CghzZXR0aW5ncxgUIAEoCzIiLmR6ZXJvdGgu'
    'bWVzc2FnaW5nLnYxLkNoYXRTZXR0aW5nc1IIc2V0dGluZ3MSGwoJYmVhY29uX2lkGBUgASgJUg'
    'hiZWFjb25JZBI3CgVmYWNlcxgWIAMoCzIhLmR6ZXJvdGguY29tbW9uLnYxLkF1dGhvclNuYXBz'
    'aG90UgVmYWNlcxIdCgphdmF0YXJfdXJsGBcgASgJUglhdmF0YXJVcmwSKAoQYXZhdGFyX3RodW'
    '1iX3VybBgYIAEoCVIOYXZhdGFyVGh1bWJVcmw=');

@$core.Deprecated('Use groupMessageDescriptor instead')
const GroupMessage$json = {
  '1': 'GroupMessage',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'sender_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'senderId'},
    {'1': 'from_self', '3': 4, '4': 1, '5': 8, '10': 'fromSelf'},
    {'1': 'text', '3': 5, '4': 1, '5': 9, '10': 'text'},
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'edited_at',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'editedAt'
    },
    {'1': 'unsent', '3': 8, '4': 1, '5': 8, '10': 'unsent'},
    {
      '1': 'event',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.GroupEventKind',
      '10': 'event'
    },
    {
      '1': 'target_user_ids',
      '3': 10,
      '4': 3,
      '5': 9,
      '8': {},
      '10': 'targetUserIds'
    },
    {'1': 'event_text', '3': 11, '4': 1, '5': 9, '10': 'eventText'},
    {
      '1': 'updated_at',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
    {'1': 'ciphertext', '3': 13, '4': 1, '5': 12, '10': 'ciphertext'},
    {'1': 'mls_generation', '3': 14, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 15, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'report_commitment',
      '3': 16,
      '4': 1,
      '5': 12,
      '10': 'reportCommitment'
    },
    {'1': 'encrypted', '3': 17, '4': 1, '5': 8, '10': 'encrypted'},
    {'1': 'control_message', '3': 18, '4': 1, '5': 8, '10': 'controlMessage'},
    {
      '1': 'ciphertext_removed',
      '3': 19,
      '4': 1,
      '5': 8,
      '10': 'ciphertextRemoved'
    },
    {'1': 'removed', '3': 20, '4': 1, '5': 8, '10': 'removed'},
  ],
};

/// Descriptor for `GroupMessage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupMessageDescriptor = $convert.base64Decode(
    'CgxHcm91cE1lc3NhZ2USDgoCaWQYASABKAlSAmlkEhkKCGdyb3VwX2lkGAIgASgJUgdncm91cE'
    'lkEiEKCXNlbmRlcl9pZBgDIAEoCUIE6OAYAVIIc2VuZGVySWQSGwoJZnJvbV9zZWxmGAQgASgI'
    'Ughmcm9tU2VsZhISCgR0ZXh0GAUgASgJUgR0ZXh0EjkKCmNyZWF0ZWRfYXQYBiABKAsyGi5nb2'
    '9nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQSNwoJZWRpdGVkX2F0GAcgASgLMhou'
    'Z29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIIZWRpdGVkQXQSFgoGdW5zZW50GAggASgIUgZ1bn'
    'NlbnQSOgoFZXZlbnQYCSABKA4yJC5kemVyb3RoLm1lc3NhZ2luZy52MS5Hcm91cEV2ZW50S2lu'
    'ZFIFZXZlbnQSLAoPdGFyZ2V0X3VzZXJfaWRzGAogAygJQgTo4BgBUg10YXJnZXRVc2VySWRzEh'
    '0KCmV2ZW50X3RleHQYCyABKAlSCWV2ZW50VGV4dBI5Cgp1cGRhdGVkX2F0GAwgASgLMhouZ29v'
    'Z2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJdXBkYXRlZEF0Eh4KCmNpcGhlcnRleHQYDSABKAxSCm'
    'NpcGhlcnRleHQSJQoObWxzX2dlbmVyYXRpb24YDiABKARSDW1sc0dlbmVyYXRpb24SGwoJbWxz'
    'X2Vwb2NoGA8gASgEUghtbHNFcG9jaBIrChFyZXBvcnRfY29tbWl0bWVudBgQIAEoDFIQcmVwb3'
    'J0Q29tbWl0bWVudBIcCgllbmNyeXB0ZWQYESABKAhSCWVuY3J5cHRlZBInCg9jb250cm9sX21l'
    'c3NhZ2UYEiABKAhSDmNvbnRyb2xNZXNzYWdlEi0KEmNpcGhlcnRleHRfcmVtb3ZlZBgTIAEoCF'
    'IRY2lwaGVydGV4dFJlbW92ZWQSGAoHcmVtb3ZlZBgUIAEoCFIHcmVtb3ZlZA==');

@$core.Deprecated('Use createGroupRequestDescriptor instead')
const CreateGroupRequest$json = {
  '1': 'CreateGroupRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'member_ids', '3': 3, '4': 3, '5': 9, '8': {}, '10': 'memberIds'},
    {
      '1': 'mls_init',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMlsChange',
      '10': 'mlsInit'
    },
    {'1': 'beacon_id', '3': 5, '4': 1, '5': 9, '10': 'beaconId'},
  ],
};

/// Descriptor for `CreateGroupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createGroupRequestDescriptor = $convert.base64Decode(
    'ChJDcmVhdGVHcm91cFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRISCgRuYW1lGAIgASgJUgRuYW1lEiMKCm1lbWJlcl9pZHMYAyADKAlCBOjgGAFSCW1l'
    'bWJlcklkcxI/CghtbHNfaW5pdBgEIAEoCzIkLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdyb3VwTW'
    'xzQ2hhbmdlUgdtbHNJbml0EhsKCWJlYWNvbl9pZBgFIAEoCVIIYmVhY29uSWQ=');

@$core.Deprecated('Use createGroupResponseDescriptor instead')
const CreateGroupResponse$json = {
  '1': 'CreateGroupResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `CreateGroupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createGroupResponseDescriptor = $convert.base64Decode(
    'ChNDcmVhdGVHcm91cFJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC5tZXNzYWdpbm'
    'cudjEuR3JvdXBSBWdyb3Vw');

@$core.Deprecated('Use getGroupRequestDescriptor instead')
const GetGroupRequest$json = {
  '1': 'GetGroupRequest',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
  ],
};

/// Descriptor for `GetGroupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getGroupRequestDescriptor = $convert.base64Decode(
    'Cg9HZXRHcm91cFJlcXVlc3QSGQoIZ3JvdXBfaWQYASABKAlSB2dyb3VwSWQ=');

@$core.Deprecated('Use getGroupResponseDescriptor instead')
const GetGroupResponse$json = {
  '1': 'GetGroupResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `GetGroupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getGroupResponseDescriptor = $convert.base64Decode(
    'ChBHZXRHcm91cFJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC5tZXNzYWdpbmcudj'
    'EuR3JvdXBSBWdyb3Vw');

@$core.Deprecated('Use listGroupsRequestDescriptor instead')
const ListGroupsRequest$json = {
  '1': 'ListGroupsRequest',
  '2': [
    {'1': 'page_size', '3': 1, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'archived_only', '3': 3, '4': 1, '5': 8, '10': 'archivedOnly'},
  ],
};

/// Descriptor for `ListGroupsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupsRequestDescriptor = $convert.base64Decode(
    'ChFMaXN0R3JvdXBzUmVxdWVzdBIbCglwYWdlX3NpemUYASABKAVSCHBhZ2VTaXplEh0KCnBhZ2'
    'VfdG9rZW4YAiABKAlSCXBhZ2VUb2tlbhIjCg1hcmNoaXZlZF9vbmx5GAMgASgIUgxhcmNoaXZl'
    'ZE9ubHk=');

@$core.Deprecated('Use listGroupsResponseDescriptor instead')
const ListGroupsResponse$json = {
  '1': 'ListGroupsResponse',
  '2': [
    {
      '1': 'groups',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'groups'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'pinned',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'pinned'
    },
    {'1': 'archived_count', '3': 4, '4': 1, '5': 3, '10': 'archivedCount'},
  ],
};

/// Descriptor for `ListGroupsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupsResponseDescriptor = $convert.base64Decode(
    'ChJMaXN0R3JvdXBzUmVzcG9uc2USMwoGZ3JvdXBzGAEgAygLMhsuZHplcm90aC5tZXNzYWdpbm'
    'cudjEuR3JvdXBSBmdyb3VwcxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9r'
    'ZW4SMwoGcGlubmVkGAMgAygLMhsuZHplcm90aC5tZXNzYWdpbmcudjEuR3JvdXBSBnBpbm5lZB'
    'IlCg5hcmNoaXZlZF9jb3VudBgEIAEoA1INYXJjaGl2ZWRDb3VudA==');

@$core.Deprecated('Use renameGroupRequestDescriptor instead')
const RenameGroupRequest$json = {
  '1': 'RenameGroupRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `RenameGroupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameGroupRequestDescriptor = $convert.base64Decode(
    'ChJSZW5hbWVHcm91cFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBISCgRuYW1lGAMgASgJUgRuYW1l');

@$core.Deprecated('Use renameGroupResponseDescriptor instead')
const RenameGroupResponse$json = {
  '1': 'RenameGroupResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `RenameGroupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameGroupResponseDescriptor = $convert.base64Decode(
    'ChNSZW5hbWVHcm91cFJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC5tZXNzYWdpbm'
    'cudjEuR3JvdXBSBWdyb3Vw');

@$core.Deprecated('Use updateChatSettingsRequestDescriptor instead')
const UpdateChatSettingsRequest$json = {
  '1': 'UpdateChatSettingsRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'group_id', '3': 3, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'pinned', '3': 4, '4': 1, '5': 8, '9': 0, '10': 'pinned', '17': true},
    {
      '1': 'archived',
      '3': 5,
      '4': 1,
      '5': 8,
      '9': 1,
      '10': 'archived',
      '17': true
    },
    {
      '1': 'mute',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.dzeroth.messaging.v1.ChatMute',
      '10': 'mute'
    },
  ],
  '8': [
    {'1': '_pinned'},
    {'1': '_archived'},
  ],
};

/// Descriptor for `UpdateChatSettingsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateChatSettingsRequestDescriptor = $convert.base64Decode(
    'ChlVcGRhdGVDaGF0U2V0dGluZ3NSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSJwoPY29udmVyc2F0aW9uX2lkGAIgASgJUg5jb252ZXJzYXRpb25JZBIZ'
    'Cghncm91cF9pZBgDIAEoCVIHZ3JvdXBJZBIbCgZwaW5uZWQYBCABKAhIAFIGcGlubmVkiAEBEh'
    '8KCGFyY2hpdmVkGAUgASgISAFSCGFyY2hpdmVkiAEBEjIKBG11dGUYBiABKA4yHi5kemVyb3Ro'
    'Lm1lc3NhZ2luZy52MS5DaGF0TXV0ZVIEbXV0ZUIJCgdfcGlubmVkQgsKCV9hcmNoaXZlZA==');

@$core.Deprecated('Use updateChatSettingsResponseDescriptor instead')
const UpdateChatSettingsResponse$json = {
  '1': 'UpdateChatSettingsResponse',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.ChatSettings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `UpdateChatSettingsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateChatSettingsResponseDescriptor =
    $convert.base64Decode(
        'ChpVcGRhdGVDaGF0U2V0dGluZ3NSZXNwb25zZRI+CghzZXR0aW5ncxgBIAEoCzIiLmR6ZXJvdG'
        'gubWVzc2FnaW5nLnYxLkNoYXRTZXR0aW5nc1IIc2V0dGluZ3M=');

@$core.Deprecated('Use updateGroupSettingsRequestDescriptor instead')
const UpdateGroupSettingsRequest$json = {
  '1': 'UpdateGroupSettingsRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {
      '1': 'description',
      '3': 3,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'description',
      '17': true
    },
    {
      '1': 'info_admins_only',
      '3': 4,
      '4': 1,
      '5': 8,
      '9': 1,
      '10': 'infoAdminsOnly',
      '17': true
    },
    {'1': 'muted', '3': 5, '4': 1, '5': 8, '9': 2, '10': 'muted', '17': true},
    {
      '1': 'beacon_id',
      '3': 6,
      '4': 1,
      '5': 9,
      '9': 3,
      '10': 'beaconId',
      '17': true
    },
    {
      '1': 'avatar_media_id',
      '3': 7,
      '4': 1,
      '5': 9,
      '9': 4,
      '10': 'avatarMediaId',
      '17': true
    },
  ],
  '8': [
    {'1': '_description'},
    {'1': '_info_admins_only'},
    {'1': '_muted'},
    {'1': '_beacon_id'},
    {'1': '_avatar_media_id'},
  ],
};

/// Descriptor for `UpdateGroupSettingsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateGroupSettingsRequestDescriptor = $convert.base64Decode(
    'ChpVcGRhdGVHcm91cFNldHRpbmdzUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDm'
    'lkZW1wb3RlbmN5S2V5EhkKCGdyb3VwX2lkGAIgASgJUgdncm91cElkEiUKC2Rlc2NyaXB0aW9u'
    'GAMgASgJSABSC2Rlc2NyaXB0aW9uiAEBEi0KEGluZm9fYWRtaW5zX29ubHkYBCABKAhIAVIOaW'
    '5mb0FkbWluc09ubHmIAQESGQoFbXV0ZWQYBSABKAhIAlIFbXV0ZWSIAQESIAoJYmVhY29uX2lk'
    'GAYgASgJSANSCGJlYWNvbklkiAEBEisKD2F2YXRhcl9tZWRpYV9pZBgHIAEoCUgEUg1hdmF0YX'
    'JNZWRpYUlkiAEBQg4KDF9kZXNjcmlwdGlvbkITChFfaW5mb19hZG1pbnNfb25seUIICgZfbXV0'
    'ZWRCDAoKX2JlYWNvbl9pZEISChBfYXZhdGFyX21lZGlhX2lk');

@$core.Deprecated('Use updateGroupSettingsResponseDescriptor instead')
const UpdateGroupSettingsResponse$json = {
  '1': 'UpdateGroupSettingsResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `UpdateGroupSettingsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateGroupSettingsResponseDescriptor =
    $convert.base64Decode(
        'ChtVcGRhdGVHcm91cFNldHRpbmdzUmVzcG9uc2USMQoFZ3JvdXAYASABKAsyGy5kemVyb3RoLm'
        '1lc3NhZ2luZy52MS5Hcm91cFIFZ3JvdXA=');

@$core.Deprecated('Use createChatMediaUploadRequestDescriptor instead')
const CreateChatMediaUploadRequest$json = {
  '1': 'CreateChatMediaUploadRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'conversation_id', '3': 2, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'group_id', '3': 3, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'size_bytes', '3': 4, '4': 1, '5': 3, '10': 'sizeBytes'},
    {'1': 'content_md5', '3': 5, '4': 1, '5': 9, '10': 'contentMd5'},
  ],
};

/// Descriptor for `CreateChatMediaUploadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createChatMediaUploadRequestDescriptor = $convert.base64Decode(
    'ChxDcmVhdGVDaGF0TWVkaWFVcGxvYWRSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCV'
    'IOaWRlbXBvdGVuY3lLZXkSJwoPY29udmVyc2F0aW9uX2lkGAIgASgJUg5jb252ZXJzYXRpb25J'
    'ZBIZCghncm91cF9pZBgDIAEoCVIHZ3JvdXBJZBIdCgpzaXplX2J5dGVzGAQgASgDUglzaXplQn'
    'l0ZXMSHwoLY29udGVudF9tZDUYBSABKAlSCmNvbnRlbnRNZDU=');

@$core.Deprecated('Use createChatMediaUploadResponseDescriptor instead')
const CreateChatMediaUploadResponse$json = {
  '1': 'CreateChatMediaUploadResponse',
  '2': [
    {'1': 'object_id', '3': 1, '4': 1, '5': 9, '10': 'objectId'},
    {'1': 'upload_url', '3': 2, '4': 1, '5': 9, '10': 'uploadUrl'},
    {
      '1': 'upload_headers',
      '3': 3,
      '4': 3,
      '5': 11,
      '6':
          '.dzeroth.messaging.v1.CreateChatMediaUploadResponse.UploadHeadersEntry',
      '10': 'uploadHeaders'
    },
    {
      '1': 'delete_after',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'deleteAfter'
    },
  ],
  '3': [CreateChatMediaUploadResponse_UploadHeadersEntry$json],
};

@$core.Deprecated('Use createChatMediaUploadResponseDescriptor instead')
const CreateChatMediaUploadResponse_UploadHeadersEntry$json = {
  '1': 'UploadHeadersEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `CreateChatMediaUploadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createChatMediaUploadResponseDescriptor = $convert.base64Decode(
    'Ch1DcmVhdGVDaGF0TWVkaWFVcGxvYWRSZXNwb25zZRIbCglvYmplY3RfaWQYASABKAlSCG9iam'
    'VjdElkEh0KCnVwbG9hZF91cmwYAiABKAlSCXVwbG9hZFVybBJtCg51cGxvYWRfaGVhZGVycxgD'
    'IAMoCzJGLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkNyZWF0ZUNoYXRNZWRpYVVwbG9hZFJlc3Bvbn'
    'NlLlVwbG9hZEhlYWRlcnNFbnRyeVINdXBsb2FkSGVhZGVycxI9CgxkZWxldGVfYWZ0ZXIYBCAB'
    'KAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgtkZWxldGVBZnRlchpAChJVcGxvYWRIZW'
    'FkZXJzRW50cnkSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiABKAlSBXZhbHVlOgI4AQ==');

@$core.Deprecated('Use getChatMediaDownloadRequestDescriptor instead')
const GetChatMediaDownloadRequest$json = {
  '1': 'GetChatMediaDownloadRequest',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'object_id', '3': 3, '4': 1, '5': 9, '10': 'objectId'},
  ],
};

/// Descriptor for `GetChatMediaDownloadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getChatMediaDownloadRequestDescriptor =
    $convert.base64Decode(
        'ChtHZXRDaGF0TWVkaWFEb3dubG9hZFJlcXVlc3QSJwoPY29udmVyc2F0aW9uX2lkGAEgASgJUg'
        '5jb252ZXJzYXRpb25JZBIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBIbCglvYmplY3RfaWQY'
        'AyABKAlSCG9iamVjdElk');

@$core.Deprecated('Use getChatMediaDownloadResponseDescriptor instead')
const GetChatMediaDownloadResponse$json = {
  '1': 'GetChatMediaDownloadResponse',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '10': 'url'},
  ],
};

/// Descriptor for `GetChatMediaDownloadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getChatMediaDownloadResponseDescriptor =
    $convert.base64Decode(
        'ChxHZXRDaGF0TWVkaWFEb3dubG9hZFJlc3BvbnNlEhAKA3VybBgBIAEoCVIDdXJs');

@$core.Deprecated('Use createArchiveUploadRequestDescriptor instead')
const CreateArchiveUploadRequest$json = {
  '1': 'CreateArchiveUploadRequest',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'file', '3': 2, '4': 1, '5': 13, '10': 'file'},
    {'1': 'size_bytes', '3': 3, '4': 1, '5': 3, '10': 'sizeBytes'},
    {'1': 'content_md5', '3': 4, '4': 1, '5': 9, '10': 'contentMd5'},
    {'1': 'backup', '3': 5, '4': 1, '5': 8, '10': 'backup'},
  ],
};

/// Descriptor for `CreateArchiveUploadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createArchiveUploadRequestDescriptor = $convert.base64Decode(
    'ChpDcmVhdGVBcmNoaXZlVXBsb2FkUmVxdWVzdBIdCgphcmNoaXZlX2lkGAEgASgJUglhcmNoaX'
    'ZlSWQSEgoEZmlsZRgCIAEoDVIEZmlsZRIdCgpzaXplX2J5dGVzGAMgASgDUglzaXplQnl0ZXMS'
    'HwoLY29udGVudF9tZDUYBCABKAlSCmNvbnRlbnRNZDUSFgoGYmFja3VwGAUgASgIUgZiYWNrdX'
    'A=');

@$core.Deprecated('Use createArchiveUploadResponseDescriptor instead')
const CreateArchiveUploadResponse$json = {
  '1': 'CreateArchiveUploadResponse',
  '2': [
    {'1': 'upload_url', '3': 1, '4': 1, '5': 9, '10': 'uploadUrl'},
    {
      '1': 'upload_headers',
      '3': 2,
      '4': 3,
      '5': 11,
      '6':
          '.dzeroth.messaging.v1.CreateArchiveUploadResponse.UploadHeadersEntry',
      '10': 'uploadHeaders'
    },
  ],
  '3': [CreateArchiveUploadResponse_UploadHeadersEntry$json],
};

@$core.Deprecated('Use createArchiveUploadResponseDescriptor instead')
const CreateArchiveUploadResponse_UploadHeadersEntry$json = {
  '1': 'UploadHeadersEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `CreateArchiveUploadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createArchiveUploadResponseDescriptor = $convert.base64Decode(
    'ChtDcmVhdGVBcmNoaXZlVXBsb2FkUmVzcG9uc2USHQoKdXBsb2FkX3VybBgBIAEoCVIJdXBsb2'
    'FkVXJsEmsKDnVwbG9hZF9oZWFkZXJzGAIgAygLMkQuZHplcm90aC5tZXNzYWdpbmcudjEuQ3Jl'
    'YXRlQXJjaGl2ZVVwbG9hZFJlc3BvbnNlLlVwbG9hZEhlYWRlcnNFbnRyeVINdXBsb2FkSGVhZG'
    'VycxpAChJVcGxvYWRIZWFkZXJzRW50cnkSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiAB'
    'KAlSBXZhbHVlOgI4AQ==');

@$core.Deprecated('Use offerArchiveRequestDescriptor instead')
const OfferArchiveRequest$json = {
  '1': 'OfferArchiveRequest',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'sender_device_id', '3': 2, '4': 1, '5': 9, '10': 'senderDeviceId'},
    {'1': 'target_device_id', '3': 3, '4': 1, '5': 9, '10': 'targetDeviceId'},
    {'1': 'welcome', '3': 4, '4': 1, '5': 12, '10': 'welcome'},
    {'1': 'header', '3': 5, '4': 1, '5': 12, '10': 'header'},
    {'1': 'files', '3': 6, '4': 1, '5': 13, '10': 'files'},
  ],
};

/// Descriptor for `OfferArchiveRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List offerArchiveRequestDescriptor = $convert.base64Decode(
    'ChNPZmZlckFyY2hpdmVSZXF1ZXN0Eh0KCmFyY2hpdmVfaWQYASABKAlSCWFyY2hpdmVJZBIoCh'
    'BzZW5kZXJfZGV2aWNlX2lkGAIgASgJUg5zZW5kZXJEZXZpY2VJZBIoChB0YXJnZXRfZGV2aWNl'
    'X2lkGAMgASgJUg50YXJnZXREZXZpY2VJZBIYCgd3ZWxjb21lGAQgASgMUgd3ZWxjb21lEhYKBm'
    'hlYWRlchgFIAEoDFIGaGVhZGVyEhQKBWZpbGVzGAYgASgNUgVmaWxlcw==');

@$core.Deprecated('Use offerArchiveResponseDescriptor instead')
const OfferArchiveResponse$json = {
  '1': 'OfferArchiveResponse',
};

/// Descriptor for `OfferArchiveResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List offerArchiveResponseDescriptor =
    $convert.base64Decode('ChRPZmZlckFyY2hpdmVSZXNwb25zZQ==');

@$core.Deprecated('Use listArchivesRequestDescriptor instead')
const ListArchivesRequest$json = {
  '1': 'ListArchivesRequest',
  '2': [
    {'1': 'device_id', '3': 1, '4': 1, '5': 9, '10': 'deviceId'},
  ],
};

/// Descriptor for `ListArchivesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listArchivesRequestDescriptor =
    $convert.base64Decode(
        'ChNMaXN0QXJjaGl2ZXNSZXF1ZXN0EhsKCWRldmljZV9pZBgBIAEoCVIIZGV2aWNlSWQ=');

@$core.Deprecated('Use listArchivesResponseDescriptor instead')
const ListArchivesResponse$json = {
  '1': 'ListArchivesResponse',
  '2': [
    {
      '1': 'archives',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Archive',
      '10': 'archives'
    },
  ],
};

/// Descriptor for `ListArchivesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listArchivesResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0QXJjaGl2ZXNSZXNwb25zZRI5CghhcmNoaXZlcxgBIAMoCzIdLmR6ZXJvdGgubWVzc2'
    'FnaW5nLnYxLkFyY2hpdmVSCGFyY2hpdmVz');

@$core.Deprecated('Use archiveDescriptor instead')
const Archive$json = {
  '1': 'Archive',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'sender_device_id', '3': 2, '4': 1, '5': 9, '10': 'senderDeviceId'},
    {'1': 'welcome', '3': 3, '4': 1, '5': 12, '10': 'welcome'},
    {'1': 'header', '3': 4, '4': 1, '5': 12, '10': 'header'},
    {'1': 'files', '3': 5, '4': 1, '5': 13, '10': 'files'},
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'expires_at',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `Archive`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List archiveDescriptor = $convert.base64Decode(
    'CgdBcmNoaXZlEh0KCmFyY2hpdmVfaWQYASABKAlSCWFyY2hpdmVJZBIoChBzZW5kZXJfZGV2aW'
    'NlX2lkGAIgASgJUg5zZW5kZXJEZXZpY2VJZBIYCgd3ZWxjb21lGAMgASgMUgd3ZWxjb21lEhYK'
    'BmhlYWRlchgEIAEoDFIGaGVhZGVyEhQKBWZpbGVzGAUgASgNUgVmaWxlcxI5CgpjcmVhdGVkX2'
    'F0GAYgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0EjkKCmV4cGly'
    'ZXNfYXQYByABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUglleHBpcmVzQXQ=');

@$core.Deprecated('Use getArchiveDownloadRequestDescriptor instead')
const GetArchiveDownloadRequest$json = {
  '1': 'GetArchiveDownloadRequest',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'file', '3': 3, '4': 1, '5': 13, '10': 'file'},
    {'1': 'backup', '3': 4, '4': 1, '5': 8, '10': 'backup'},
  ],
};

/// Descriptor for `GetArchiveDownloadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getArchiveDownloadRequestDescriptor = $convert.base64Decode(
    'ChlHZXRBcmNoaXZlRG93bmxvYWRSZXF1ZXN0Eh0KCmFyY2hpdmVfaWQYASABKAlSCWFyY2hpdm'
    'VJZBIbCglkZXZpY2VfaWQYAiABKAlSCGRldmljZUlkEhIKBGZpbGUYAyABKA1SBGZpbGUSFgoG'
    'YmFja3VwGAQgASgIUgZiYWNrdXA=');

@$core.Deprecated('Use getArchiveDownloadResponseDescriptor instead')
const GetArchiveDownloadResponse$json = {
  '1': 'GetArchiveDownloadResponse',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '10': 'url'},
  ],
};

/// Descriptor for `GetArchiveDownloadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getArchiveDownloadResponseDescriptor =
    $convert.base64Decode(
        'ChpHZXRBcmNoaXZlRG93bmxvYWRSZXNwb25zZRIQCgN1cmwYASABKAlSA3VybA==');

@$core.Deprecated('Use deleteArchiveRequestDescriptor instead')
const DeleteArchiveRequest$json = {
  '1': 'DeleteArchiveRequest',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'backup', '3': 2, '4': 1, '5': 8, '10': 'backup'},
  ],
};

/// Descriptor for `DeleteArchiveRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteArchiveRequestDescriptor = $convert.base64Decode(
    'ChREZWxldGVBcmNoaXZlUmVxdWVzdBIdCgphcmNoaXZlX2lkGAEgASgJUglhcmNoaXZlSWQSFg'
    'oGYmFja3VwGAIgASgIUgZiYWNrdXA=');

@$core.Deprecated('Use deleteArchiveResponseDescriptor instead')
const DeleteArchiveResponse$json = {
  '1': 'DeleteArchiveResponse',
};

/// Descriptor for `DeleteArchiveResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteArchiveResponseDescriptor =
    $convert.base64Decode('ChVEZWxldGVBcmNoaXZlUmVzcG9uc2U=');

@$core.Deprecated('Use putBackupRequestDescriptor instead')
const PutBackupRequest$json = {
  '1': 'PutBackupRequest',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'header', '3': 3, '4': 1, '5': 12, '10': 'header'},
    {'1': 'files', '3': 4, '4': 1, '5': 13, '10': 'files'},
  ],
};

/// Descriptor for `PutBackupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List putBackupRequestDescriptor = $convert.base64Decode(
    'ChBQdXRCYWNrdXBSZXF1ZXN0Eh0KCmFyY2hpdmVfaWQYASABKAlSCWFyY2hpdmVJZBIbCglkZX'
    'ZpY2VfaWQYAiABKAlSCGRldmljZUlkEhYKBmhlYWRlchgDIAEoDFIGaGVhZGVyEhQKBWZpbGVz'
    'GAQgASgNUgVmaWxlcw==');

@$core.Deprecated('Use putBackupResponseDescriptor instead')
const PutBackupResponse$json = {
  '1': 'PutBackupResponse',
  '2': [
    {
      '1': 'expires_at',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `PutBackupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List putBackupResponseDescriptor = $convert.base64Decode(
    'ChFQdXRCYWNrdXBSZXNwb25zZRI5CgpleHBpcmVzX2F0GAEgASgLMhouZ29vZ2xlLnByb3RvYn'
    'VmLlRpbWVzdGFtcFIJZXhwaXJlc0F0');

@$core.Deprecated('Use listBackupsRequestDescriptor instead')
const ListBackupsRequest$json = {
  '1': 'ListBackupsRequest',
};

/// Descriptor for `ListBackupsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listBackupsRequestDescriptor =
    $convert.base64Decode('ChJMaXN0QmFja3Vwc1JlcXVlc3Q=');

@$core.Deprecated('Use listBackupsResponseDescriptor instead')
const ListBackupsResponse$json = {
  '1': 'ListBackupsResponse',
  '2': [
    {
      '1': 'backups',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Backup',
      '10': 'backups'
    },
  ],
};

/// Descriptor for `ListBackupsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listBackupsResponseDescriptor = $convert.base64Decode(
    'ChNMaXN0QmFja3Vwc1Jlc3BvbnNlEjYKB2JhY2t1cHMYASADKAsyHC5kemVyb3RoLm1lc3NhZ2'
    'luZy52MS5CYWNrdXBSB2JhY2t1cHM=');

@$core.Deprecated('Use backupDescriptor instead')
const Backup$json = {
  '1': 'Backup',
  '2': [
    {'1': 'archive_id', '3': 1, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'header', '3': 3, '4': 1, '5': 12, '10': 'header'},
    {'1': 'files', '3': 4, '4': 1, '5': 13, '10': 'files'},
    {
      '1': 'created_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'expires_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `Backup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backupDescriptor = $convert.base64Decode(
    'CgZCYWNrdXASHQoKYXJjaGl2ZV9pZBgBIAEoCVIJYXJjaGl2ZUlkEhsKCWRldmljZV9pZBgCIA'
    'EoCVIIZGV2aWNlSWQSFgoGaGVhZGVyGAMgASgMUgZoZWFkZXISFAoFZmlsZXMYBCABKA1SBWZp'
    'bGVzEjkKCmNyZWF0ZWRfYXQYBSABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcm'
    'VhdGVkQXQSOQoKZXhwaXJlc19hdBgGIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBS'
    'CWV4cGlyZXNBdA==');

@$core.Deprecated('Use archiveHeaderDescriptor instead')
const ArchiveHeader$json = {
  '1': 'ArchiveHeader',
  '2': [
    {'1': 'version', '3': 1, '4': 1, '5': 13, '10': 'version'},
    {'1': 'archive_id', '3': 2, '4': 1, '5': 9, '10': 'archiveId'},
    {'1': 'key', '3': 3, '4': 1, '5': 12, '10': 'key'},
    {'1': 'file_sizes', '3': 4, '4': 3, '5': 3, '10': 'fileSizes'},
    {'1': 'messages', '3': 5, '4': 1, '5': 13, '10': 'messages'},
    {'1': 'created_at_micros', '3': 6, '4': 1, '5': 3, '10': 'createdAtMicros'},
  ],
};

/// Descriptor for `ArchiveHeader`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List archiveHeaderDescriptor = $convert.base64Decode(
    'Cg1BcmNoaXZlSGVhZGVyEhgKB3ZlcnNpb24YASABKA1SB3ZlcnNpb24SHQoKYXJjaGl2ZV9pZB'
    'gCIAEoCVIJYXJjaGl2ZUlkEhAKA2tleRgDIAEoDFIDa2V5Eh0KCmZpbGVfc2l6ZXMYBCADKANS'
    'CWZpbGVTaXplcxIaCghtZXNzYWdlcxgFIAEoDVIIbWVzc2FnZXMSKgoRY3JlYXRlZF9hdF9taW'
    'Nyb3MYBiABKANSD2NyZWF0ZWRBdE1pY3Jvcw==');

@$core.Deprecated('Use archivedMessageDescriptor instead')
const ArchivedMessage$json = {
  '1': 'ArchivedMessage',
  '2': [
    {'1': 'conversation_id', '3': 1, '4': 1, '5': 9, '10': 'conversationId'},
    {'1': 'is_group', '3': 2, '4': 1, '5': 8, '10': 'isGroup'},
    {'1': 'message_id', '3': 3, '4': 1, '5': 9, '10': 'messageId'},
    {'1': 'created_at_micros', '3': 4, '4': 1, '5': 3, '10': 'createdAtMicros'},
    {'1': 'mine', '3': 5, '4': 1, '5': 8, '10': 'mine'},
    {'1': 'generation', '3': 6, '4': 1, '5': 13, '10': 'generation'},
    {'1': 'epoch', '3': 7, '4': 1, '5': 3, '10': 'epoch'},
    {'1': 'content', '3': 8, '4': 1, '5': 12, '10': 'content'},
    {'1': 'original_content', '3': 9, '4': 1, '5': 12, '10': 'originalContent'},
    {'1': 'edited_at_micros', '3': 10, '4': 1, '5': 3, '10': 'editedAtMicros'},
    {
      '1': 'expires_at_micros',
      '3': 11,
      '4': 1,
      '5': 3,
      '10': 'expiresAtMicros'
    },
    {'1': 'sender_device_id', '3': 12, '4': 1, '5': 12, '10': 'senderDeviceId'},
    {'1': 'checked_as', '3': 13, '4': 1, '5': 9, '10': 'checkedAs'},
    {'1': 'control_kind', '3': 14, '4': 1, '5': 13, '10': 'controlKind'},
    {'1': 'delivery_state', '3': 15, '4': 1, '5': 13, '10': 'deliveryState'},
  ],
};

/// Descriptor for `ArchivedMessage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List archivedMessageDescriptor = $convert.base64Decode(
    'Cg9BcmNoaXZlZE1lc3NhZ2USJwoPY29udmVyc2F0aW9uX2lkGAEgASgJUg5jb252ZXJzYXRpb2'
    '5JZBIZCghpc19ncm91cBgCIAEoCFIHaXNHcm91cBIdCgptZXNzYWdlX2lkGAMgASgJUgltZXNz'
    'YWdlSWQSKgoRY3JlYXRlZF9hdF9taWNyb3MYBCABKANSD2NyZWF0ZWRBdE1pY3JvcxISCgRtaW'
    '5lGAUgASgIUgRtaW5lEh4KCmdlbmVyYXRpb24YBiABKA1SCmdlbmVyYXRpb24SFAoFZXBvY2gY'
    'ByABKANSBWVwb2NoEhgKB2NvbnRlbnQYCCABKAxSB2NvbnRlbnQSKQoQb3JpZ2luYWxfY29udG'
    'VudBgJIAEoDFIPb3JpZ2luYWxDb250ZW50EigKEGVkaXRlZF9hdF9taWNyb3MYCiABKANSDmVk'
    'aXRlZEF0TWljcm9zEioKEWV4cGlyZXNfYXRfbWljcm9zGAsgASgDUg9leHBpcmVzQXRNaWNyb3'
    'MSKAoQc2VuZGVyX2RldmljZV9pZBgMIAEoDFIOc2VuZGVyRGV2aWNlSWQSHQoKY2hlY2tlZF9h'
    'cxgNIAEoCVIJY2hlY2tlZEFzEiEKDGNvbnRyb2xfa2luZBgOIAEoDVILY29udHJvbEtpbmQSJQ'
    'oOZGVsaXZlcnlfc3RhdGUYDyABKA1SDWRlbGl2ZXJ5U3RhdGU=');

@$core.Deprecated('Use addGroupMembersRequestDescriptor instead')
const AddGroupMembersRequest$json = {
  '1': 'AddGroupMembersRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'member_ids', '3': 3, '4': 3, '5': 9, '8': {}, '10': 'memberIds'},
    {
      '1': 'mls',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMlsChange',
      '10': 'mls'
    },
    {'1': 'mls_generation', '3': 5, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 6, '4': 1, '5': 4, '10': 'mlsEpoch'},
  ],
};

/// Descriptor for `AddGroupMembersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addGroupMembersRequestDescriptor = $convert.base64Decode(
    'ChZBZGRHcm91cE1lbWJlcnNSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaWRlbX'
    'BvdGVuY3lLZXkSGQoIZ3JvdXBfaWQYAiABKAlSB2dyb3VwSWQSIwoKbWVtYmVyX2lkcxgDIAMo'
    'CUIE6OAYAVIJbWVtYmVySWRzEjYKA21scxgEIAEoCzIkLmR6ZXJvdGgubWVzc2FnaW5nLnYxLk'
    'dyb3VwTWxzQ2hhbmdlUgNtbHMSJQoObWxzX2dlbmVyYXRpb24YBSABKARSDW1sc0dlbmVyYXRp'
    'b24SGwoJbWxzX2Vwb2NoGAYgASgEUghtbHNFcG9jaA==');

@$core.Deprecated('Use addGroupMembersResponseDescriptor instead')
const AddGroupMembersResponse$json = {
  '1': 'AddGroupMembersResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `AddGroupMembersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List addGroupMembersResponseDescriptor =
    $convert.base64Decode(
        'ChdBZGRHcm91cE1lbWJlcnNSZXNwb25zZRIxCgVncm91cBgBIAEoCzIbLmR6ZXJvdGgubWVzc2'
        'FnaW5nLnYxLkdyb3VwUgVncm91cA==');

@$core.Deprecated('Use removeGroupMemberRequestDescriptor instead')
const RemoveGroupMemberRequest$json = {
  '1': 'RemoveGroupMemberRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'user_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {
      '1': 'mls',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMlsChange',
      '10': 'mls'
    },
    {'1': 'mls_generation', '3': 5, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 6, '4': 1, '5': 4, '10': 'mlsEpoch'},
  ],
};

/// Descriptor for `RemoveGroupMemberRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeGroupMemberRequestDescriptor = $convert.base64Decode(
    'ChhSZW1vdmVHcm91cE1lbWJlclJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZG'
    'VtcG90ZW5jeUtleRIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBIdCgd1c2VyX2lkGAMgASgJ'
    'QgTo4BgBUgZ1c2VySWQSNgoDbWxzGAQgASgLMiQuZHplcm90aC5tZXNzYWdpbmcudjEuR3JvdX'
    'BNbHNDaGFuZ2VSA21scxIlCg5tbHNfZ2VuZXJhdGlvbhgFIAEoBFINbWxzR2VuZXJhdGlvbhIb'
    'CgltbHNfZXBvY2gYBiABKARSCG1sc0Vwb2No');

@$core.Deprecated('Use removeGroupMemberResponseDescriptor instead')
const RemoveGroupMemberResponse$json = {
  '1': 'RemoveGroupMemberResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `RemoveGroupMemberResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List removeGroupMemberResponseDescriptor =
    $convert.base64Decode(
        'ChlSZW1vdmVHcm91cE1lbWJlclJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC5tZX'
        'NzYWdpbmcudjEuR3JvdXBSBWdyb3Vw');

@$core.Deprecated('Use setGroupAdminRequestDescriptor instead')
const SetGroupAdminRequest$json = {
  '1': 'SetGroupAdminRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'user_id', '3': 3, '4': 1, '5': 9, '8': {}, '10': 'userId'},
    {'1': 'admin', '3': 4, '4': 1, '5': 8, '10': 'admin'},
  ],
};

/// Descriptor for `SetGroupAdminRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setGroupAdminRequestDescriptor = $convert.base64Decode(
    'ChRTZXRHcm91cEFkbWluUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW1wb3'
    'RlbmN5S2V5EhkKCGdyb3VwX2lkGAIgASgJUgdncm91cElkEh0KB3VzZXJfaWQYAyABKAlCBOjg'
    'GAFSBnVzZXJJZBIUCgVhZG1pbhgEIAEoCFIFYWRtaW4=');

@$core.Deprecated('Use setGroupAdminResponseDescriptor instead')
const SetGroupAdminResponse$json = {
  '1': 'SetGroupAdminResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `SetGroupAdminResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setGroupAdminResponseDescriptor = $convert.base64Decode(
    'ChVTZXRHcm91cEFkbWluUmVzcG9uc2USMQoFZ3JvdXAYASABKAsyGy5kemVyb3RoLm1lc3NhZ2'
    'luZy52MS5Hcm91cFIFZ3JvdXA=');

@$core.Deprecated('Use sendGroupMessageRequestDescriptor instead')
const SendGroupMessageRequest$json = {
  '1': 'SendGroupMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'text', '3': 3, '4': 1, '5': 9, '10': 'text'},
    {'1': 'ciphertext', '3': 4, '4': 1, '5': 12, '10': 'ciphertext'},
    {'1': 'mls_generation', '3': 5, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 6, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'report_commitment',
      '3': 7,
      '4': 1,
      '5': 12,
      '10': 'reportCommitment'
    },
    {'1': 'control_message', '3': 8, '4': 1, '5': 8, '10': 'controlMessage'},
  ],
};

/// Descriptor for `SendGroupMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sendGroupMessageRequestDescriptor = $convert.base64Decode(
    'ChdTZW5kR3JvdXBNZXNzYWdlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW'
    '1wb3RlbmN5S2V5EhkKCGdyb3VwX2lkGAIgASgJUgdncm91cElkEhIKBHRleHQYAyABKAlSBHRl'
    'eHQSHgoKY2lwaGVydGV4dBgEIAEoDFIKY2lwaGVydGV4dBIlCg5tbHNfZ2VuZXJhdGlvbhgFIA'
    'EoBFINbWxzR2VuZXJhdGlvbhIbCgltbHNfZXBvY2gYBiABKARSCG1sc0Vwb2NoEisKEXJlcG9y'
    'dF9jb21taXRtZW50GAcgASgMUhByZXBvcnRDb21taXRtZW50EicKD2NvbnRyb2xfbWVzc2FnZR'
    'gIIAEoCFIOY29udHJvbE1lc3NhZ2U=');

@$core.Deprecated('Use sendGroupMessageResponseDescriptor instead')
const SendGroupMessageResponse$json = {
  '1': 'SendGroupMessageResponse',
  '2': [
    {
      '1': 'message',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMessage',
      '10': 'message'
    },
  ],
};

/// Descriptor for `SendGroupMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sendGroupMessageResponseDescriptor =
    $convert.base64Decode(
        'ChhTZW5kR3JvdXBNZXNzYWdlUmVzcG9uc2USPAoHbWVzc2FnZRgBIAEoCzIiLmR6ZXJvdGgubW'
        'Vzc2FnaW5nLnYxLkdyb3VwTWVzc2FnZVIHbWVzc2FnZQ==');

@$core.Deprecated('Use listGroupMessagesRequestDescriptor instead')
const ListGroupMessagesRequest$json = {
  '1': 'ListGroupMessagesRequest',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'page_size', '3': 2, '4': 1, '5': 5, '10': 'pageSize'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'since_token', '3': 4, '4': 1, '5': 9, '10': 'sinceToken'},
  ],
};

/// Descriptor for `ListGroupMessagesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupMessagesRequestDescriptor = $convert.base64Decode(
    'ChhMaXN0R3JvdXBNZXNzYWdlc1JlcXVlc3QSGQoIZ3JvdXBfaWQYASABKAlSB2dyb3VwSWQSGw'
    'oJcGFnZV9zaXplGAIgASgFUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAMgASgJUglwYWdlVG9r'
    'ZW4SHwoLc2luY2VfdG9rZW4YBCABKAlSCnNpbmNlVG9rZW4=');

@$core.Deprecated('Use listGroupMessagesResponseDescriptor instead')
const ListGroupMessagesResponse$json = {
  '1': 'ListGroupMessagesResponse',
  '2': [
    {
      '1': 'messages',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMessage',
      '10': 'messages'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {'1': 'since_token', '3': 3, '4': 1, '5': 9, '10': 'sinceToken'},
    {
      '1': 'group',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `ListGroupMessagesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupMessagesResponseDescriptor = $convert.base64Decode(
    'ChlMaXN0R3JvdXBNZXNzYWdlc1Jlc3BvbnNlEj4KCG1lc3NhZ2VzGAEgAygLMiIuZHplcm90aC'
    '5tZXNzYWdpbmcudjEuR3JvdXBNZXNzYWdlUghtZXNzYWdlcxImCg9uZXh0X3BhZ2VfdG9rZW4Y'
    'AiABKAlSDW5leHRQYWdlVG9rZW4SHwoLc2luY2VfdG9rZW4YAyABKAlSCnNpbmNlVG9rZW4SMQ'
    'oFZ3JvdXAYBCABKAsyGy5kemVyb3RoLm1lc3NhZ2luZy52MS5Hcm91cFIFZ3JvdXA=');

@$core.Deprecated('Use markGroupReadRequestDescriptor instead')
const MarkGroupReadRequest$json = {
  '1': 'MarkGroupReadRequest',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
  ],
};

/// Descriptor for `MarkGroupReadRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markGroupReadRequestDescriptor =
    $convert.base64Decode(
        'ChRNYXJrR3JvdXBSZWFkUmVxdWVzdBIZCghncm91cF9pZBgBIAEoCVIHZ3JvdXBJZA==');

@$core.Deprecated('Use markGroupReadResponseDescriptor instead')
const MarkGroupReadResponse$json = {
  '1': 'MarkGroupReadResponse',
};

/// Descriptor for `MarkGroupReadResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List markGroupReadResponseDescriptor =
    $convert.base64Decode('ChVNYXJrR3JvdXBSZWFkUmVzcG9uc2U=');

@$core.Deprecated('Use editGroupMessageRequestDescriptor instead')
const EditGroupMessageRequest$json = {
  '1': 'EditGroupMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'message_id', '3': 3, '4': 1, '5': 9, '10': 'messageId'},
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `EditGroupMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editGroupMessageRequestDescriptor = $convert.base64Decode(
    'ChdFZGl0R3JvdXBNZXNzYWdlUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW'
    '1wb3RlbmN5S2V5EhkKCGdyb3VwX2lkGAIgASgJUgdncm91cElkEh0KCm1lc3NhZ2VfaWQYAyAB'
    'KAlSCW1lc3NhZ2VJZBISCgR0ZXh0GAQgASgJUgR0ZXh0');

@$core.Deprecated('Use editGroupMessageResponseDescriptor instead')
const EditGroupMessageResponse$json = {
  '1': 'EditGroupMessageResponse',
  '2': [
    {
      '1': 'message',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMessage',
      '10': 'message'
    },
  ],
};

/// Descriptor for `EditGroupMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editGroupMessageResponseDescriptor =
    $convert.base64Decode(
        'ChhFZGl0R3JvdXBNZXNzYWdlUmVzcG9uc2USPAoHbWVzc2FnZRgBIAEoCzIiLmR6ZXJvdGgubW'
        'Vzc2FnaW5nLnYxLkdyb3VwTWVzc2FnZVIHbWVzc2FnZQ==');

@$core.Deprecated('Use unsendGroupMessageRequestDescriptor instead')
const UnsendGroupMessageRequest$json = {
  '1': 'UnsendGroupMessageRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'message_id', '3': 3, '4': 1, '5': 9, '10': 'messageId'},
  ],
};

/// Descriptor for `UnsendGroupMessageRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unsendGroupMessageRequestDescriptor = $convert.base64Decode(
    'ChlVbnNlbmRHcm91cE1lc3NhZ2VSZXF1ZXN0EicKD2lkZW1wb3RlbmN5X2tleRgBIAEoCVIOaW'
    'RlbXBvdGVuY3lLZXkSGQoIZ3JvdXBfaWQYAiABKAlSB2dyb3VwSWQSHQoKbWVzc2FnZV9pZBgD'
    'IAEoCVIJbWVzc2FnZUlk');

@$core.Deprecated('Use unsendGroupMessageResponseDescriptor instead')
const UnsendGroupMessageResponse$json = {
  '1': 'UnsendGroupMessageResponse',
  '2': [
    {
      '1': 'message',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMessage',
      '10': 'message'
    },
  ],
};

/// Descriptor for `UnsendGroupMessageResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unsendGroupMessageResponseDescriptor =
    $convert.base64Decode(
        'ChpVbnNlbmRHcm91cE1lc3NhZ2VSZXNwb25zZRI8CgdtZXNzYWdlGAEgASgLMiIuZHplcm90aC'
        '5tZXNzYWdpbmcudjEuR3JvdXBNZXNzYWdlUgdtZXNzYWdl');

@$core.Deprecated('Use commitGroupRequestDescriptor instead')
const CommitGroupRequest$json = {
  '1': 'CommitGroupRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'mls_generation', '3': 3, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 4, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {
      '1': 'change',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMlsChange',
      '10': 'change'
    },
    {
      '1': 'removed_device_ids',
      '3': 6,
      '4': 3,
      '5': 9,
      '10': 'removedDeviceIds'
    },
  ],
};

/// Descriptor for `CommitGroupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commitGroupRequestDescriptor = $convert.base64Decode(
    'ChJDb21taXRHcm91cFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBIlCg5tbHNfZ2VuZXJhdGlvbhgDIAEo'
    'BFINbWxzR2VuZXJhdGlvbhIbCgltbHNfZXBvY2gYBCABKARSCG1sc0Vwb2NoEjwKBmNoYW5nZR'
    'gFIAEoCzIkLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdyb3VwTWxzQ2hhbmdlUgZjaGFuZ2USLAoS'
    'cmVtb3ZlZF9kZXZpY2VfaWRzGAYgAygJUhByZW1vdmVkRGV2aWNlSWRz');

@$core.Deprecated('Use commitGroupResponseDescriptor instead')
const CommitGroupResponse$json = {
  '1': 'CommitGroupResponse',
  '2': [
    {'1': 'mls_generation', '3': 1, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 2, '4': 1, '5': 4, '10': 'mlsEpoch'},
  ],
};

/// Descriptor for `CommitGroupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commitGroupResponseDescriptor = $convert.base64Decode(
    'ChNDb21taXRHcm91cFJlc3BvbnNlEiUKDm1sc19nZW5lcmF0aW9uGAEgASgEUg1tbHNHZW5lcm'
    'F0aW9uEhsKCW1sc19lcG9jaBgCIAEoBFIIbWxzRXBvY2g=');

@$core.Deprecated('Use groupCommitDescriptor instead')
const GroupCommit$json = {
  '1': 'GroupCommit',
  '2': [
    {'1': 'mls_generation', '3': 1, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 2, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'commit', '3': 3, '4': 1, '5': 12, '10': 'commit'},
    {'1': 'sender_id', '3': 4, '4': 1, '5': 9, '8': {}, '10': 'senderId'},
    {
      '1': 'created_at',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {'1': 'sender_device_id', '3': 6, '4': 1, '5': 9, '10': 'senderDeviceId'},
  ],
};

/// Descriptor for `GroupCommit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupCommitDescriptor = $convert.base64Decode(
    'CgtHcm91cENvbW1pdBIlCg5tbHNfZ2VuZXJhdGlvbhgBIAEoBFINbWxzR2VuZXJhdGlvbhIbCg'
    'ltbHNfZXBvY2gYAiABKARSCG1sc0Vwb2NoEhYKBmNvbW1pdBgDIAEoDFIGY29tbWl0EiEKCXNl'
    'bmRlcl9pZBgEIAEoCUIE6OAYAVIIc2VuZGVySWQSOQoKY3JlYXRlZF9hdBgFIAEoCzIaLmdvb2'
    'dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCWNyZWF0ZWRBdBIoChBzZW5kZXJfZGV2aWNlX2lkGAYg'
    'ASgJUg5zZW5kZXJEZXZpY2VJZA==');

@$core.Deprecated('Use listGroupCommitsRequestDescriptor instead')
const ListGroupCommitsRequest$json = {
  '1': 'ListGroupCommitsRequest',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'after_generation', '3': 2, '4': 1, '5': 4, '10': 'afterGeneration'},
    {'1': 'after_epoch', '3': 3, '4': 1, '5': 4, '10': 'afterEpoch'},
  ],
};

/// Descriptor for `ListGroupCommitsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupCommitsRequestDescriptor = $convert.base64Decode(
    'ChdMaXN0R3JvdXBDb21taXRzUmVxdWVzdBIZCghncm91cF9pZBgBIAEoCVIHZ3JvdXBJZBIpCh'
    'BhZnRlcl9nZW5lcmF0aW9uGAIgASgEUg9hZnRlckdlbmVyYXRpb24SHwoLYWZ0ZXJfZXBvY2gY'
    'AyABKARSCmFmdGVyRXBvY2g=');

@$core.Deprecated('Use listGroupCommitsResponseDescriptor instead')
const ListGroupCommitsResponse$json = {
  '1': 'ListGroupCommitsResponse',
  '2': [
    {
      '1': 'commits',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupCommit',
      '10': 'commits'
    },
    {'1': 'has_more', '3': 2, '4': 1, '5': 8, '10': 'hasMore'},
  ],
};

/// Descriptor for `ListGroupCommitsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupCommitsResponseDescriptor = $convert.base64Decode(
    'ChhMaXN0R3JvdXBDb21taXRzUmVzcG9uc2USOwoHY29tbWl0cxgBIAMoCzIhLmR6ZXJvdGgubW'
    'Vzc2FnaW5nLnYxLkdyb3VwQ29tbWl0Ugdjb21taXRzEhkKCGhhc19tb3JlGAIgASgIUgdoYXNN'
    'b3Jl');

@$core.Deprecated('Use groupWelcomeDescriptor instead')
const GroupWelcome$json = {
  '1': 'GroupWelcome',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'mls_generation', '3': 3, '4': 1, '5': 4, '10': 'mlsGeneration'},
    {'1': 'mls_epoch', '3': 4, '4': 1, '5': 4, '10': 'mlsEpoch'},
    {'1': 'welcome', '3': 5, '4': 1, '5': 12, '10': 'welcome'},
    {
      '1': 'created_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
  ],
};

/// Descriptor for `GroupWelcome`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupWelcomeDescriptor = $convert.base64Decode(
    'CgxHcm91cFdlbGNvbWUSDgoCaWQYASABKAlSAmlkEhkKCGdyb3VwX2lkGAIgASgJUgdncm91cE'
    'lkEiUKDm1sc19nZW5lcmF0aW9uGAMgASgEUg1tbHNHZW5lcmF0aW9uEhsKCW1sc19lcG9jaBgE'
    'IAEoBFIIbWxzRXBvY2gSGAoHd2VsY29tZRgFIAEoDFIHd2VsY29tZRI5CgpjcmVhdGVkX2F0GA'
    'YgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0');

@$core.Deprecated('Use listGroupWelcomesRequestDescriptor instead')
const ListGroupWelcomesRequest$json = {
  '1': 'ListGroupWelcomesRequest',
  '2': [
    {'1': 'device_id', '3': 1, '4': 1, '5': 9, '10': 'deviceId'},
  ],
};

/// Descriptor for `ListGroupWelcomesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupWelcomesRequestDescriptor =
    $convert.base64Decode(
        'ChhMaXN0R3JvdXBXZWxjb21lc1JlcXVlc3QSGwoJZGV2aWNlX2lkGAEgASgJUghkZXZpY2VJZA'
        '==');

@$core.Deprecated('Use listGroupWelcomesResponseDescriptor instead')
const ListGroupWelcomesResponse$json = {
  '1': 'ListGroupWelcomesResponse',
  '2': [
    {
      '1': 'welcomes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupWelcome',
      '10': 'welcomes'
    },
  ],
};

/// Descriptor for `ListGroupWelcomesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGroupWelcomesResponseDescriptor =
    $convert.base64Decode(
        'ChlMaXN0R3JvdXBXZWxjb21lc1Jlc3BvbnNlEj4KCHdlbGNvbWVzGAEgAygLMiIuZHplcm90aC'
        '5tZXNzYWdpbmcudjEuR3JvdXBXZWxjb21lUgh3ZWxjb21lcw==');

@$core.Deprecated('Use ackGroupWelcomesRequestDescriptor instead')
const AckGroupWelcomesRequest$json = {
  '1': 'AckGroupWelcomesRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'device_id', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'ids', '3': 3, '4': 3, '5': 9, '10': 'ids'},
  ],
};

/// Descriptor for `AckGroupWelcomesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ackGroupWelcomesRequestDescriptor = $convert.base64Decode(
    'ChdBY2tHcm91cFdlbGNvbWVzUmVxdWVzdBInCg9pZGVtcG90ZW5jeV9rZXkYASABKAlSDmlkZW'
    '1wb3RlbmN5S2V5EhsKCWRldmljZV9pZBgCIAEoCVIIZGV2aWNlSWQSEAoDaWRzGAMgAygJUgNp'
    'ZHM=');

@$core.Deprecated('Use ackGroupWelcomesResponseDescriptor instead')
const AckGroupWelcomesResponse$json = {
  '1': 'AckGroupWelcomesResponse',
};

/// Descriptor for `AckGroupWelcomesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ackGroupWelcomesResponseDescriptor =
    $convert.base64Decode('ChhBY2tHcm91cFdlbGNvbWVzUmVzcG9uc2U=');

@$core.Deprecated('Use rejoinGroupRequestDescriptor instead')
const RejoinGroupRequest$json = {
  '1': 'RejoinGroupRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'device_id', '3': 3, '4': 1, '5': 9, '10': 'deviceId'},
    {
      '1': 'bad_commit_generation',
      '3': 4,
      '4': 1,
      '5': 4,
      '10': 'badCommitGeneration'
    },
    {'1': 'bad_commit_epoch', '3': 5, '4': 1, '5': 4, '10': 'badCommitEpoch'},
  ],
};

/// Descriptor for `RejoinGroupRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rejoinGroupRequestDescriptor = $convert.base64Decode(
    'ChJSZWpvaW5Hcm91cFJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg5pZGVtcG90ZW'
    '5jeUtleRIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBIbCglkZXZpY2VfaWQYAyABKAlSCGRl'
    'dmljZUlkEjIKFWJhZF9jb21taXRfZ2VuZXJhdGlvbhgEIAEoBFITYmFkQ29tbWl0R2VuZXJhdG'
    'lvbhIoChBiYWRfY29tbWl0X2Vwb2NoGAUgASgEUg5iYWRDb21taXRFcG9jaA==');

@$core.Deprecated('Use rejoinGroupResponseDescriptor instead')
const RejoinGroupResponse$json = {
  '1': 'RejoinGroupResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `RejoinGroupResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rejoinGroupResponseDescriptor = $convert.base64Decode(
    'ChNSZWpvaW5Hcm91cFJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC5tZXNzYWdpbm'
    'cudjEuR3JvdXBSBWdyb3Vw');

@$core.Deprecated('Use resetGroupEncryptionRequestDescriptor instead')
const ResetGroupEncryptionRequest$json = {
  '1': 'ResetGroupEncryptionRequest',
  '2': [
    {'1': 'idempotency_key', '3': 1, '4': 1, '5': 9, '10': 'idempotencyKey'},
    {'1': 'group_id', '3': 2, '4': 1, '5': 9, '10': 'groupId'},
    {
      '1': 'expected_generation',
      '3': 3,
      '4': 1,
      '5': 4,
      '10': 'expectedGeneration'
    },
    {
      '1': 'change',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.GroupMlsChange',
      '10': 'change'
    },
  ],
};

/// Descriptor for `ResetGroupEncryptionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resetGroupEncryptionRequestDescriptor = $convert.base64Decode(
    'ChtSZXNldEdyb3VwRW5jcnlwdGlvblJlcXVlc3QSJwoPaWRlbXBvdGVuY3lfa2V5GAEgASgJUg'
    '5pZGVtcG90ZW5jeUtleRIZCghncm91cF9pZBgCIAEoCVIHZ3JvdXBJZBIvChNleHBlY3RlZF9n'
    'ZW5lcmF0aW9uGAMgASgEUhJleHBlY3RlZEdlbmVyYXRpb24SPAoGY2hhbmdlGAQgASgLMiQuZH'
    'plcm90aC5tZXNzYWdpbmcudjEuR3JvdXBNbHNDaGFuZ2VSBmNoYW5nZQ==');

@$core.Deprecated('Use resetGroupEncryptionResponseDescriptor instead')
const ResetGroupEncryptionResponse$json = {
  '1': 'ResetGroupEncryptionResponse',
  '2': [
    {
      '1': 'group',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.dzeroth.messaging.v1.Group',
      '10': 'group'
    },
  ],
};

/// Descriptor for `ResetGroupEncryptionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resetGroupEncryptionResponseDescriptor =
    $convert.base64Decode(
        'ChxSZXNldEdyb3VwRW5jcnlwdGlvblJlc3BvbnNlEjEKBWdyb3VwGAEgASgLMhsuZHplcm90aC'
        '5tZXNzYWdpbmcudjEuR3JvdXBSBWdyb3Vw');

const $core.Map<$core.String, $core.dynamic> MessagingServiceBase$json = {
  '1': 'MessagingService',
  '2': [
    {
      '1': 'SendMessage',
      '2': '.dzeroth.messaging.v1.SendMessageRequest',
      '3': '.dzeroth.messaging.v1.SendMessageResponse'
    },
    {
      '1': 'CheckPostShare',
      '2': '.dzeroth.messaging.v1.CheckPostShareRequest',
      '3': '.dzeroth.messaging.v1.CheckPostShareResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListConversations',
      '2': '.dzeroth.messaging.v1.ListConversationsRequest',
      '3': '.dzeroth.messaging.v1.ListConversationsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListMessages',
      '2': '.dzeroth.messaging.v1.ListMessagesRequest',
      '3': '.dzeroth.messaging.v1.ListMessagesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'MarkConversationRead',
      '2': '.dzeroth.messaging.v1.MarkConversationReadRequest',
      '3': '.dzeroth.messaging.v1.MarkConversationReadResponse'
    },
    {
      '1': 'AcceptMessageRequest',
      '2': '.dzeroth.messaging.v1.AcceptMessageRequestRequest',
      '3': '.dzeroth.messaging.v1.AcceptMessageRequestResponse'
    },
    {
      '1': 'DeleteConversation',
      '2': '.dzeroth.messaging.v1.DeleteConversationRequest',
      '3': '.dzeroth.messaging.v1.DeleteConversationResponse'
    },
    {
      '1': 'ListMessageSuggestions',
      '2': '.dzeroth.messaging.v1.ListMessageSuggestionsRequest',
      '3': '.dzeroth.messaging.v1.ListMessageSuggestionsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'CommitConversation',
      '2': '.dzeroth.messaging.v1.CommitConversationRequest',
      '3': '.dzeroth.messaging.v1.CommitConversationResponse'
    },
    {
      '1': 'ListConversationCommits',
      '2': '.dzeroth.messaging.v1.ListConversationCommitsRequest',
      '3': '.dzeroth.messaging.v1.ListConversationCommitsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListEpochMessages',
      '2': '.dzeroth.messaging.v1.ListEpochMessagesRequest',
      '3': '.dzeroth.messaging.v1.ListEpochMessagesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListWelcomes',
      '2': '.dzeroth.messaging.v1.ListWelcomesRequest',
      '3': '.dzeroth.messaging.v1.ListWelcomesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'AckWelcomes',
      '2': '.dzeroth.messaging.v1.AckWelcomesRequest',
      '3': '.dzeroth.messaging.v1.AckWelcomesResponse'
    },
    {
      '1': 'ListMessageTombstones',
      '2': '.dzeroth.messaging.v1.ListMessageTombstonesRequest',
      '3': '.dzeroth.messaging.v1.ListMessageTombstonesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'TombstoneOwnMessage',
      '2': '.dzeroth.messaging.v1.TombstoneOwnMessageRequest',
      '3': '.dzeroth.messaging.v1.TombstoneOwnMessageResponse'
    },
    {
      '1': 'CreateRealtimeTicket',
      '2': '.dzeroth.messaging.v1.CreateRealtimeTicketRequest',
      '3': '.dzeroth.messaging.v1.CreateRealtimeTicketResponse'
    },
    {
      '1': 'EditMessage',
      '2': '.dzeroth.messaging.v1.EditMessageRequest',
      '3': '.dzeroth.messaging.v1.EditMessageResponse'
    },
    {
      '1': 'SetMessageTimer',
      '2': '.dzeroth.messaging.v1.SetMessageTimerRequest',
      '3': '.dzeroth.messaging.v1.SetMessageTimerResponse'
    },
    {
      '1': 'UpdateChatSettings',
      '2': '.dzeroth.messaging.v1.UpdateChatSettingsRequest',
      '3': '.dzeroth.messaging.v1.UpdateChatSettingsResponse'
    },
    {
      '1': 'CreateGroup',
      '2': '.dzeroth.messaging.v1.CreateGroupRequest',
      '3': '.dzeroth.messaging.v1.CreateGroupResponse'
    },
    {
      '1': 'GetGroup',
      '2': '.dzeroth.messaging.v1.GetGroupRequest',
      '3': '.dzeroth.messaging.v1.GetGroupResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListGroups',
      '2': '.dzeroth.messaging.v1.ListGroupsRequest',
      '3': '.dzeroth.messaging.v1.ListGroupsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'RenameGroup',
      '2': '.dzeroth.messaging.v1.RenameGroupRequest',
      '3': '.dzeroth.messaging.v1.RenameGroupResponse'
    },
    {
      '1': 'AddGroupMembers',
      '2': '.dzeroth.messaging.v1.AddGroupMembersRequest',
      '3': '.dzeroth.messaging.v1.AddGroupMembersResponse'
    },
    {
      '1': 'RemoveGroupMember',
      '2': '.dzeroth.messaging.v1.RemoveGroupMemberRequest',
      '3': '.dzeroth.messaging.v1.RemoveGroupMemberResponse'
    },
    {
      '1': 'SetGroupAdmin',
      '2': '.dzeroth.messaging.v1.SetGroupAdminRequest',
      '3': '.dzeroth.messaging.v1.SetGroupAdminResponse'
    },
    {
      '1': 'SendGroupMessage',
      '2': '.dzeroth.messaging.v1.SendGroupMessageRequest',
      '3': '.dzeroth.messaging.v1.SendGroupMessageResponse'
    },
    {
      '1': 'ListGroupMessages',
      '2': '.dzeroth.messaging.v1.ListGroupMessagesRequest',
      '3': '.dzeroth.messaging.v1.ListGroupMessagesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'MarkGroupRead',
      '2': '.dzeroth.messaging.v1.MarkGroupReadRequest',
      '3': '.dzeroth.messaging.v1.MarkGroupReadResponse'
    },
    {
      '1': 'EditGroupMessage',
      '2': '.dzeroth.messaging.v1.EditGroupMessageRequest',
      '3': '.dzeroth.messaging.v1.EditGroupMessageResponse'
    },
    {
      '1': 'UnsendGroupMessage',
      '2': '.dzeroth.messaging.v1.UnsendGroupMessageRequest',
      '3': '.dzeroth.messaging.v1.UnsendGroupMessageResponse'
    },
    {
      '1': 'CommitGroup',
      '2': '.dzeroth.messaging.v1.CommitGroupRequest',
      '3': '.dzeroth.messaging.v1.CommitGroupResponse'
    },
    {
      '1': 'ListGroupCommits',
      '2': '.dzeroth.messaging.v1.ListGroupCommitsRequest',
      '3': '.dzeroth.messaging.v1.ListGroupCommitsResponse',
      '4': {'34': 1},
    },
    {
      '1': 'ListGroupWelcomes',
      '2': '.dzeroth.messaging.v1.ListGroupWelcomesRequest',
      '3': '.dzeroth.messaging.v1.ListGroupWelcomesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'AckGroupWelcomes',
      '2': '.dzeroth.messaging.v1.AckGroupWelcomesRequest',
      '3': '.dzeroth.messaging.v1.AckGroupWelcomesResponse'
    },
    {
      '1': 'RejoinGroup',
      '2': '.dzeroth.messaging.v1.RejoinGroupRequest',
      '3': '.dzeroth.messaging.v1.RejoinGroupResponse'
    },
    {
      '1': 'ResetGroupEncryption',
      '2': '.dzeroth.messaging.v1.ResetGroupEncryptionRequest',
      '3': '.dzeroth.messaging.v1.ResetGroupEncryptionResponse'
    },
    {
      '1': 'UpdateGroupSettings',
      '2': '.dzeroth.messaging.v1.UpdateGroupSettingsRequest',
      '3': '.dzeroth.messaging.v1.UpdateGroupSettingsResponse'
    },
    {
      '1': 'CreateChatMediaUpload',
      '2': '.dzeroth.messaging.v1.CreateChatMediaUploadRequest',
      '3': '.dzeroth.messaging.v1.CreateChatMediaUploadResponse'
    },
    {
      '1': 'GetChatMediaDownload',
      '2': '.dzeroth.messaging.v1.GetChatMediaDownloadRequest',
      '3': '.dzeroth.messaging.v1.GetChatMediaDownloadResponse',
      '4': {'34': 1},
    },
    {
      '1': 'CreateArchiveUpload',
      '2': '.dzeroth.messaging.v1.CreateArchiveUploadRequest',
      '3': '.dzeroth.messaging.v1.CreateArchiveUploadResponse'
    },
    {
      '1': 'OfferArchive',
      '2': '.dzeroth.messaging.v1.OfferArchiveRequest',
      '3': '.dzeroth.messaging.v1.OfferArchiveResponse'
    },
    {
      '1': 'ListArchives',
      '2': '.dzeroth.messaging.v1.ListArchivesRequest',
      '3': '.dzeroth.messaging.v1.ListArchivesResponse',
      '4': {'34': 1},
    },
    {
      '1': 'GetArchiveDownload',
      '2': '.dzeroth.messaging.v1.GetArchiveDownloadRequest',
      '3': '.dzeroth.messaging.v1.GetArchiveDownloadResponse',
      '4': {'34': 1},
    },
    {
      '1': 'DeleteArchive',
      '2': '.dzeroth.messaging.v1.DeleteArchiveRequest',
      '3': '.dzeroth.messaging.v1.DeleteArchiveResponse'
    },
    {
      '1': 'PutBackup',
      '2': '.dzeroth.messaging.v1.PutBackupRequest',
      '3': '.dzeroth.messaging.v1.PutBackupResponse'
    },
    {
      '1': 'ListBackups',
      '2': '.dzeroth.messaging.v1.ListBackupsRequest',
      '3': '.dzeroth.messaging.v1.ListBackupsResponse',
      '4': {'34': 1},
    },
  ],
};

@$core.Deprecated('Use messagingServiceDescriptor instead')
const $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
    MessagingServiceBase$messageJson = {
  '.dzeroth.messaging.v1.SendMessageRequest': SendMessageRequest$json,
  '.dzeroth.messaging.v1.MlsInit': MlsInit$json,
  '.dzeroth.messaging.v1.SendMessageResponse': SendMessageResponse$json,
  '.dzeroth.messaging.v1.Message': Message$json,
  '.google.protobuf.Timestamp': $0.Timestamp$json,
  '.dzeroth.posts.v1.EmbeddedPost': $2.EmbeddedPost$json,
  '.dzeroth.common.v1.AuthorSnapshot': $1.AuthorSnapshot$json,
  '.dzeroth.common.v1.MediaRef': $1.MediaRef$json,
  '.dzeroth.posts.v1.Poll': $2.Poll$json,
  '.dzeroth.posts.v1.PollChoice': $2.PollChoice$json,
  '.dzeroth.posts.v1.ArticlePreview': $2.ArticlePreview$json,
  '.dzeroth.stories.v1.StorySummary': $4.StorySummary$json,
  '.dzeroth.stories.v1.LeadNote': $4.LeadNote$json,
  '.dzeroth.messaging.v1.Conversation': Conversation$json,
  '.dzeroth.messaging.v1.MessagePreview': MessagePreview$json,
  '.dzeroth.messaging.v1.ChatSettings': ChatSettings$json,
  '.dzeroth.messaging.v1.CheckPostShareRequest': CheckPostShareRequest$json,
  '.dzeroth.messaging.v1.CheckPostShareResponse': CheckPostShareResponse$json,
  '.dzeroth.messaging.v1.ListConversationsRequest':
      ListConversationsRequest$json,
  '.dzeroth.messaging.v1.ListConversationsResponse':
      ListConversationsResponse$json,
  '.dzeroth.messaging.v1.ListMessagesRequest': ListMessagesRequest$json,
  '.dzeroth.messaging.v1.ListMessagesResponse': ListMessagesResponse$json,
  '.dzeroth.messaging.v1.MarkConversationReadRequest':
      MarkConversationReadRequest$json,
  '.dzeroth.messaging.v1.MarkConversationReadResponse':
      MarkConversationReadResponse$json,
  '.dzeroth.messaging.v1.AcceptMessageRequestRequest':
      AcceptMessageRequestRequest$json,
  '.dzeroth.messaging.v1.AcceptMessageRequestResponse':
      AcceptMessageRequestResponse$json,
  '.dzeroth.messaging.v1.DeleteConversationRequest':
      DeleteConversationRequest$json,
  '.dzeroth.messaging.v1.DeleteConversationResponse':
      DeleteConversationResponse$json,
  '.dzeroth.messaging.v1.ListMessageSuggestionsRequest':
      ListMessageSuggestionsRequest$json,
  '.dzeroth.messaging.v1.ListMessageSuggestionsResponse':
      ListMessageSuggestionsResponse$json,
  '.dzeroth.messaging.v1.MessageSuggestion': MessageSuggestion$json,
  '.dzeroth.messaging.v1.CommitConversationRequest':
      CommitConversationRequest$json,
  '.dzeroth.messaging.v1.CommitConversationResponse':
      CommitConversationResponse$json,
  '.dzeroth.messaging.v1.ListConversationCommitsRequest':
      ListConversationCommitsRequest$json,
  '.dzeroth.messaging.v1.ListConversationCommitsResponse':
      ListConversationCommitsResponse$json,
  '.dzeroth.messaging.v1.ConversationCommit': ConversationCommit$json,
  '.dzeroth.messaging.v1.ListEpochMessagesRequest':
      ListEpochMessagesRequest$json,
  '.dzeroth.messaging.v1.ListEpochMessagesResponse':
      ListEpochMessagesResponse$json,
  '.dzeroth.messaging.v1.ListWelcomesRequest': ListWelcomesRequest$json,
  '.dzeroth.messaging.v1.ListWelcomesResponse': ListWelcomesResponse$json,
  '.dzeroth.messaging.v1.Welcome': Welcome$json,
  '.dzeroth.messaging.v1.AckWelcomesRequest': AckWelcomesRequest$json,
  '.dzeroth.messaging.v1.AckWelcomesResponse': AckWelcomesResponse$json,
  '.dzeroth.messaging.v1.ListMessageTombstonesRequest':
      ListMessageTombstonesRequest$json,
  '.dzeroth.messaging.v1.ListMessageTombstonesResponse':
      ListMessageTombstonesResponse$json,
  '.dzeroth.messaging.v1.MessageTombstone': MessageTombstone$json,
  '.dzeroth.messaging.v1.TombstoneOwnMessageRequest':
      TombstoneOwnMessageRequest$json,
  '.dzeroth.messaging.v1.TombstoneOwnMessageResponse':
      TombstoneOwnMessageResponse$json,
  '.dzeroth.messaging.v1.CreateRealtimeTicketRequest':
      CreateRealtimeTicketRequest$json,
  '.dzeroth.messaging.v1.CreateRealtimeTicketResponse':
      CreateRealtimeTicketResponse$json,
  '.dzeroth.messaging.v1.EditMessageRequest': EditMessageRequest$json,
  '.dzeroth.messaging.v1.EditMessageResponse': EditMessageResponse$json,
  '.dzeroth.messaging.v1.SetMessageTimerRequest': SetMessageTimerRequest$json,
  '.dzeroth.messaging.v1.SetMessageTimerResponse': SetMessageTimerResponse$json,
  '.dzeroth.messaging.v1.UpdateChatSettingsRequest':
      UpdateChatSettingsRequest$json,
  '.dzeroth.messaging.v1.UpdateChatSettingsResponse':
      UpdateChatSettingsResponse$json,
  '.dzeroth.messaging.v1.CreateGroupRequest': CreateGroupRequest$json,
  '.dzeroth.messaging.v1.GroupMlsChange': GroupMlsChange$json,
  '.dzeroth.messaging.v1.CreateGroupResponse': CreateGroupResponse$json,
  '.dzeroth.messaging.v1.Group': Group$json,
  '.dzeroth.messaging.v1.GroupMember': GroupMember$json,
  '.dzeroth.messaging.v1.GetGroupRequest': GetGroupRequest$json,
  '.dzeroth.messaging.v1.GetGroupResponse': GetGroupResponse$json,
  '.dzeroth.messaging.v1.ListGroupsRequest': ListGroupsRequest$json,
  '.dzeroth.messaging.v1.ListGroupsResponse': ListGroupsResponse$json,
  '.dzeroth.messaging.v1.RenameGroupRequest': RenameGroupRequest$json,
  '.dzeroth.messaging.v1.RenameGroupResponse': RenameGroupResponse$json,
  '.dzeroth.messaging.v1.AddGroupMembersRequest': AddGroupMembersRequest$json,
  '.dzeroth.messaging.v1.AddGroupMembersResponse': AddGroupMembersResponse$json,
  '.dzeroth.messaging.v1.RemoveGroupMemberRequest':
      RemoveGroupMemberRequest$json,
  '.dzeroth.messaging.v1.RemoveGroupMemberResponse':
      RemoveGroupMemberResponse$json,
  '.dzeroth.messaging.v1.SetGroupAdminRequest': SetGroupAdminRequest$json,
  '.dzeroth.messaging.v1.SetGroupAdminResponse': SetGroupAdminResponse$json,
  '.dzeroth.messaging.v1.SendGroupMessageRequest': SendGroupMessageRequest$json,
  '.dzeroth.messaging.v1.SendGroupMessageResponse':
      SendGroupMessageResponse$json,
  '.dzeroth.messaging.v1.GroupMessage': GroupMessage$json,
  '.dzeroth.messaging.v1.ListGroupMessagesRequest':
      ListGroupMessagesRequest$json,
  '.dzeroth.messaging.v1.ListGroupMessagesResponse':
      ListGroupMessagesResponse$json,
  '.dzeroth.messaging.v1.MarkGroupReadRequest': MarkGroupReadRequest$json,
  '.dzeroth.messaging.v1.MarkGroupReadResponse': MarkGroupReadResponse$json,
  '.dzeroth.messaging.v1.EditGroupMessageRequest': EditGroupMessageRequest$json,
  '.dzeroth.messaging.v1.EditGroupMessageResponse':
      EditGroupMessageResponse$json,
  '.dzeroth.messaging.v1.UnsendGroupMessageRequest':
      UnsendGroupMessageRequest$json,
  '.dzeroth.messaging.v1.UnsendGroupMessageResponse':
      UnsendGroupMessageResponse$json,
  '.dzeroth.messaging.v1.CommitGroupRequest': CommitGroupRequest$json,
  '.dzeroth.messaging.v1.CommitGroupResponse': CommitGroupResponse$json,
  '.dzeroth.messaging.v1.ListGroupCommitsRequest': ListGroupCommitsRequest$json,
  '.dzeroth.messaging.v1.ListGroupCommitsResponse':
      ListGroupCommitsResponse$json,
  '.dzeroth.messaging.v1.GroupCommit': GroupCommit$json,
  '.dzeroth.messaging.v1.ListGroupWelcomesRequest':
      ListGroupWelcomesRequest$json,
  '.dzeroth.messaging.v1.ListGroupWelcomesResponse':
      ListGroupWelcomesResponse$json,
  '.dzeroth.messaging.v1.GroupWelcome': GroupWelcome$json,
  '.dzeroth.messaging.v1.AckGroupWelcomesRequest': AckGroupWelcomesRequest$json,
  '.dzeroth.messaging.v1.AckGroupWelcomesResponse':
      AckGroupWelcomesResponse$json,
  '.dzeroth.messaging.v1.RejoinGroupRequest': RejoinGroupRequest$json,
  '.dzeroth.messaging.v1.RejoinGroupResponse': RejoinGroupResponse$json,
  '.dzeroth.messaging.v1.ResetGroupEncryptionRequest':
      ResetGroupEncryptionRequest$json,
  '.dzeroth.messaging.v1.ResetGroupEncryptionResponse':
      ResetGroupEncryptionResponse$json,
  '.dzeroth.messaging.v1.UpdateGroupSettingsRequest':
      UpdateGroupSettingsRequest$json,
  '.dzeroth.messaging.v1.UpdateGroupSettingsResponse':
      UpdateGroupSettingsResponse$json,
  '.dzeroth.messaging.v1.CreateChatMediaUploadRequest':
      CreateChatMediaUploadRequest$json,
  '.dzeroth.messaging.v1.CreateChatMediaUploadResponse':
      CreateChatMediaUploadResponse$json,
  '.dzeroth.messaging.v1.CreateChatMediaUploadResponse.UploadHeadersEntry':
      CreateChatMediaUploadResponse_UploadHeadersEntry$json,
  '.dzeroth.messaging.v1.GetChatMediaDownloadRequest':
      GetChatMediaDownloadRequest$json,
  '.dzeroth.messaging.v1.GetChatMediaDownloadResponse':
      GetChatMediaDownloadResponse$json,
  '.dzeroth.messaging.v1.CreateArchiveUploadRequest':
      CreateArchiveUploadRequest$json,
  '.dzeroth.messaging.v1.CreateArchiveUploadResponse':
      CreateArchiveUploadResponse$json,
  '.dzeroth.messaging.v1.CreateArchiveUploadResponse.UploadHeadersEntry':
      CreateArchiveUploadResponse_UploadHeadersEntry$json,
  '.dzeroth.messaging.v1.OfferArchiveRequest': OfferArchiveRequest$json,
  '.dzeroth.messaging.v1.OfferArchiveResponse': OfferArchiveResponse$json,
  '.dzeroth.messaging.v1.ListArchivesRequest': ListArchivesRequest$json,
  '.dzeroth.messaging.v1.ListArchivesResponse': ListArchivesResponse$json,
  '.dzeroth.messaging.v1.Archive': Archive$json,
  '.dzeroth.messaging.v1.GetArchiveDownloadRequest':
      GetArchiveDownloadRequest$json,
  '.dzeroth.messaging.v1.GetArchiveDownloadResponse':
      GetArchiveDownloadResponse$json,
  '.dzeroth.messaging.v1.DeleteArchiveRequest': DeleteArchiveRequest$json,
  '.dzeroth.messaging.v1.DeleteArchiveResponse': DeleteArchiveResponse$json,
  '.dzeroth.messaging.v1.PutBackupRequest': PutBackupRequest$json,
  '.dzeroth.messaging.v1.PutBackupResponse': PutBackupResponse$json,
  '.dzeroth.messaging.v1.ListBackupsRequest': ListBackupsRequest$json,
  '.dzeroth.messaging.v1.ListBackupsResponse': ListBackupsResponse$json,
  '.dzeroth.messaging.v1.Backup': Backup$json,
};

/// Descriptor for `MessagingService`. Decode as a `google.protobuf.ServiceDescriptorProto`.
final $typed_data.Uint8List messagingServiceDescriptor = $convert.base64Decode(
    'ChBNZXNzYWdpbmdTZXJ2aWNlEmIKC1NlbmRNZXNzYWdlEiguZHplcm90aC5tZXNzYWdpbmcudj'
    'EuU2VuZE1lc3NhZ2VSZXF1ZXN0GikuZHplcm90aC5tZXNzYWdpbmcudjEuU2VuZE1lc3NhZ2VS'
    'ZXNwb25zZRJwCg5DaGVja1Bvc3RTaGFyZRIrLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkNoZWNrUG'
    '9zdFNoYXJlUmVxdWVzdBosLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkNoZWNrUG9zdFNoYXJlUmVz'
    'cG9uc2UiA5ACARJ5ChFMaXN0Q29udmVyc2F0aW9ucxIuLmR6ZXJvdGgubWVzc2FnaW5nLnYxLk'
    'xpc3RDb252ZXJzYXRpb25zUmVxdWVzdBovLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkxpc3RDb252'
    'ZXJzYXRpb25zUmVzcG9uc2UiA5ACARJqCgxMaXN0TWVzc2FnZXMSKS5kemVyb3RoLm1lc3NhZ2'
    'luZy52MS5MaXN0TWVzc2FnZXNSZXF1ZXN0GiouZHplcm90aC5tZXNzYWdpbmcudjEuTGlzdE1l'
    'c3NhZ2VzUmVzcG9uc2UiA5ACARJ9ChRNYXJrQ29udmVyc2F0aW9uUmVhZBIxLmR6ZXJvdGgubW'
    'Vzc2FnaW5nLnYxLk1hcmtDb252ZXJzYXRpb25SZWFkUmVxdWVzdBoyLmR6ZXJvdGgubWVzc2Fn'
    'aW5nLnYxLk1hcmtDb252ZXJzYXRpb25SZWFkUmVzcG9uc2USfQoUQWNjZXB0TWVzc2FnZVJlcX'
    'Vlc3QSMS5kemVyb3RoLm1lc3NhZ2luZy52MS5BY2NlcHRNZXNzYWdlUmVxdWVzdFJlcXVlc3Qa'
    'Mi5kemVyb3RoLm1lc3NhZ2luZy52MS5BY2NlcHRNZXNzYWdlUmVxdWVzdFJlc3BvbnNlEncKEk'
    'RlbGV0ZUNvbnZlcnNhdGlvbhIvLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkRlbGV0ZUNvbnZlcnNh'
    'dGlvblJlcXVlc3QaMC5kemVyb3RoLm1lc3NhZ2luZy52MS5EZWxldGVDb252ZXJzYXRpb25SZX'
    'Nwb25zZRKIAQoWTGlzdE1lc3NhZ2VTdWdnZXN0aW9ucxIzLmR6ZXJvdGgubWVzc2FnaW5nLnYx'
    'Lkxpc3RNZXNzYWdlU3VnZ2VzdGlvbnNSZXF1ZXN0GjQuZHplcm90aC5tZXNzYWdpbmcudjEuTG'
    'lzdE1lc3NhZ2VTdWdnZXN0aW9uc1Jlc3BvbnNlIgOQAgESdwoSQ29tbWl0Q29udmVyc2F0aW9u'
    'Ei8uZHplcm90aC5tZXNzYWdpbmcudjEuQ29tbWl0Q29udmVyc2F0aW9uUmVxdWVzdBowLmR6ZX'
    'JvdGgubWVzc2FnaW5nLnYxLkNvbW1pdENvbnZlcnNhdGlvblJlc3BvbnNlEosBChdMaXN0Q29u'
    'dmVyc2F0aW9uQ29tbWl0cxI0LmR6ZXJvdGgubWVzc2FnaW5nLnYxLkxpc3RDb252ZXJzYXRpb2'
    '5Db21taXRzUmVxdWVzdBo1LmR6ZXJvdGgubWVzc2FnaW5nLnYxLkxpc3RDb252ZXJzYXRpb25D'
    'b21taXRzUmVzcG9uc2UiA5ACARJ5ChFMaXN0RXBvY2hNZXNzYWdlcxIuLmR6ZXJvdGgubWVzc2'
    'FnaW5nLnYxLkxpc3RFcG9jaE1lc3NhZ2VzUmVxdWVzdBovLmR6ZXJvdGgubWVzc2FnaW5nLnYx'
    'Lkxpc3RFcG9jaE1lc3NhZ2VzUmVzcG9uc2UiA5ACARJqCgxMaXN0V2VsY29tZXMSKS5kemVyb3'
    'RoLm1lc3NhZ2luZy52MS5MaXN0V2VsY29tZXNSZXF1ZXN0GiouZHplcm90aC5tZXNzYWdpbmcu'
    'djEuTGlzdFdlbGNvbWVzUmVzcG9uc2UiA5ACARJiCgtBY2tXZWxjb21lcxIoLmR6ZXJvdGgubW'
    'Vzc2FnaW5nLnYxLkFja1dlbGNvbWVzUmVxdWVzdBopLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkFj'
    'a1dlbGNvbWVzUmVzcG9uc2UShQEKFUxpc3RNZXNzYWdlVG9tYnN0b25lcxIyLmR6ZXJvdGgubW'
    'Vzc2FnaW5nLnYxLkxpc3RNZXNzYWdlVG9tYnN0b25lc1JlcXVlc3QaMy5kemVyb3RoLm1lc3Nh'
    'Z2luZy52MS5MaXN0TWVzc2FnZVRvbWJzdG9uZXNSZXNwb25zZSIDkAIBEnoKE1RvbWJzdG9uZU'
    '93bk1lc3NhZ2USMC5kemVyb3RoLm1lc3NhZ2luZy52MS5Ub21ic3RvbmVPd25NZXNzYWdlUmVx'
    'dWVzdBoxLmR6ZXJvdGgubWVzc2FnaW5nLnYxLlRvbWJzdG9uZU93bk1lc3NhZ2VSZXNwb25zZR'
    'J9ChRDcmVhdGVSZWFsdGltZVRpY2tldBIxLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkNyZWF0ZVJl'
    'YWx0aW1lVGlja2V0UmVxdWVzdBoyLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkNyZWF0ZVJlYWx0aW'
    '1lVGlja2V0UmVzcG9uc2USYgoLRWRpdE1lc3NhZ2USKC5kemVyb3RoLm1lc3NhZ2luZy52MS5F'
    'ZGl0TWVzc2FnZVJlcXVlc3QaKS5kemVyb3RoLm1lc3NhZ2luZy52MS5FZGl0TWVzc2FnZVJlc3'
    'BvbnNlEm4KD1NldE1lc3NhZ2VUaW1lchIsLmR6ZXJvdGgubWVzc2FnaW5nLnYxLlNldE1lc3Nh'
    'Z2VUaW1lclJlcXVlc3QaLS5kemVyb3RoLm1lc3NhZ2luZy52MS5TZXRNZXNzYWdlVGltZXJSZX'
    'Nwb25zZRJ3ChJVcGRhdGVDaGF0U2V0dGluZ3MSLy5kemVyb3RoLm1lc3NhZ2luZy52MS5VcGRh'
    'dGVDaGF0U2V0dGluZ3NSZXF1ZXN0GjAuZHplcm90aC5tZXNzYWdpbmcudjEuVXBkYXRlQ2hhdF'
    'NldHRpbmdzUmVzcG9uc2USYgoLQ3JlYXRlR3JvdXASKC5kemVyb3RoLm1lc3NhZ2luZy52MS5D'
    'cmVhdGVHcm91cFJlcXVlc3QaKS5kemVyb3RoLm1lc3NhZ2luZy52MS5DcmVhdGVHcm91cFJlc3'
    'BvbnNlEl4KCEdldEdyb3VwEiUuZHplcm90aC5tZXNzYWdpbmcudjEuR2V0R3JvdXBSZXF1ZXN0'
    'GiYuZHplcm90aC5tZXNzYWdpbmcudjEuR2V0R3JvdXBSZXNwb25zZSIDkAIBEmQKCkxpc3RHcm'
    '91cHMSJy5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0R3JvdXBzUmVxdWVzdBooLmR6ZXJvdGgu'
    'bWVzc2FnaW5nLnYxLkxpc3RHcm91cHNSZXNwb25zZSIDkAIBEmIKC1JlbmFtZUdyb3VwEiguZH'
    'plcm90aC5tZXNzYWdpbmcudjEuUmVuYW1lR3JvdXBSZXF1ZXN0GikuZHplcm90aC5tZXNzYWdp'
    'bmcudjEuUmVuYW1lR3JvdXBSZXNwb25zZRJuCg9BZGRHcm91cE1lbWJlcnMSLC5kemVyb3RoLm'
    '1lc3NhZ2luZy52MS5BZGRHcm91cE1lbWJlcnNSZXF1ZXN0Gi0uZHplcm90aC5tZXNzYWdpbmcu'
    'djEuQWRkR3JvdXBNZW1iZXJzUmVzcG9uc2USdAoRUmVtb3ZlR3JvdXBNZW1iZXISLi5kemVyb3'
    'RoLm1lc3NhZ2luZy52MS5SZW1vdmVHcm91cE1lbWJlclJlcXVlc3QaLy5kemVyb3RoLm1lc3Nh'
    'Z2luZy52MS5SZW1vdmVHcm91cE1lbWJlclJlc3BvbnNlEmgKDVNldEdyb3VwQWRtaW4SKi5kem'
    'Vyb3RoLm1lc3NhZ2luZy52MS5TZXRHcm91cEFkbWluUmVxdWVzdBorLmR6ZXJvdGgubWVzc2Fn'
    'aW5nLnYxLlNldEdyb3VwQWRtaW5SZXNwb25zZRJxChBTZW5kR3JvdXBNZXNzYWdlEi0uZHplcm'
    '90aC5tZXNzYWdpbmcudjEuU2VuZEdyb3VwTWVzc2FnZVJlcXVlc3QaLi5kemVyb3RoLm1lc3Nh'
    'Z2luZy52MS5TZW5kR3JvdXBNZXNzYWdlUmVzcG9uc2USeQoRTGlzdEdyb3VwTWVzc2FnZXMSLi'
    '5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0R3JvdXBNZXNzYWdlc1JlcXVlc3QaLy5kemVyb3Ro'
    'Lm1lc3NhZ2luZy52MS5MaXN0R3JvdXBNZXNzYWdlc1Jlc3BvbnNlIgOQAgESaAoNTWFya0dyb3'
    'VwUmVhZBIqLmR6ZXJvdGgubWVzc2FnaW5nLnYxLk1hcmtHcm91cFJlYWRSZXF1ZXN0GisuZHpl'
    'cm90aC5tZXNzYWdpbmcudjEuTWFya0dyb3VwUmVhZFJlc3BvbnNlEnEKEEVkaXRHcm91cE1lc3'
    'NhZ2USLS5kemVyb3RoLm1lc3NhZ2luZy52MS5FZGl0R3JvdXBNZXNzYWdlUmVxdWVzdBouLmR6'
    'ZXJvdGgubWVzc2FnaW5nLnYxLkVkaXRHcm91cE1lc3NhZ2VSZXNwb25zZRJ3ChJVbnNlbmRHcm'
    '91cE1lc3NhZ2USLy5kemVyb3RoLm1lc3NhZ2luZy52MS5VbnNlbmRHcm91cE1lc3NhZ2VSZXF1'
    'ZXN0GjAuZHplcm90aC5tZXNzYWdpbmcudjEuVW5zZW5kR3JvdXBNZXNzYWdlUmVzcG9uc2USYg'
    'oLQ29tbWl0R3JvdXASKC5kemVyb3RoLm1lc3NhZ2luZy52MS5Db21taXRHcm91cFJlcXVlc3Qa'
    'KS5kemVyb3RoLm1lc3NhZ2luZy52MS5Db21taXRHcm91cFJlc3BvbnNlEnYKEExpc3RHcm91cE'
    'NvbW1pdHMSLS5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0R3JvdXBDb21taXRzUmVxdWVzdBou'
    'LmR6ZXJvdGgubWVzc2FnaW5nLnYxLkxpc3RHcm91cENvbW1pdHNSZXNwb25zZSIDkAIBEnkKEU'
    'xpc3RHcm91cFdlbGNvbWVzEi4uZHplcm90aC5tZXNzYWdpbmcudjEuTGlzdEdyb3VwV2VsY29t'
    'ZXNSZXF1ZXN0Gi8uZHplcm90aC5tZXNzYWdpbmcudjEuTGlzdEdyb3VwV2VsY29tZXNSZXNwb2'
    '5zZSIDkAIBEnEKEEFja0dyb3VwV2VsY29tZXMSLS5kemVyb3RoLm1lc3NhZ2luZy52MS5BY2tH'
    'cm91cFdlbGNvbWVzUmVxdWVzdBouLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkFja0dyb3VwV2VsY2'
    '9tZXNSZXNwb25zZRJiCgtSZWpvaW5Hcm91cBIoLmR6ZXJvdGgubWVzc2FnaW5nLnYxLlJlam9p'
    'bkdyb3VwUmVxdWVzdBopLmR6ZXJvdGgubWVzc2FnaW5nLnYxLlJlam9pbkdyb3VwUmVzcG9uc2'
    'USfQoUUmVzZXRHcm91cEVuY3J5cHRpb24SMS5kemVyb3RoLm1lc3NhZ2luZy52MS5SZXNldEdy'
    'b3VwRW5jcnlwdGlvblJlcXVlc3QaMi5kemVyb3RoLm1lc3NhZ2luZy52MS5SZXNldEdyb3VwRW'
    '5jcnlwdGlvblJlc3BvbnNlEnoKE1VwZGF0ZUdyb3VwU2V0dGluZ3MSMC5kemVyb3RoLm1lc3Nh'
    'Z2luZy52MS5VcGRhdGVHcm91cFNldHRpbmdzUmVxdWVzdBoxLmR6ZXJvdGgubWVzc2FnaW5nLn'
    'YxLlVwZGF0ZUdyb3VwU2V0dGluZ3NSZXNwb25zZRKAAQoVQ3JlYXRlQ2hhdE1lZGlhVXBsb2Fk'
    'EjIuZHplcm90aC5tZXNzYWdpbmcudjEuQ3JlYXRlQ2hhdE1lZGlhVXBsb2FkUmVxdWVzdBozLm'
    'R6ZXJvdGgubWVzc2FnaW5nLnYxLkNyZWF0ZUNoYXRNZWRpYVVwbG9hZFJlc3BvbnNlEoIBChRH'
    'ZXRDaGF0TWVkaWFEb3dubG9hZBIxLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdldENoYXRNZWRpYU'
    'Rvd25sb2FkUmVxdWVzdBoyLmR6ZXJvdGgubWVzc2FnaW5nLnYxLkdldENoYXRNZWRpYURvd25s'
    'b2FkUmVzcG9uc2UiA5ACARJ6ChNDcmVhdGVBcmNoaXZlVXBsb2FkEjAuZHplcm90aC5tZXNzYW'
    'dpbmcudjEuQ3JlYXRlQXJjaGl2ZVVwbG9hZFJlcXVlc3QaMS5kemVyb3RoLm1lc3NhZ2luZy52'
    'MS5DcmVhdGVBcmNoaXZlVXBsb2FkUmVzcG9uc2USZQoMT2ZmZXJBcmNoaXZlEikuZHplcm90aC'
    '5tZXNzYWdpbmcudjEuT2ZmZXJBcmNoaXZlUmVxdWVzdBoqLmR6ZXJvdGgubWVzc2FnaW5nLnYx'
    'Lk9mZmVyQXJjaGl2ZVJlc3BvbnNlEmoKDExpc3RBcmNoaXZlcxIpLmR6ZXJvdGgubWVzc2FnaW'
    '5nLnYxLkxpc3RBcmNoaXZlc1JlcXVlc3QaKi5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0QXJj'
    'aGl2ZXNSZXNwb25zZSIDkAIBEnwKEkdldEFyY2hpdmVEb3dubG9hZBIvLmR6ZXJvdGgubWVzc2'
    'FnaW5nLnYxLkdldEFyY2hpdmVEb3dubG9hZFJlcXVlc3QaMC5kemVyb3RoLm1lc3NhZ2luZy52'
    'MS5HZXRBcmNoaXZlRG93bmxvYWRSZXNwb25zZSIDkAIBEmgKDURlbGV0ZUFyY2hpdmUSKi5kem'
    'Vyb3RoLm1lc3NhZ2luZy52MS5EZWxldGVBcmNoaXZlUmVxdWVzdBorLmR6ZXJvdGgubWVzc2Fn'
    'aW5nLnYxLkRlbGV0ZUFyY2hpdmVSZXNwb25zZRJcCglQdXRCYWNrdXASJi5kemVyb3RoLm1lc3'
    'NhZ2luZy52MS5QdXRCYWNrdXBSZXF1ZXN0GicuZHplcm90aC5tZXNzYWdpbmcudjEuUHV0QmFj'
    'a3VwUmVzcG9uc2USZwoLTGlzdEJhY2t1cHMSKC5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0Qm'
    'Fja3Vwc1JlcXVlc3QaKS5kemVyb3RoLm1lc3NhZ2luZy52MS5MaXN0QmFja3Vwc1Jlc3BvbnNl'
    'IgOQAgE=');
