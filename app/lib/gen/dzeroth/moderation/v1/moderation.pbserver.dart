// This is a generated file - do not edit.
//
// Generated from dzeroth/moderation/v1/moderation.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'moderation.pb.dart' as $1;
import 'moderation.pbjson.dart';

export 'moderation.pb.dart';

abstract class ModerationServiceBase extends $pb.GeneratedService {
  $async.Future<$1.ReportContentResponse> reportContent(
      $pb.ServerContext ctx, $1.ReportContentRequest request);
  $async.Future<$1.GetMyEnforcementsResponse> getMyEnforcements(
      $pb.ServerContext ctx, $1.GetMyEnforcementsRequest request);
  $async.Future<$1.SubmitAppealResponse> submitAppeal(
      $pb.ServerContext ctx, $1.SubmitAppealRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'ReportContent':
        return $1.ReportContentRequest();
      case 'GetMyEnforcements':
        return $1.GetMyEnforcementsRequest();
      case 'SubmitAppeal':
        return $1.SubmitAppealRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'ReportContent':
        return reportContent(ctx, request as $1.ReportContentRequest);
      case 'GetMyEnforcements':
        return getMyEnforcements(ctx, request as $1.GetMyEnforcementsRequest);
      case 'SubmitAppeal':
        return submitAppeal(ctx, request as $1.SubmitAppealRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json =>
      ModerationServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => ModerationServiceBase$messageJson;
}

abstract class ModerationAdminServiceBase extends $pb.GeneratedService {
  $async.Future<$1.GetStaffRoleResponse> getStaffRole(
      $pb.ServerContext ctx, $1.GetStaffRoleRequest request);
  $async.Future<$1.ListCasesResponse> listCases(
      $pb.ServerContext ctx, $1.ListCasesRequest request);
  $async.Future<$1.GetCaseResponse> getCase(
      $pb.ServerContext ctx, $1.GetCaseRequest request);
  $async.Future<$1.ClaimCaseResponse> claimCase(
      $pb.ServerContext ctx, $1.ClaimCaseRequest request);
  $async.Future<$1.ReleaseCaseResponse> releaseCase(
      $pb.ServerContext ctx, $1.ReleaseCaseRequest request);
  $async.Future<$1.ResolveCaseResponse> resolveCase(
      $pb.ServerContext ctx, $1.ResolveCaseRequest request);
  $async.Future<$1.EnforceAccountResponse> enforceAccount(
      $pb.ServerContext ctx, $1.EnforceAccountRequest request);
  $async.Future<$1.ListAppealsResponse> listAppeals(
      $pb.ServerContext ctx, $1.ListAppealsRequest request);
  $async.Future<$1.ResolveAppealResponse> resolveAppeal(
      $pb.ServerContext ctx, $1.ResolveAppealRequest request);
  $async.Future<$1.SetContentLockdownResponse> setContentLockdown(
      $pb.ServerContext ctx, $1.SetContentLockdownRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'GetStaffRole':
        return $1.GetStaffRoleRequest();
      case 'ListCases':
        return $1.ListCasesRequest();
      case 'GetCase':
        return $1.GetCaseRequest();
      case 'ClaimCase':
        return $1.ClaimCaseRequest();
      case 'ReleaseCase':
        return $1.ReleaseCaseRequest();
      case 'ResolveCase':
        return $1.ResolveCaseRequest();
      case 'EnforceAccount':
        return $1.EnforceAccountRequest();
      case 'ListAppeals':
        return $1.ListAppealsRequest();
      case 'ResolveAppeal':
        return $1.ResolveAppealRequest();
      case 'SetContentLockdown':
        return $1.SetContentLockdownRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'GetStaffRole':
        return getStaffRole(ctx, request as $1.GetStaffRoleRequest);
      case 'ListCases':
        return listCases(ctx, request as $1.ListCasesRequest);
      case 'GetCase':
        return getCase(ctx, request as $1.GetCaseRequest);
      case 'ClaimCase':
        return claimCase(ctx, request as $1.ClaimCaseRequest);
      case 'ReleaseCase':
        return releaseCase(ctx, request as $1.ReleaseCaseRequest);
      case 'ResolveCase':
        return resolveCase(ctx, request as $1.ResolveCaseRequest);
      case 'EnforceAccount':
        return enforceAccount(ctx, request as $1.EnforceAccountRequest);
      case 'ListAppeals':
        return listAppeals(ctx, request as $1.ListAppealsRequest);
      case 'ResolveAppeal':
        return resolveAppeal(ctx, request as $1.ResolveAppealRequest);
      case 'SetContentLockdown':
        return setContentLockdown(ctx, request as $1.SetContentLockdownRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json =>
      ModerationAdminServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => ModerationAdminServiceBase$messageJson;
}
