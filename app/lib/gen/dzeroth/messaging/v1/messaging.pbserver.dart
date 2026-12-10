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

import 'package:protobuf/protobuf.dart' as $pb;

import 'messaging.pb.dart' as $4;
import 'messaging.pbjson.dart';

export 'messaging.pb.dart';

abstract class MessagingServiceBase extends $pb.GeneratedService {
  $async.Future<$4.SendMessageResponse> sendMessage(
      $pb.ServerContext ctx, $4.SendMessageRequest request);
  $async.Future<$4.CheckPostShareResponse> checkPostShare(
      $pb.ServerContext ctx, $4.CheckPostShareRequest request);
  $async.Future<$4.ListConversationsResponse> listConversations(
      $pb.ServerContext ctx, $4.ListConversationsRequest request);
  $async.Future<$4.ListMessagesResponse> listMessages(
      $pb.ServerContext ctx, $4.ListMessagesRequest request);
  $async.Future<$4.MarkConversationReadResponse> markConversationRead(
      $pb.ServerContext ctx, $4.MarkConversationReadRequest request);
  $async.Future<$4.AcceptMessageRequestResponse> acceptMessageRequest(
      $pb.ServerContext ctx, $4.AcceptMessageRequestRequest request);
  $async.Future<$4.DeleteConversationResponse> deleteConversation(
      $pb.ServerContext ctx, $4.DeleteConversationRequest request);
  $async.Future<$4.ListMessageSuggestionsResponse> listMessageSuggestions(
      $pb.ServerContext ctx, $4.ListMessageSuggestionsRequest request);
  $async.Future<$4.CommitConversationResponse> commitConversation(
      $pb.ServerContext ctx, $4.CommitConversationRequest request);
  $async.Future<$4.ListConversationCommitsResponse> listConversationCommits(
      $pb.ServerContext ctx, $4.ListConversationCommitsRequest request);
  $async.Future<$4.ListEpochMessagesResponse> listEpochMessages(
      $pb.ServerContext ctx, $4.ListEpochMessagesRequest request);
  $async.Future<$4.ListWelcomesResponse> listWelcomes(
      $pb.ServerContext ctx, $4.ListWelcomesRequest request);
  $async.Future<$4.AckWelcomesResponse> ackWelcomes(
      $pb.ServerContext ctx, $4.AckWelcomesRequest request);
  $async.Future<$4.ListMessageTombstonesResponse> listMessageTombstones(
      $pb.ServerContext ctx, $4.ListMessageTombstonesRequest request);
  $async.Future<$4.TombstoneOwnMessageResponse> tombstoneOwnMessage(
      $pb.ServerContext ctx, $4.TombstoneOwnMessageRequest request);
  $async.Future<$4.CreateRealtimeTicketResponse> createRealtimeTicket(
      $pb.ServerContext ctx, $4.CreateRealtimeTicketRequest request);
  $async.Future<$4.EditMessageResponse> editMessage(
      $pb.ServerContext ctx, $4.EditMessageRequest request);
  $async.Future<$4.SetMessageTimerResponse> setMessageTimer(
      $pb.ServerContext ctx, $4.SetMessageTimerRequest request);
  $async.Future<$4.CreateGroupResponse> createGroup(
      $pb.ServerContext ctx, $4.CreateGroupRequest request);
  $async.Future<$4.GetGroupResponse> getGroup(
      $pb.ServerContext ctx, $4.GetGroupRequest request);
  $async.Future<$4.ListGroupsResponse> listGroups(
      $pb.ServerContext ctx, $4.ListGroupsRequest request);
  $async.Future<$4.RenameGroupResponse> renameGroup(
      $pb.ServerContext ctx, $4.RenameGroupRequest request);
  $async.Future<$4.AddGroupMembersResponse> addGroupMembers(
      $pb.ServerContext ctx, $4.AddGroupMembersRequest request);
  $async.Future<$4.RemoveGroupMemberResponse> removeGroupMember(
      $pb.ServerContext ctx, $4.RemoveGroupMemberRequest request);
  $async.Future<$4.SetGroupAdminResponse> setGroupAdmin(
      $pb.ServerContext ctx, $4.SetGroupAdminRequest request);
  $async.Future<$4.SendGroupMessageResponse> sendGroupMessage(
      $pb.ServerContext ctx, $4.SendGroupMessageRequest request);
  $async.Future<$4.ListGroupMessagesResponse> listGroupMessages(
      $pb.ServerContext ctx, $4.ListGroupMessagesRequest request);
  $async.Future<$4.MarkGroupReadResponse> markGroupRead(
      $pb.ServerContext ctx, $4.MarkGroupReadRequest request);
  $async.Future<$4.EditGroupMessageResponse> editGroupMessage(
      $pb.ServerContext ctx, $4.EditGroupMessageRequest request);
  $async.Future<$4.UnsendGroupMessageResponse> unsendGroupMessage(
      $pb.ServerContext ctx, $4.UnsendGroupMessageRequest request);
  $async.Future<$4.CommitGroupResponse> commitGroup(
      $pb.ServerContext ctx, $4.CommitGroupRequest request);
  $async.Future<$4.ListGroupCommitsResponse> listGroupCommits(
      $pb.ServerContext ctx, $4.ListGroupCommitsRequest request);
  $async.Future<$4.ListGroupWelcomesResponse> listGroupWelcomes(
      $pb.ServerContext ctx, $4.ListGroupWelcomesRequest request);
  $async.Future<$4.AckGroupWelcomesResponse> ackGroupWelcomes(
      $pb.ServerContext ctx, $4.AckGroupWelcomesRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'SendMessage':
        return $4.SendMessageRequest();
      case 'CheckPostShare':
        return $4.CheckPostShareRequest();
      case 'ListConversations':
        return $4.ListConversationsRequest();
      case 'ListMessages':
        return $4.ListMessagesRequest();
      case 'MarkConversationRead':
        return $4.MarkConversationReadRequest();
      case 'AcceptMessageRequest':
        return $4.AcceptMessageRequestRequest();
      case 'DeleteConversation':
        return $4.DeleteConversationRequest();
      case 'ListMessageSuggestions':
        return $4.ListMessageSuggestionsRequest();
      case 'CommitConversation':
        return $4.CommitConversationRequest();
      case 'ListConversationCommits':
        return $4.ListConversationCommitsRequest();
      case 'ListEpochMessages':
        return $4.ListEpochMessagesRequest();
      case 'ListWelcomes':
        return $4.ListWelcomesRequest();
      case 'AckWelcomes':
        return $4.AckWelcomesRequest();
      case 'ListMessageTombstones':
        return $4.ListMessageTombstonesRequest();
      case 'TombstoneOwnMessage':
        return $4.TombstoneOwnMessageRequest();
      case 'CreateRealtimeTicket':
        return $4.CreateRealtimeTicketRequest();
      case 'EditMessage':
        return $4.EditMessageRequest();
      case 'SetMessageTimer':
        return $4.SetMessageTimerRequest();
      case 'CreateGroup':
        return $4.CreateGroupRequest();
      case 'GetGroup':
        return $4.GetGroupRequest();
      case 'ListGroups':
        return $4.ListGroupsRequest();
      case 'RenameGroup':
        return $4.RenameGroupRequest();
      case 'AddGroupMembers':
        return $4.AddGroupMembersRequest();
      case 'RemoveGroupMember':
        return $4.RemoveGroupMemberRequest();
      case 'SetGroupAdmin':
        return $4.SetGroupAdminRequest();
      case 'SendGroupMessage':
        return $4.SendGroupMessageRequest();
      case 'ListGroupMessages':
        return $4.ListGroupMessagesRequest();
      case 'MarkGroupRead':
        return $4.MarkGroupReadRequest();
      case 'EditGroupMessage':
        return $4.EditGroupMessageRequest();
      case 'UnsendGroupMessage':
        return $4.UnsendGroupMessageRequest();
      case 'CommitGroup':
        return $4.CommitGroupRequest();
      case 'ListGroupCommits':
        return $4.ListGroupCommitsRequest();
      case 'ListGroupWelcomes':
        return $4.ListGroupWelcomesRequest();
      case 'AckGroupWelcomes':
        return $4.AckGroupWelcomesRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'SendMessage':
        return sendMessage(ctx, request as $4.SendMessageRequest);
      case 'CheckPostShare':
        return checkPostShare(ctx, request as $4.CheckPostShareRequest);
      case 'ListConversations':
        return listConversations(ctx, request as $4.ListConversationsRequest);
      case 'ListMessages':
        return listMessages(ctx, request as $4.ListMessagesRequest);
      case 'MarkConversationRead':
        return markConversationRead(
            ctx, request as $4.MarkConversationReadRequest);
      case 'AcceptMessageRequest':
        return acceptMessageRequest(
            ctx, request as $4.AcceptMessageRequestRequest);
      case 'DeleteConversation':
        return deleteConversation(ctx, request as $4.DeleteConversationRequest);
      case 'ListMessageSuggestions':
        return listMessageSuggestions(
            ctx, request as $4.ListMessageSuggestionsRequest);
      case 'CommitConversation':
        return commitConversation(ctx, request as $4.CommitConversationRequest);
      case 'ListConversationCommits':
        return listConversationCommits(
            ctx, request as $4.ListConversationCommitsRequest);
      case 'ListEpochMessages':
        return listEpochMessages(ctx, request as $4.ListEpochMessagesRequest);
      case 'ListWelcomes':
        return listWelcomes(ctx, request as $4.ListWelcomesRequest);
      case 'AckWelcomes':
        return ackWelcomes(ctx, request as $4.AckWelcomesRequest);
      case 'ListMessageTombstones':
        return listMessageTombstones(
            ctx, request as $4.ListMessageTombstonesRequest);
      case 'TombstoneOwnMessage':
        return tombstoneOwnMessage(
            ctx, request as $4.TombstoneOwnMessageRequest);
      case 'CreateRealtimeTicket':
        return createRealtimeTicket(
            ctx, request as $4.CreateRealtimeTicketRequest);
      case 'EditMessage':
        return editMessage(ctx, request as $4.EditMessageRequest);
      case 'SetMessageTimer':
        return setMessageTimer(ctx, request as $4.SetMessageTimerRequest);
      case 'CreateGroup':
        return createGroup(ctx, request as $4.CreateGroupRequest);
      case 'GetGroup':
        return getGroup(ctx, request as $4.GetGroupRequest);
      case 'ListGroups':
        return listGroups(ctx, request as $4.ListGroupsRequest);
      case 'RenameGroup':
        return renameGroup(ctx, request as $4.RenameGroupRequest);
      case 'AddGroupMembers':
        return addGroupMembers(ctx, request as $4.AddGroupMembersRequest);
      case 'RemoveGroupMember':
        return removeGroupMember(ctx, request as $4.RemoveGroupMemberRequest);
      case 'SetGroupAdmin':
        return setGroupAdmin(ctx, request as $4.SetGroupAdminRequest);
      case 'SendGroupMessage':
        return sendGroupMessage(ctx, request as $4.SendGroupMessageRequest);
      case 'ListGroupMessages':
        return listGroupMessages(ctx, request as $4.ListGroupMessagesRequest);
      case 'MarkGroupRead':
        return markGroupRead(ctx, request as $4.MarkGroupReadRequest);
      case 'EditGroupMessage':
        return editGroupMessage(ctx, request as $4.EditGroupMessageRequest);
      case 'UnsendGroupMessage':
        return unsendGroupMessage(ctx, request as $4.UnsendGroupMessageRequest);
      case 'CommitGroup':
        return commitGroup(ctx, request as $4.CommitGroupRequest);
      case 'ListGroupCommits':
        return listGroupCommits(ctx, request as $4.ListGroupCommitsRequest);
      case 'ListGroupWelcomes':
        return listGroupWelcomes(ctx, request as $4.ListGroupWelcomesRequest);
      case 'AckGroupWelcomes':
        return ackGroupWelcomes(ctx, request as $4.AckGroupWelcomesRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => MessagingServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => MessagingServiceBase$messageJson;
}
