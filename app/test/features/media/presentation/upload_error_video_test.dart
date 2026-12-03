import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/presentation/media_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a failed video upload names the video, never photos', () {
    final errors = <AppException>[
      const NetworkException('x'),
      const ValidationException('x'),
      const MediaNotReadyException('x'),
      const FeatureDisabledException('x', feature: 'media'),
      const DegradedModeException('x'),
      const ScreeningUnavailableException('x'),
      const EmailNotVerifiedException('x'),
      const UploadInterruptedException('x'),
      const UnknownApiException('x'),
    ];
    for (final error in errors) {
      final message = uploadErrorMessage(error, video: true);
      expect(message.toLowerCase(), isNot(contains('photo')), reason: '$error');
    }
    expect(
      uploadErrorMessage(const UnknownApiException('x'), video: true),
      "Couldn't upload your video. Please try again.",
    );
    expect(
      uploadErrorMessage(const NetworkException('x'), video: true),
      'No connection. Your video was not sent; check your network and try '
      'again.',
    );
  });

  test('photo posts keep their wording', () {
    expect(
      uploadErrorMessage(const UnknownApiException('x')),
      "Couldn't upload your photos. Please try again.",
    );
  });

  test('the server explains a refused file in its own words', () {
    const error = ValidationException('Too long.', field: 'media');
    expect(uploadErrorMessage(error, video: true), 'Too long.');
  });
}
