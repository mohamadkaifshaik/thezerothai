import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/posts/presentation/post_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('CreatePost answers about the attachment name a video', () {
    expect(
      createPostErrorMessage(
        const MediaNotReadyException('x', mediaId: 'm1'),
        video: true,
      ),
      'Your video is no longer available. Remove it and try again.',
    );
    expect(
      createPostErrorMessage(
        const FeatureDisabledException('x', feature: 'media'),
        video: true,
      ),
      "Videos can't be added to posts right now. Remove the video and post "
      'again, or try later.',
    );
  });

  test('photo posts keep their wording', () {
    expect(
      createPostErrorMessage(const MediaNotReadyException('x', mediaId: 'm1')),
      'One of your photos is no longer available. Remove it and try again.',
    );
  });
}
