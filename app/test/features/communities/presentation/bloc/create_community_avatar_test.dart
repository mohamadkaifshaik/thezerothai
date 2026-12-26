import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/bloc/create_community_cubit.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as media;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

const _rules = <pb.CommunityRule>[];

void main() {
  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(<pb.CommunityRule>[]);
  });

  late _MockCommunities repo;
  late MockMediaRepository mediaRepo;
  late FakeImagePicker picker;
  late FakeImageProcessor processor;
  late List<String?> sentAvatars;
  late List<String> sentKeys;
  Object? failWith;

  pb.Community existing({String avatarUrl = ''}) => pb.Community(
    communityId: '7',
    name: 'Chess club',
    description: 'Weekly games',
    avatarUrl: avatarUrl,
    avatarThumbUrl: avatarUrl,
  );

  CreateCommunityCubit build({String avatarUrl = '', bool media = true}) =>
      CreateCommunityCubit(
        repository: repo,
        existing: existing(avatarUrl: avatarUrl),
        picker: media ? picker : null,
        processor: media ? processor : null,
        uploader: media ? MediaUploader(repository: mediaRepo) : null,
      );

  Future<void> save(CreateCommunityCubit c) =>
      c.create(name: 'Chess club', description: 'Weekly games', rules: _rules);

  setUp(() {
    repo = _MockCommunities();
    mediaRepo = MockMediaRepository();
    picker = FakeImagePicker();
    processor = FakeImageProcessor();
    sentAvatars = [];
    sentKeys = [];
    failWith = null;
    when(
      () => repo.updateCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
        name: any(named: 'name'),
        description: any(named: 'description'),
        rules: any(named: 'rules'),
        category: any(named: 'category'),
        avatarMediaId: any(named: 'avatarMediaId'),
      ),
    ).thenAnswer((i) async {
      sentAvatars.add(i.namedArguments[#avatarMediaId] as String?);
      sentKeys.add(i.namedArguments[#idempotencyKey] as String);
      final f = failWith;
      if (f != null) throw f;
      return pb.UpdateCommunityResponse(
        community: pb.Community(communityId: '7', avatarUrl: 'https://x/a'),
      );
    });
  });

  test('the photo is offered with the media pieces wired', () {
    final plain = build(media: false);
    final wired = build();
    final creating = CreateCommunityCubit(
      repository: repo,
      picker: picker,
      processor: processor,
      uploader: MediaUploader(repository: mediaRepo),
    );
    expect(plain.canChangeAvatar, isFalse);
    expect(wired.canChangeAvatar, isTrue);
    expect(creating.canChangeAvatar, isTrue);
    plain.close();
    wired.close();
    creating.close();
  });

  test('a picked photo is uploaded as a COMMUNITY_AVATAR on Save and its id '
      'sent alone', () async {
    stubHappyUpload(mediaRepo);
    final c = build();
    picker.nextAvatar = imageBytes('a');

    await c.pickAvatar();
    expect(processor.purposes, [ImagePurpose.avatar]);
    expect(c.state.avatarPreview, isNotNull);
    expect(c.state.avatarChanged, isTrue);

    await save(c);

    expect(sentAvatars, ['m1']);
    expect(c.state.created, isNotNull);
    final purpose =
        verify(
              () => mediaRepo.createUpload(
                idempotencyKey: any(named: 'idempotencyKey'),
                purpose: captureAny(named: 'purpose'),
                images: any(named: 'images'),
              ),
            ).captured.single
            as media.MediaPurpose;
    expect(purpose, media.MediaPurpose.MEDIA_PURPOSE_COMMUNITY_AVATAR);
    await c.close();
  });

  group('a new community', () {
    late List<pb.CommunityPostApproval?> approvals;
    setUp(() {
      approvals = [];
      when(
        () => repo.createCommunity(
          idempotencyKey: any(named: 'idempotencyKey'),
          name: any(named: 'name'),
          description: any(named: 'description'),
          rules: any(named: 'rules'),
        ),
      ).thenAnswer(
        (_) async => pb.CreateCommunityResponse(
          community: pb.Community(communityId: '7', name: 'Chess club'),
        ),
      );
      when(
        () => repo.updateCommunity(
          idempotencyKey: any(named: 'idempotencyKey'),
          communityId: '7',
          avatarMediaId: any(named: 'avatarMediaId'),
          postApproval: any(named: 'postApproval'),
        ),
      ).thenAnswer((i) async {
        sentAvatars.add(i.namedArguments[#avatarMediaId] as String?);
        approvals.add(
          i.namedArguments[#postApproval] as pb.CommunityPostApproval?,
        );
        final f = failWith;
        if (f != null) throw f;
        return pb.UpdateCommunityResponse(
          community: pb.Community(communityId: '7', avatarUrl: 'https://x/a'),
        );
      });
    });

    CreateCommunityCubit creating() => CreateCommunityCubit(
      repository: repo,
      picker: picker,
      processor: processor,
      uploader: MediaUploader(repository: mediaRepo),
    );

    test('gets its photo and its post approval in one more call', () async {
      stubHappyUpload(mediaRepo);
      final c = creating();
      picker.nextAvatar = imageBytes('a');
      await c.pickAvatar();
      await c.create(
        name: 'Chess club',
        description: '',
        rules: _rules,
        postApproval:
            pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
      );
      expect(sentAvatars, ['m1']);
      expect(approvals, [
        pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
      ]);
      expect(c.state.created?.avatarUrl, 'https://x/a');
      expect(c.state.error, isNull);
      await c.close();
    });

    test('with neither is one call', () async {
      final c = creating();
      await save(c);
      expect(sentAvatars, isEmpty);
      expect(c.state.created?.communityId, '7');
      await c.close();
    });

    test('is there even when the photo did not save, and says so', () async {
      stubHappyUpload(mediaRepo);
      failWith = const NetworkException('offline');
      final c = creating();
      picker.nextAvatar = imageBytes('a');
      await c.pickAvatar();
      await save(c);
      expect(c.state.created?.communityId, '7');
      expect(c.state.error, contains("its photo didn't save"));
      await c.close();
    });
  });

  test('Remove sends "" and uploads nothing', () async {
    final c = build(avatarUrl: 'https://x/old');

    c.removeAvatar();
    expect(c.state.avatarRemoved, isTrue);
    await save(c);

    expect(sentAvatars, ['']);
    verifyNever(
      () => mediaRepo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    );
    await c.close();
  });

  test('Remove with no stored avatar only drops the pick: nothing to save', () {
    final c = build();
    c.removeAvatar();
    expect(c.state.avatarChanged, isFalse);
    c.close();
  });

  test('nothing changed: no call', () async {
    final c = build(avatarUrl: 'https://x/old');
    await save(c);
    expect(sentAvatars, isEmpty);
    expect(c.state.created, isNotNull);
    await c.close();
  });

  test(
    'a retry after a failed update reuses the media id and the key',
    () async {
      stubHappyUpload(mediaRepo);
      final c = build();
      picker.nextAvatar = imageBytes('a');
      await c.pickAvatar();
      failWith = const NetworkException('offline');

      await save(c);
      expect(c.state.error, isNotNull);
      expect(c.state.avatarPreview, isNotNull);
      failWith = null;
      await save(c);

      expect(sentAvatars, ['m1', 'm1']);
      expect(sentKeys.toSet(), hasLength(1));
      verify(
        () => mediaRepo.createUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          purpose: any(named: 'purpose'),
          images: any(named: 'images'),
        ),
      ).called(1);
      await c.close();
    },
  );

  test('MEDIA_NOT_READY from the update drops the photo so it is picked '
      'again', () async {
    stubHappyUpload(mediaRepo);
    final c = build();
    picker.nextAvatar = imageBytes('a');
    await c.pickAvatar();
    failWith = const MediaNotReadyException('gone');

    await save(c);

    expect(c.state.avatarPreview, isNull);
    expect(c.state.avatarChanged, isFalse);
    expect(c.state.error, contains('Choose it again'));
    await c.close();
  });

  test('a photo SafeSearch refuses shows its reason and is dropped', () async {
    stubHappyUpload(mediaRepo);
    when(
      () => mediaRepo.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    ).thenAnswer(
      (_) async => [rejectedResult('m1', 'This image is not allowed.')],
    );
    final c = build();
    picker.nextAvatar = imageBytes('a');
    await c.pickAvatar();

    await save(c);

    expect(sentAvatars, isEmpty);
    expect(c.state.error, 'This image is not allowed.');
    expect(c.state.avatarPreview, isNull);
    await c.close();
  });

  test('a file that is not an image shows an error and keeps the old '
      'avatar', () async {
    final c = build(avatarUrl: 'https://x/old');
    picker.nextAvatar = badBytes;

    await c.pickAvatar();

    expect(c.state.avatarPreview, isNull);
    expect(c.state.avatarChanged, isFalse);
    expect(c.state.error, isNotNull);
    await c.close();
  });

  test('a photo taken back after a failed Save is another request', () async {
    stubHappyUpload(mediaRepo);
    final c = build();
    addTearDown(c.close);
    picker.nextAvatar = imageBytes('a');
    await c.pickAvatar();
    failWith = const NetworkException('offline');
    Future<void> rename() =>
        c.create(name: 'Chess', description: 'Weekly games', rules: _rules);
    await rename();
    c.removeAvatar();
    await rename();
    expect(sentAvatars, ['m1', null]);
    expect(sentKeys.toSet(), hasLength(2));
  });
}
