import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/rate_limit_hold.dart';
import 'package:dzeroth/features/messages/data/message_outbox.dart';
import 'package:dzeroth/features/messages/data/messaging_repository.dart';
import 'package:dzeroth/features/messages/data/messaging_store.dart';
import 'package:dzeroth/features/messages/domain/thread_poller.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart'
    show Folder;

import 'package:flutter_test/flutter_test.dart' show Fake;

import '../fixtures/messaging_fixtures.dart';
import '../fixtures/thread_test_support.dart';

/// A [MessagingRepository] with a tiny in-memory "server" for the composer
/// tests: it stores one message per idempotency key (a retry with the
/// same key answers the stored one, as the real server does), can fail a send
/// before the server saw it ([failures]) or after it stored it
/// ([lostResponses], the dropped-response timeout), and can hold a send open
/// ([gate]).
class FakeSendRepository extends Fake implements MessagingRepository {
  /// What `listMessageSuggestions` answers (the `dm_suggestions` picker).
  List<pb.MessageSuggestion> suggestions = const [];

  /// Thrown by `listMessageSuggestions` when set.
  Object? suggestionsError;

  /// The limits every `listMessageSuggestions` carried, in order.
  final List<int> suggestionLimits = [];

  @override
  Future<List<pb.MessageSuggestion>> listMessageSuggestions({
    int limit = 10,
  }) async {
    suggestionLimits.add(limit);
    final e = suggestionsError;
    if (e != null) throw e;
    return suggestions;
  }

  /// What the thread cache holds (newest first).
  ThreadSnapshot thread = ThreadSnapshot(
    messages: const [],
    conversation: threadConv(),
    sinceToken: 's',
  );

  /// Every key a send carried, in order.
  final List<String> sendKeys = [];
  final List<String> sendTexts = [];

  /// The "server": one message per key.
  final Map<String, pb.Message> stored = {};

  /// Thrown by the next sends, before the server sees them.
  final List<Object> failures = [];

  /// Thrown by the next sends AFTER the server stored the message.
  final List<Object> lostResponses = [];

  /// Every `recipient_user_id` a send carried (null for a send to a
  /// conversation), in order.
  final List<String?> sendRecipients = [];

  /// Every `shared_post_id` a send carried (null for a plain send), in order.
  final List<String?> sendSharedPostIds = [];

  /// Every post id a `checkPostShare` carried, in order (the server's share
  /// check for an encrypted share), and what it answers.
  final List<String> checkedPosts = [];
  String? checkAnswer;
  Object? checkError;

  @override
  Future<String> checkPostShare(String postId) async {
    checkedPosts.add(postId);
    final e = checkError;
    if (e != null) throw e;
    return checkAnswer ?? postId;
  }

  /// The "enabled" flag the share cubit asks before each send.
  @override
  bool enabled = true;

  /// The inbox conversations the cache holds (the picker's "Recent").
  List<pb.Conversation> cachedInbox = const [];

  @override
  Future<ConversationsSnapshot> cachedConversations(Folder folder) async =>
      ConversationsSnapshot(conversations: cachedInbox);

  /// The conversation the "server" opens for a send that names a recipient.
  String createdConversationId = hexId(0xd1);

  /// Conversations the cache holds, by peer user id.
  final Map<String, pb.Conversation> cachedByPeer = {};

  /// When set, a send waits for it (the "Sending…" state).
  Completer<void>? sendGate;

  @override
  final MessageOutbox outbox = MessageOutbox();

  @override
  void clearSession() => outbox.clear();

  @override
  RateLimitHold get rateLimitHold => RateLimitHold();

  @override
  RateLimitedException? rateLimitedFor() => null;

  @override
  Stream<void> get conversationsChanged => const Stream<void>.empty();

  /// Thrown by `cachedConversationWith` when set (an unreadable cache).
  Object? cachedConversationError;

  /// Conversations the cache's sticky marker says were ever encrypted.
  final Set<String> everEncrypted = {};

  @override
  Future<bool> cachedEverEncrypted(String conversationId) async =>
      everEncrypted.contains(conversationId);

  @override
  Future<pb.Conversation?> cachedConversationWith(String peerUserId) async {
    final e = cachedConversationError;
    if (e != null) throw e;
    return cachedByPeer[peerUserId];
  }

  @override
  Future<ThreadSnapshot> cachedThread(String conversationId) async => thread;

  @override
  Future<ThreadSnapshot> refreshThread(String conversationId) async => thread;

  @override
  Future<PollResult> pollThread(String conversationId) async =>
      const PollResult(newMessages: false);

  @override
  Future<void> markConversationRead({
    required String idempotencyKey,
    required String conversationId,
  }) async {}

  @override
  Future<pb.SendMessageResponse> sendMessage({
    required String idempotencyKey,
    required String text,
    String? conversationId,
    String? recipientUserId,
    String? sharedPostId,
  }) async {
    sendKeys.add(idempotencyKey);
    sendSharedPostIds.add(sharedPostId);
    sendTexts.add(text);
    sendRecipients.add(recipientUserId);
    final wait = sendGate;
    if (wait != null) await wait.future;
    if (failures.isNotEmpty) throw failures.removeAt(0);
    final message = stored.putIfAbsent(
      idempotencyKey,
      () => msg(
        1000 + stored.length,
        fromSelf: true,
        text: text,
        conversationId: conversationId ?? createdConversationId,
      ),
    );
    if (lostResponses.isNotEmpty) throw lostResponses.removeAt(0);
    // The repository caches a sent message on success only.
    if (!thread.messages.any((m) => m.id == message.id)) {
      thread = ThreadSnapshot(
        messages: [message, ...thread.messages],
        conversation: thread.conversation,
        sinceToken: thread.sinceToken,
        olderPageToken: thread.olderPageToken,
      );
    }
    return pb.SendMessageResponse(
      message: message,
      conversation: recipientUserId == null
          ? null
          : threadConv(id: createdConversationId),
    );
  }
}
