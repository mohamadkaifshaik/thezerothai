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

import 'messaging.pb.dart' as $5;
import 'messaging.pbjson.dart';

export 'messaging.pb.dart';

abstract class MessagingServiceBase extends $pb.GeneratedService {
  $async.Future<$5.SendMessageResponse> sendMessage(
      $pb.ServerContext ctx, $5.SendMessageRequest request);
  $async.Future<$5.CheckPostShareResponse> checkPostShare(
      $pb.ServerContext ctx, $5.CheckPostShareRequest request);
  $async.Future<$5.ListConversationsResponse> listConversations(
      $pb.ServerContext ctx, $5.ListConversationsRequest request);
  $async.Future<$5.ListMessagesResponse> listMessages(
      $pb.ServerContext ctx, $5.ListMessagesRequest request);
  $async.Future<$5.MarkConversationReadResponse> markConversationRead(
      $pb.ServerContext ctx, $5.MarkConversationReadRequest request);
  $async.Future<$5.AcceptMessageRequestResponse> acceptMessageRequest(
      $pb.ServerContext ctx, $5.AcceptMessageRequestRequest request);
  $async.Future<$5.DeleteConversationResponse> deleteConversation(
      $pb.ServerContext ctx, $5.DeleteConversationRequest request);
  $async.Future<$5.ListMessageSuggestionsResponse> listMessageSuggestions(
      $pb.ServerContext ctx, $5.ListMessageSuggestionsRequest request);
  $async.Future<$5.CommitConversationResponse> commitConversation(
      $pb.ServerContext ctx, $5.CommitConversationRequest request);
  $async.Future<$5.ListConversationCommitsResponse> listConversationCommits(
      $pb.ServerContext ctx, $5.ListConversationCommitsRequest request);
  $async.Future<$5.ListEpochMessagesResponse> listEpochMessages(
      $pb.ServerContext ctx, $5.ListEpochMessagesRequest request);
  $async.Future<$5.ListWelcomesResponse> listWelcomes(
      $pb.ServerContext ctx, $5.ListWelcomesRequest request);
  $async.Future<$5.AckWelcomesResponse> ackWelcomes(
      $pb.ServerContext ctx, $5.AckWelcomesRequest request);
  $async.Future<$5.ListMessageTombstonesResponse> listMessageTombstones(
      $pb.ServerContext ctx, $5.ListMessageTombstonesRequest request);
  $async.Future<$5.TombstoneOwnMessageResponse> tombstoneOwnMessage(
      $pb.ServerContext ctx, $5.TombstoneOwnMessageRequest request);
  $async.Future<$5.CreateRealtimeTicketResponse> createRealtimeTicket(
      $pb.ServerContext ctx, $5.CreateRealtimeTicketRequest request);
  $async.Future<$5.EditMessageResponse> editMessage(
      $pb.ServerContext ctx, $5.EditMessageRequest request);
  $async.Future<$5.SetMessageTimerResponse> setMessageTimer(
      $pb.ServerContext ctx, $5.SetMessageTimerRequest request);
  $async.Future<$5.UpdateChatSettingsResponse> updateChatSettings(
      $pb.ServerContext ctx, $5.UpdateChatSettingsRequest request);
  $async.Future<$5.CreateGroupResponse> createGroup(
      $pb.ServerContext ctx, $5.CreateGroupRequest request);
  $async.Future<$5.GetGroupResponse> getGroup(
      $pb.ServerContext ctx, $5.GetGroupRequest request);
  $async.Future<$5.ListGroupsResponse> listGroups(
      $pb.ServerContext ctx, $5.ListGroupsRequest request);
  $async.Future<$5.RenameGroupResponse> renameGroup(
      $pb.ServerContext ctx, $5.RenameGroupRequest request);
  $async.Future<$5.AddGroupMembersResponse> addGroupMembers(
      $pb.ServerContext ctx, $5.AddGroupMembersRequest request);
  $async.Future<$5.RemoveGroupMemberResponse> removeGroupMember(
      $pb.ServerContext ctx, $5.RemoveGroupMemberRequest request);
  $async.Future<$5.SetGroupAdminResponse> setGroupAdmin(
      $pb.ServerContext ctx, $5.SetGroupAdminRequest request);
  $async.Future<$5.SendGroupMessageResponse> sendGroupMessage(
      $pb.ServerContext ctx, $5.SendGroupMessageRequest request);
  $async.Future<$5.ListGroupMessagesResponse> listGroupMessages(
      $pb.ServerContext ctx, $5.ListGroupMessagesRequest request);
  $async.Future<$5.MarkGroupReadResponse> markGroupRead(
      $pb.ServerContext ctx, $5.MarkGroupReadRequest request);
  $async.Future<$5.EditGroupMessageResponse> editGroupMessage(
      $pb.ServerContext ctx, $5.EditGroupMessageRequest request);
  $async.Future<$5.UnsendGroupMessageResponse> unsendGroupMessage(
      $pb.ServerContext ctx, $5.UnsendGroupMessageRequest request);
  $async.Future<$5.CommitGroupResponse> commitGroup(
      $pb.ServerContext ctx, $5.CommitGroupRequest request);
  $async.Future<$5.ListGroupCommitsResponse> listGroupCommits(
      $pb.ServerContext ctx, $5.ListGroupCommitsRequest request);
  $async.Future<$5.ListGroupWelcomesResponse> listGroupWelcomes(
      $pb.ServerContext ctx, $5.ListGroupWelcomesRequest request);
  $async.Future<$5.AckGroupWelcomesResponse> ackGroupWelcomes(
      $pb.ServerContext ctx, $5.AckGroupWelcomesRequest request);
  $async.Future<$5.RejoinGroupResponse> rejoinGroup(
      $pb.ServerContext ctx, $5.RejoinGroupRequest request);
  $async.Future<$5.ResetGroupEncryptionResponse> resetGroupEncryption(
      $pb.ServerContext ctx, $5.ResetGroupEncryptionRequest request);
  $async.Future<$5.UpdateGroupSettingsResponse> updateGroupSettings(
      $pb.ServerContext ctx, $5.UpdateGroupSettingsRequest request);
  $async.Future<$5.CreateChatMediaUploadResponse> createChatMediaUpload(
      $pb.ServerContext ctx, $5.CreateChatMediaUploadRequest request);
  $async.Future<$5.GetChatMediaDownloadResponse> getChatMediaDownload(
      $pb.ServerContext ctx, $5.GetChatMediaDownloadRequest request);
  $async.Future<$5.CreateArchiveUploadResponse> createArchiveUpload(
      $pb.ServerContext ctx, $5.CreateArchiveUploadRequest request);
  $async.Future<$5.OfferArchiveResponse> offerArchive(
      $pb.ServerContext ctx, $5.OfferArchiveRequest request);
  $async.Future<$5.ListArchivesResponse> listArchives(
      $pb.ServerContext ctx, $5.ListArchivesRequest request);
  $async.Future<$5.GetArchiveDownloadResponse> getArchiveDownload(
      $pb.ServerContext ctx, $5.GetArchiveDownloadRequest request);
  $async.Future<$5.DeleteArchiveResponse> deleteArchive(
      $pb.ServerContext ctx, $5.DeleteArchiveRequest request);
  $async.Future<$5.PutBackupResponse> putBackup(
      $pb.ServerContext ctx, $5.PutBackupRequest request);
  $async.Future<$5.ListBackupsResponse> listBackups(
      $pb.ServerContext ctx, $5.ListBackupsRequest request);

