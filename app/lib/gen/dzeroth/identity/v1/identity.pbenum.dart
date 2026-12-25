// This is a generated file - do not edit.
//
// Generated from dzeroth/identity/v1/identity.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class AccountStatus extends $pb.ProtobufEnum {
  static const AccountStatus ACCOUNT_STATUS_UNSPECIFIED =
      AccountStatus._(0, _omitEnumNames ? '' : 'ACCOUNT_STATUS_UNSPECIFIED');
  static const AccountStatus ACCOUNT_STATUS_ACTIVE =
      AccountStatus._(1, _omitEnumNames ? '' : 'ACCOUNT_STATUS_ACTIVE');
  static const AccountStatus ACCOUNT_STATUS_SUSPENDED =
      AccountStatus._(2, _omitEnumNames ? '' : 'ACCOUNT_STATUS_SUSPENDED');
  static const AccountStatus ACCOUNT_STATUS_DELETING =
      AccountStatus._(3, _omitEnumNames ? '' : 'ACCOUNT_STATUS_DELETING');

  static const $core.List<AccountStatus> values = <AccountStatus>[
    ACCOUNT_STATUS_UNSPECIFIED,
    ACCOUNT_STATUS_ACTIVE,
    ACCOUNT_STATUS_SUSPENDED,
    ACCOUNT_STATUS_DELETING,
  ];

  static final $core.List<AccountStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static AccountStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AccountStatus._(super.value, super.name);
}

