import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/media/media_link_expiry.dart';
import 'package:flutter_test/flutter_test.dart';

String _link(Duration age, {String host = 'storage.googleapis.com'}) {
  final stamp = DateTime.now()
      .subtract(age)
      .toUtc()
      .toIso8601String()
      .replaceAll(RegExp(r'[-:]'), '')
      .replaceAll(RegExp(r'\.\d+'), '');
  return 'https://$host/dzeroth-dev-media/m/0123823687679856640.jpg'
      '?X-Goog-Date=$stamp&X-Goog-Expires=1800';
}

void main() {
  group('hasExpiredMediaLink', () {
    test('finds an expired author avatar', () {
      final view = pb.PostView(
        post: pb.Post(
          author: common.AuthorSnapshot(
            avatarUrl: _link(const Duration(hours: 9)),
          ),
        ),
      );
      expect(hasExpiredMediaLink(view), isTrue);
    });

    test('finds an expired photo in a repeated media list', () {
      final view = pb.PostView(
        post: pb.Post(
          media: [
            common.MediaRef(url: _link(Duration.zero)),
            common.MediaRef(thumbUrl: _link(const Duration(minutes: 45))),
          ],
        ),
      );
      expect(hasExpiredMediaLink(view), isTrue);
    });

    test('links that still work, other hosts and text do not count', () {
      final view = pb.PostView(
        post: pb.Post(
          text: _link(const Duration(hours: 9)),
          author: common.AuthorSnapshot(avatarUrl: _link(Duration.zero)),
          media: [
            common.MediaRef(
              url: _link(const Duration(hours: 9), host: 'example.com'),
            ),
          ],
        ),
      );
      expect(hasExpiredMediaLink(view), isFalse);
    });

    test('a link with less than the margin left counts', () {
      final view = pb.PostView(
        post: pb.Post(
          author: common.AuthorSnapshot(
            avatarUrl: _link(const Duration(minutes: 29, seconds: 30)),
          ),
        ),
      );
      expect(hasExpiredMediaLink(view), isTrue);
    });
  });
}
