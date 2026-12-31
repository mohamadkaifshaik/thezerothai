import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/data/vault_chat_media_store.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show SendProblem;
import 'package:dzeroth/features/messages/groups/data/vault_group_state_store.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_chat_media.dart' show allBytes, pngOf;
import '../../../../support/fakes/fake_crypto_engine.dart';
import '../../../../support/rigs/vault_session_rig.dart';

// The photos on their way (messages plan P2.1), on a real vault: a kill at any
// point loses none and sends none twice.

class _Api implements ChatImagesApi {
  final objects = <String, Uint8List>{};
  final keys = <String>[];
  var downloads = 0;

  /// What the next calls throw, one each.
  final errors = <Object>[];

  /// An upload waits for this one.
  Completer<void>? held;

  /// How much of the body an upload says left before it is held.
  double? half;

  @override
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  ) async {
    keys.add(request.idempotencyKey);
    if (errors.isNotEmpty) throw errors.removeAt(0);
    final chat = request.groupId.isEmpty
        ? 'c/${request.conversationId}'
        : 'g/${request.groupId}';
    return pb.CreateChatMediaUploadResponse(
      objectId: '$chat/o-${request.idempotencyKey}',
      uploadUrl: '$chat/o-${request.idempotencyKey}',
    );
  }

  @override
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request) async {
    downloads++;
    return request.objectId;
  }

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  }) async {
    if (half case final half?) onProgress?.call(half);
    await held?.future;
    objects[url] = await allBytes(body, length);
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes, int? from}) async =>
      objects[url] ??
      (throw const ChatImageException('This photo has expired.'));
}

ProcessedImage _photo(int fill) => ProcessedImage(
  fullBytes: Uint8List.fromList([...pngOf(40, 30), ...List.filled(267, fill)]),
  thumbBytes: Uint8List(0),
  width: 40,
  height: 30,
  fullMd5: '',
  thumbMd5: '',
  blurhash: '',
);

const _chat = ChatScope.conversation('conv');
const _group = ChatScope.group('grp');