  $pb.GeneratedMessage createRequest($core.String methodName) {
    switch (methodName) {
      case 'SendMessage':
        return $5.SendMessageRequest();
      case 'CheckPostShare':
        return $5.CheckPostShareRequest();
      case 'ListConversations':
        return $5.ListConversationsRequest();
      case 'ListMessages':
        return $5.ListMessagesRequest();
      case 'MarkConversationRead':
        return $5.MarkConversationReadRequest();
      case 'AcceptMessageRequest':
        return $5.AcceptMessageRequestRequest();
      case 'DeleteConversation':
        return $5.DeleteConversationRequest();
      case 'ListMessageSuggestions':
        return $5.ListMessageSuggestionsRequest();
      case 'CommitConversation':
        return $5.CommitConversationRequest();
      case 'ListConversationCommits':
        return $5.ListConversationCommitsRequest();
      case 'ListEpochMessages':
        return $5.ListEpochMessagesRequest();
      case 'ListWelcomes':
        return $5.ListWelcomesRequest();
      case 'AckWelcomes':
        return $5.AckWelcomesRequest();
      case 'ListMessageTombstones':
        return $5.ListMessageTombstonesRequest();
      case 'TombstoneOwnMessage':
        return $5.TombstoneOwnMessageRequest();
      case 'CreateRealtimeTicket':
        return $5.CreateRealtimeTicketRequest();
      case 'EditMessage':
        return $5.EditMessageRequest();
      case 'SetMessageTimer':
        return $5.SetMessageTimerRequest();
      case 'UpdateChatSettings':
        return $5.UpdateChatSettingsRequest();
      case 'CreateGroup':
        return $5.CreateGroupRequest();
      case 'GetGroup':
        return $5.GetGroupRequest();
      case 'ListGroups':
        return $5.ListGroupsRequest();
      case 'RenameGroup':
        return $5.RenameGroupRequest();
      case 'AddGroupMembers':
        return $5.AddGroupMembersRequest();
      case 'RemoveGroupMember':
        return $5.RemoveGroupMemberRequest();
      case 'SetGroupAdmin':
        return $5.SetGroupAdminRequest();
      case 'SendGroupMessage':
        return $5.SendGroupMessageRequest();
      case 'ListGroupMessages':
        return $5.ListGroupMessagesRequest();
      case 'MarkGroupRead':
        return $5.MarkGroupReadRequest();
      case 'EditGroupMessage':
        return $5.EditGroupMessageRequest();
      case 'UnsendGroupMessage':
        return $5.UnsendGroupMessageRequest();
      case 'CommitGroup':
        return $5.CommitGroupRequest();
      case 'ListGroupCommits':
        return $5.ListGroupCommitsRequest();
      case 'ListGroupWelcomes':
        return $5.ListGroupWelcomesRequest();
      case 'AckGroupWelcomes':
        return $5.AckGroupWelcomesRequest();
      case 'RejoinGroup':
        return $5.RejoinGroupRequest();
      case 'ResetGroupEncryption':
        return $5.ResetGroupEncryptionRequest();
      case 'UpdateGroupSettings':
        return $5.UpdateGroupSettingsRequest();
      case 'CreateChatMediaUpload':
        return $5.CreateChatMediaUploadRequest();
      case 'GetChatMediaDownload':
        return $5.GetChatMediaDownloadRequest();
      case 'CreateArchiveUpload':
        return $5.CreateArchiveUploadRequest();
      case 'OfferArchive':
        return $5.OfferArchiveRequest();
      case 'ListArchives':
        return $5.ListArchivesRequest();
      case 'GetArchiveDownload':
        return $5.GetArchiveDownloadRequest();
      case 'DeleteArchive':
        return $5.DeleteArchiveRequest();
      case 'PutBackup':
        return $5.PutBackupRequest();
      case 'ListBackups':
        return $5.ListBackupsRequest();
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $async.Future<$pb.GeneratedMessage> handleCall($pb.ServerContext ctx,
      $core.String methodName, $pb.GeneratedMessage request) {
    switch (methodName) {
      case 'SendMessage':
        return sendMessage(ctx, request as $5.SendMessageRequest);
      case 'CheckPostShare':
        return checkPostShare(ctx, request as $5.CheckPostShareRequest);
      case 'ListConversations':
        return listConversations(ctx, request as $5.ListConversationsRequest);
      case 'ListMessages':
        return listMessages(ctx, request as $5.ListMessagesRequest);
      case 'MarkConversationRead':
        return markConversationRead(
            ctx, request as $5.MarkConversationReadRequest);
      case 'AcceptMessageRequest':
        return acceptMessageRequest(
            ctx, request as $5.AcceptMessageRequestRequest);
      case 'DeleteConversation':
        return deleteConversation(ctx, request as $5.DeleteConversationRequest);
      case 'ListMessageSuggestions':
        return listMessageSuggestions(
            ctx, request as $5.ListMessageSuggestionsRequest);
      case 'CommitConversation':
        return commitConversation(ctx, request as $5.CommitConversationRequest);
      case 'ListConversationCommits':
        return listConversationCommits(
            ctx, request as $5.ListConversationCommitsRequest);
      case 'ListEpochMessages':
        return listEpochMessages(ctx, request as $5.ListEpochMessagesRequest);
      case 'ListWelcomes':
        return listWelcomes(ctx, request as $5.ListWelcomesRequest);
      case 'AckWelcomes':
        return ackWelcomes(ctx, request as $5.AckWelcomesRequest);
      case 'ListMessageTombstones':
        return listMessageTombstones(
            ctx, request as $5.ListMessageTombstonesRequest);
      case 'TombstoneOwnMessage':
        return tombstoneOwnMessage(
            ctx, request as $5.TombstoneOwnMessageRequest);
      case 'CreateRealtimeTicket':
        return createRealtimeTicket(
            ctx, request as $5.CreateRealtimeTicketRequest);
      case 'EditMessage':
        return editMessage(ctx, request as $5.EditMessageRequest);
      case 'SetMessageTimer':
        return setMessageTimer(ctx, request as $5.SetMessageTimerRequest);
      case 'UpdateChatSettings':
        return updateChatSettings(ctx, request as $5.UpdateChatSettingsRequest);
      case 'CreateGroup':
        return createGroup(ctx, request as $5.CreateGroupRequest);
      case 'GetGroup':
        return getGroup(ctx, request as $5.GetGroupRequest);
      case 'ListGroups':
        return listGroups(ctx, request as $5.ListGroupsRequest);
      case 'RenameGroup':
        return renameGroup(ctx, request as $5.RenameGroupRequest);
      case 'AddGroupMembers':
        return addGroupMembers(ctx, request as $5.AddGroupMembersRequest);
      case 'RemoveGroupMember':
        return removeGroupMember(ctx, request as $5.RemoveGroupMemberRequest);
      case 'SetGroupAdmin':
        return setGroupAdmin(ctx, request as $5.SetGroupAdminRequest);
      case 'SendGroupMessage':
        return sendGroupMessage(ctx, request as $5.SendGroupMessageRequest);
      case 'ListGroupMessages':
        return listGroupMessages(ctx, request as $5.ListGroupMessagesRequest);
      case 'MarkGroupRead':
        return markGroupRead(ctx, request as $5.MarkGroupReadRequest);
      case 'EditGroupMessage':
        return editGroupMessage(ctx, request as $5.EditGroupMessageRequest);
      case 'UnsendGroupMessage':
        return unsendGroupMessage(ctx, request as $5.UnsendGroupMessageRequest);
      case 'CommitGroup':
        return commitGroup(ctx, request as $5.CommitGroupRequest);
      case 'ListGroupCommits':
        return listGroupCommits(ctx, request as $5.ListGroupCommitsRequest);
      case 'ListGroupWelcomes':
        return listGroupWelcomes(ctx, request as $5.ListGroupWelcomesRequest);
      case 'AckGroupWelcomes':
        return ackGroupWelcomes(ctx, request as $5.AckGroupWelcomesRequest);
      case 'RejoinGroup':
        return rejoinGroup(ctx, request as $5.RejoinGroupRequest);
      case 'ResetGroupEncryption':
        return resetGroupEncryption(
            ctx, request as $5.ResetGroupEncryptionRequest);
      case 'UpdateGroupSettings':
        return updateGroupSettings(
            ctx, request as $5.UpdateGroupSettingsRequest);
      case 'CreateChatMediaUpload':
        return createChatMediaUpload(
            ctx, request as $5.CreateChatMediaUploadRequest);
      case 'GetChatMediaDownload':
        return getChatMediaDownload(
            ctx, request as $5.GetChatMediaDownloadRequest);
      case 'CreateArchiveUpload':
        return createArchiveUpload(
            ctx, request as $5.CreateArchiveUploadRequest);
      case 'OfferArchive':
        return offerArchive(ctx, request as $5.OfferArchiveRequest);
      case 'ListArchives':
        return listArchives(ctx, request as $5.ListArchivesRequest);
      case 'GetArchiveDownload':
        return getArchiveDownload(ctx, request as $5.GetArchiveDownloadRequest);
      case 'DeleteArchive':
        return deleteArchive(ctx, request as $5.DeleteArchiveRequest);
      case 'PutBackup':
        return putBackup(ctx, request as $5.PutBackupRequest);
      case 'ListBackups':
        return listBackups(ctx, request as $5.ListBackupsRequest);
      default:
        throw $core.ArgumentError('Unknown method: $methodName');
    }
  }

  $core.Map<$core.String, $core.dynamic> get $json => MessagingServiceBase$json;
  $core.Map<$core.String, $core.Map<$core.String, $core.dynamic>>
      get $messageJson => MessagingServiceBase$messageJson;
}