/// Supported social platforms for structured profile links.
class SocialPlatform extends $pb.ProtobufEnum {
  static const SocialPlatform SOCIAL_PLATFORM_UNSPECIFIED =
      SocialPlatform._(0, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_UNSPECIFIED');
  static const SocialPlatform SOCIAL_PLATFORM_X =
      SocialPlatform._(1, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_X');
  static const SocialPlatform SOCIAL_PLATFORM_INSTAGRAM =
      SocialPlatform._(2, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_INSTAGRAM');
  static const SocialPlatform SOCIAL_PLATFORM_FACEBOOK =
      SocialPlatform._(3, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_FACEBOOK');
  static const SocialPlatform SOCIAL_PLATFORM_YOUTUBE =
      SocialPlatform._(4, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_YOUTUBE');
  static const SocialPlatform SOCIAL_PLATFORM_LINKEDIN =
      SocialPlatform._(5, _omitEnumNames ? '' : 'SOCIAL_PLATFORM_LINKEDIN');

  static const $core.List<SocialPlatform> values = <SocialPlatform>[
    SOCIAL_PLATFORM_UNSPECIFIED,
    SOCIAL_PLATFORM_X,
    SOCIAL_PLATFORM_INSTAGRAM,
    SOCIAL_PLATFORM_FACEBOOK,
    SOCIAL_PLATFORM_YOUTUBE,
    SOCIAL_PLATFORM_LINKEDIN,
  ];

  static final $core.List<SocialPlatform?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static SocialPlatform? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SocialPlatform._(super.value, super.name);
}

/// Account-level default reply policy (mirrors posts.v1.ReplyPolicy without importing posts).
class DefaultReplyPolicy extends $pb.ProtobufEnum {
  static const DefaultReplyPolicy DEFAULT_REPLY_POLICY_UNSPECIFIED =
      DefaultReplyPolicy._(
          0, _omitEnumNames ? '' : 'DEFAULT_REPLY_POLICY_UNSPECIFIED');
  static const DefaultReplyPolicy DEFAULT_REPLY_POLICY_EVERYONE =
      DefaultReplyPolicy._(
          1, _omitEnumNames ? '' : 'DEFAULT_REPLY_POLICY_EVERYONE');
  static const DefaultReplyPolicy DEFAULT_REPLY_POLICY_FOLLOWING =
      DefaultReplyPolicy._(
          2, _omitEnumNames ? '' : 'DEFAULT_REPLY_POLICY_FOLLOWING');
  static const DefaultReplyPolicy DEFAULT_REPLY_POLICY_MENTIONED_ONLY =
      DefaultReplyPolicy._(
          3, _omitEnumNames ? '' : 'DEFAULT_REPLY_POLICY_MENTIONED_ONLY');

  static const $core.List<DefaultReplyPolicy> values = <DefaultReplyPolicy>[
    DEFAULT_REPLY_POLICY_UNSPECIFIED,
    DEFAULT_REPLY_POLICY_EVERYONE,
    DEFAULT_REPLY_POLICY_FOLLOWING,
    DEFAULT_REPLY_POLICY_MENTIONED_ONLY,
  ];

  static final $core.List<DefaultReplyPolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static DefaultReplyPolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DefaultReplyPolicy._(super.value, super.name);
}

/// Who may start a direct message with an account. Existing accepted conversations always keep working.
class DmPolicy extends $pb.ProtobufEnum {
  /// Same as EVERYONE_REQUESTS. Every account created before the setting existed has it.
  static const DmPolicy DM_POLICY_UNSPECIFIED =
      DmPolicy._(0, _omitEnumNames ? '' : 'DM_POLICY_UNSPECIFIED');

  /// Anyone can message; a sender the account does not follow arrives as a message request (messaging.proto).
  static const DmPolicy DM_POLICY_EVERYONE_REQUESTS =
      DmPolicy._(1, _omitEnumNames ? '' : 'DM_POLICY_EVERYONE_REQUESTS');

  /// Only accounts that this account follows can start a conversation or add to a pending request.
  static const DmPolicy DM_POLICY_FOLLOWING_ONLY =
      DmPolicy._(2, _omitEnumNames ? '' : 'DM_POLICY_FOLLOWING_ONLY');

  static const $core.List<DmPolicy> values = <DmPolicy>[
    DM_POLICY_UNSPECIFIED,
    DM_POLICY_EVERYONE_REQUESTS,
    DM_POLICY_FOLLOWING_ONLY,
  ];

  static final $core.List<DmPolicy?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static DmPolicy? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DmPolicy._(super.value, super.name);
}

class ExportStatus extends $pb.ProtobufEnum {
  static const ExportStatus EXPORT_STATUS_UNSPECIFIED =
      ExportStatus._(0, _omitEnumNames ? '' : 'EXPORT_STATUS_UNSPECIFIED');
  static const ExportStatus EXPORT_STATUS_PENDING =
      ExportStatus._(1, _omitEnumNames ? '' : 'EXPORT_STATUS_PENDING');
  static const ExportStatus EXPORT_STATUS_READY =
      ExportStatus._(2, _omitEnumNames ? '' : 'EXPORT_STATUS_READY');
  static const ExportStatus EXPORT_STATUS_FAILED =
      ExportStatus._(3, _omitEnumNames ? '' : 'EXPORT_STATUS_FAILED');

  static const $core.List<ExportStatus> values = <ExportStatus>[
    EXPORT_STATUS_UNSPECIFIED,
    EXPORT_STATUS_PENDING,
    EXPORT_STATUS_READY,
    EXPORT_STATUS_FAILED,
  ];

  static final $core.List<ExportStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ExportStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ExportStatus._(super.value, super.name);
}

/// The archive an export is delivered as. UNSPECIFIED and JSON are the single JSON object (the default). ZIP is a ZIP
/// archive with one JSON file per area; it is honoured only while FEATURE_EXPORT_ZIP is on for the caller and otherwise
/// falls back to JSON, which the response's format says.
class ExportFormat extends $pb.ProtobufEnum {
  static const ExportFormat EXPORT_FORMAT_UNSPECIFIED =
      ExportFormat._(0, _omitEnumNames ? '' : 'EXPORT_FORMAT_UNSPECIFIED');
  static const ExportFormat EXPORT_FORMAT_JSON =
      ExportFormat._(1, _omitEnumNames ? '' : 'EXPORT_FORMAT_JSON');
  static const ExportFormat EXPORT_FORMAT_ZIP =
      ExportFormat._(2, _omitEnumNames ? '' : 'EXPORT_FORMAT_ZIP');

  static const $core.List<ExportFormat> values = <ExportFormat>[
    EXPORT_FORMAT_UNSPECIFIED,
    EXPORT_FORMAT_JSON,
    EXPORT_FORMAT_ZIP,
  ];

  static final $core.List<ExportFormat?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ExportFormat? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ExportFormat._(super.value, super.name);
}

class SignInMethodState extends $pb.ProtobufEnum {
  static const SignInMethodState SIGN_IN_METHOD_STATE_UNSPECIFIED =
      SignInMethodState._(
          0, _omitEnumNames ? '' : 'SIGN_IN_METHOD_STATE_UNSPECIFIED');

  /// In the sign-up baseline, or confirmed later from a trusted session.
  static const SignInMethodState SIGN_IN_METHOD_STATE_CONFIRMED =
      SignInMethodState._(
          1, _omitEnumNames ? '' : 'SIGN_IN_METHOD_STATE_CONFIRMED');

  /// Linked after sign-up and never confirmed. After a device removal it cannot sign in to Dzeroth.
  static const SignInMethodState SIGN_IN_METHOD_STATE_UNCONFIRMED =
      SignInMethodState._(
          2, _omitEnumNames ? '' : 'SIGN_IN_METHOD_STATE_UNCONFIRMED');

  static const $core.List<SignInMethodState> values = <SignInMethodState>[
    SIGN_IN_METHOD_STATE_UNSPECIFIED,
    SIGN_IN_METHOD_STATE_CONFIRMED,
    SIGN_IN_METHOD_STATE_UNCONFIRMED,
  ];

  static final $core.List<SignInMethodState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static SignInMethodState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SignInMethodState._(super.value, super.name);
}

/// Why the app asks to end the account's other sessions; only logged.
class EndSessionsReason extends $pb.ProtobufEnum {
  static const EndSessionsReason END_SESSIONS_REASON_UNSPECIFIED =
      EndSessionsReason._(
          0, _omitEnumNames ? '' : 'END_SESSIONS_REASON_UNSPECIFIED');

  /// The user just changed their password in the app.
  static const EndSessionsReason END_SESSIONS_REASON_PASSWORD_CHANGED =
      EndSessionsReason._(
          1, _omitEnumNames ? '' : 'END_SESSIONS_REASON_PASSWORD_CHANGED');

  /// The user asked to sign out every other device.
  static const EndSessionsReason END_SESSIONS_REASON_USER_REQUESTED =
      EndSessionsReason._(
          2, _omitEnumNames ? '' : 'END_SESSIONS_REASON_USER_REQUESTED');

  static const $core.List<EndSessionsReason> values = <EndSessionsReason>[
    END_SESSIONS_REASON_UNSPECIFIED,
    END_SESSIONS_REASON_PASSWORD_CHANGED,
    END_SESSIONS_REASON_USER_REQUESTED,
  ];

  static final $core.List<EndSessionsReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static EndSessionsReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const EndSessionsReason._(super.value, super.name);
}

/// The kind of app a session uses, as the app says (x-dz-client).
class SessionPlatform extends $pb.ProtobufEnum {
  static const SessionPlatform SESSION_PLATFORM_UNSPECIFIED = SessionPlatform._(
      0, _omitEnumNames ? '' : 'SESSION_PLATFORM_UNSPECIFIED');
  static const SessionPlatform SESSION_PLATFORM_ANDROID =
      SessionPlatform._(1, _omitEnumNames ? '' : 'SESSION_PLATFORM_ANDROID');
  static const SessionPlatform SESSION_PLATFORM_IOS =
      SessionPlatform._(2, _omitEnumNames ? '' : 'SESSION_PLATFORM_IOS');
  static const SessionPlatform SESSION_PLATFORM_WEB =
      SessionPlatform._(3, _omitEnumNames ? '' : 'SESSION_PLATFORM_WEB');

  static const $core.List<SessionPlatform> values = <SessionPlatform>[
    SESSION_PLATFORM_UNSPECIFIED,
    SESSION_PLATFORM_ANDROID,
    SESSION_PLATFORM_IOS,
    SESSION_PLATFORM_WEB,
  ];

  static final $core.List<SessionPlatform?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static SessionPlatform? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SessionPlatform._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