void main() {
  late VaultSession session;
  late _Api api;
  late ChatImages images;
  late ChatMediaSends sends;
  late List<(ChatScope, String, pb.MessageContent)> delivered;
  Object? refusal;
  var ids = 0;

  /// As the chats do it: the message goes into the outbox of the vault.
  Future<void> deliver(
    ChatScope scope,
    String localId,
    pb.MessageContent content,
  ) async {
    if (refusal case final refusal?) throw refusal;
    final group = scope.groupId != null;
    await session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putOutbox(
          OutboxItem(
            idempotencyKey: 'key-$localId',
            localId: localId,
            expectedMessageId: 'message-$localId',
            conversationId: group
                ? groupVaultId(scope.groupId!)
                : scope.conversationId,
            generation: 0,
            epoch: 0,
            ciphertext: Uint8List(0),
            reportCommitment: Uint8List(0),
            content: content.writeToBuffer(),
            createdAtMicros: 5,
            stage: group ? OutboxStage.groupPlain : OutboxStage.plain,
          ),
        ),
      ),
    );
    delivered.add((scope, localId, content));
  }

  /// A launch of the app over the same vault.
  void launch({DeliverMedia? to}) {
    final store = VaultChatMediaStore(session);
    images = ChatImages(api: api, engine: FakeCryptoEngine.new, store: store);
    sends = ChatMediaSends(
      images: images,
      store: store,
      deliver: to ?? deliver,
      newId: () => 'local-${ids++}',
    );
  }

  setUp(() async {
    (session, _) = await openVaultSession();
    api = _Api();
    delivered = [];
    refusal = null;
    ids = 0;
    launch();
  });
  tearDown(() async {
    sends.clearSession();
    await session.close();
  });

  Future<void> settle() async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('several photos go in order, to their own chats, with the caption and '
      'the reply; the thread sees them at once', () async {
    api.held = Completer();
    await sends.add(_chat, _photo(1), caption: 'look', replyTo: 'm0');
    await sends.add(_group, _photo(2));
    await sends.add(_chat, _photo(3));
    await settle();
    expect(sends.of(_chat).map((s) => s.localId), ['local-2', 'local-0']);
    expect(sends.of(_group).single.state, MediaSendState.waiting);
    expect(sends.of(_chat).last.state, MediaSendState.sending);
    expect(
      images.cached(sends.of(_group).single.shown.media),
      _photo(2).fullBytes,
    );

    api.held!.complete();
    await settle();
    expect(sends.rows.value, isEmpty);
    expect(delivered.map((d) => (d.$1, d.$2)), [
      (_chat, 'local-0'),
      (_group, 'local-1'),
      (_chat, 'local-2'),
    ]);
    final content = delivered.first.$3;
    expect((content.text, content.replyToMessageId), ('look', 'm0'));
    expect(content.attachments.single.media.objectId, 'c/conv/o-local-0');
    expect(
      delivered[1].$3.attachments.single.media.objectId,
      'g/grp/o-local-1',
    );
    // Another device opens it with the key of the message alone.
    final other = ChatImages(api: api, engine: FakeCryptoEngine.new);
    expect(
      await other.open(_chat, content.attachments.single.media),
      _photo(1).fullBytes,
    );
    // This one never asks the server for its own.
    images.clear();
    api.downloads = 0;
    expect(
      await images.open(_chat, content.attachments.single.media),
      _photo(1).fullBytes,
    );
    expect(api.downloads, 0);
  });

  test('killed while it uploads: the next launch sends it, as the same '
      'object, once', () async {
    api.held = Completer();
    await sends.add(_chat, _photo(1), caption: 'look');
    await settle();
    sends.clearSession();

    api.held = null;
    launch();
    await sends.start();
    await settle();
    expect(api.keys, ['local-0', 'local-0']);
    expect(delivered.single.$2, 'local-0');
    expect(delivered.single.$3.text, 'look');

    launch();
    await sends.start();
    await settle();
    expect(delivered, hasLength(1));
  });

  test('killed after the chat took it, before the app heard: not sent '
      'again', () async {
    final never = Completer<void>();
    launch(
      to: (scope, id, content) async {
        await deliver(scope, id, content);
        await never.future;
      },
    );
    await sends.add(_chat, _photo(1));
    await settle();
    expect(delivered, hasLength(1));
    expect(sends.rows.value, hasLength(1));
    sends.clearSession();
    launch();
    await sends.start();
    await settle();
    expect(delivered, hasLength(1));
    expect(sends.rows.value, isEmpty);
  });

  test('how much is uploaded shows', () async {
    api
      ..held = Completer()
      ..half = 0.5;
    await sends.add(_chat, _photo(1));
    await settle();
    expect(sends.of(_chat).single.progress, 0.5);
    api.held!.complete();
  });

  test('offline it waits and goes when the network is back; nothing '
      'overtakes it', () async {
    api.errors.addAll([
      const NetworkException('off'),
      const NetworkException('off'),
    ]);
    await sends.add(_chat, _photo(1));
    await settle();
    await sends.add(_chat, _photo(2));
    await settle();
    expect(
      sends.of(_chat).map((s) => s.state),
      everyElement(MediaSendState.waiting),
    );
    expect(api.keys, ['local-0', 'local-0']);
    sends.wake();
    await settle();
    expect(delivered.map((d) => d.$2), ['local-0', 'local-1']);
  });

  test(
    'refused: it says why, lets the others by, and waits for the person',
    () async {
      api.errors.add(const ValidationException('no'));
      await sends.add(_chat, _photo(1));
      await sends.add(_chat, _photo(2));
      await settle();
      expect(delivered.single.$2, 'local-1');
      final failed = sends.of(_chat).single;
      expect(failed.state, MediaSendState.failed);
      expect(failed.problem, SendProblem.refused);
      expect(failed.error, isA<ValidationException>());

      refusal = const MediaSendRefused(SendProblem.blocked);
      sends.retry(failed.localId);
      await settle();
      expect(sends.of(_chat).single.problem, SendProblem.blocked);
      refusal = null;
      sends.retry(failed.localId);
      await settle();
      expect(delivered, hasLength(2));
      expect(sends.rows.value, isEmpty);
    },
  );

  test('an answer nobody understands is a no after a few tries', () async {
    api.errors.addAll([
      for (var i = 0; i < 3; i++) const UnknownApiException('?'),
    ]);
    await sends.add(_chat, _photo(1));
    await settle();
    for (var i = 0; i < 2; i++) {
      expect(sends.of(_chat).single.state, MediaSendState.waiting);
      sends.wake();
      await settle();
    }
    expect(sends.of(_chat).single.state, MediaSendState.failed);
    expect(sends.of(_chat).single.problem, SendProblem.retryable);
  });

  test(
    'discarded while it uploads: never sent, and nothing is left of it',
    () async {
      api.held = Completer();
      await sends.add(_chat, _photo(1));
      await settle();
      await sends.discard('local-0');
      api.held!.complete();
      await settle();
      expect(delivered, isEmpty);
      expect(await session.vault!.mediaSends(), isEmpty);
      expect(await session.vault!.mediaPart('local-0', 0), isNull);
      expect(await session.vault!.mediaPart('c/conv/o-local-0', 0), isNull);
    },
  );

  test('another user: nothing of the first stays in memory, and what they '
      'left is not sent by the other', () async {
    api.held = Completer();
    await sends.add(_chat, _photo(1));
    await settle();
    final shown = sends.of(_chat).single.shown;
    sends.clearSession();
    expect(sends.rows.value, isEmpty);
    expect(images.cached(shown.media), isNull);
    api.held!.complete();
    await settle();
    expect(delivered, isEmpty);
  });

  group('the kept file of a received photo', () {
    late pb.MessageMedia media;

    Future<void> message(String id) => session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putMessage(
          StoredMessage(
            conversationId: 'conv',
            messageId: id,
            createdAtMicros: 1,
            mine: false,
            state: StoredMessageState.visible,
            generation: 1,
            epoch: 1,
            content: Uint8List(1),
          ),
        ),
      ),
    );

    setUp(() async {
      final other = ChatImages(api: api, engine: FakeCryptoEngine.new);
      final sealed = await other.seal(_photo(9));
      final id = await other.upload(
        _chat,
        sealed.media.sizeBytes.toInt(),
        (i) async => sealed.pieces[i],
        idempotencyKey: 'theirs',
      );
      media = sealed.media.deepCopy()..objectId = id;
      await message('m1');
    });

    test('opens after the server deleted its copy, and is only ever kept '
        'encrypted', () async {
      expect(
        await images.open(_chat, media, messageId: 'm1'),
        _photo(9).fullBytes,
      );
      await settle();
      final kept = await session.vault!.mediaPart(media.objectId, 0);
      expect(kept, api.objects[media.objectId]);
      expect(kept, isNot(_photo(9).fullBytes));
      api.objects.clear();
      images.clear();
      expect(await images.open(_chat, media), _photo(9).fullBytes);
      expect(api.downloads, 1);
    });

    test('goes with its message; one that is damaged here is loaded '
        'again', () async {
      await images.open(_chat, media, messageId: 'm1');
      await settle();
      await session.runWrite(
        (v) => v.transaction(
          (tx) => tx.putMediaPart(
            'conv',
            'm1',
            media.objectId,
            bytes: Uint8List(10),
            storedAtMicros: 1,
          ),
        ),
      );
      images.clear();
      expect(await images.open(_chat, media), _photo(9).fullBytes);
      expect(api.downloads, 2);

      await session.runWrite(
        (v) => v.transaction((tx) => tx.expireMessage('conv', 'm1')),
      );
      expect(await session.vault!.mediaPart(media.objectId, 0), isNull);
      images.clear();
      await images.open(_chat, media, messageId: 'm1');
      await settle();
      expect(await session.vault!.mediaPart(media.objectId, 0), isNull);
    });

    test('without a vault the photo shows all the same', () async {
      await session.close();
      expect(
        await images.open(_chat, media, messageId: 'm1'),
        _photo(9).fullBytes,
      );
    });
  });

  test('a forwarded photo is encrypted again for the other chat: another key, '
      'another object, the same photo', () async {
    await sends.add(_chat, _photo(7), caption: 'look');
    await settle();
    final first = delivered.single.$3.attachments.single;
    await sends.forward(
      _group,
      first,
      from: _chat,
      messageId: 'm1',
      caption: 'look',
    );
    await settle();
    final (scope, _, content) = delivered.last;
    final copy = content.attachments.single;
    expect(scope, _group);
    expect((content.forwarded, content.text), (true, 'look'));
    expect(delivered.first.$3.forwarded, isFalse);
    expect(copy.media.objectId, startsWith('g/grp/'));
    expect(copy.media.mediaKey, isNot(first.media.mediaKey));
    expect(
      api.objects[copy.media.objectId],
      isNot(api.objects[first.media.objectId]),
    );
    expect((copy.media.width, copy.media.height), (40, 30));
    expect(
      await images.openPart(_group, copy.media, 0, messageId: 'm2'),
      _photo(7).fullBytes,
    );
  });
}
