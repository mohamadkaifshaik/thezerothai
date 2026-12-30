import 'package:dzeroth/shared/widgets/post/link_preview/open_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeUrlLauncherPlatform extends UrlLauncherPlatform {
  final List<String> launched = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return true;
  }
}

void main() {
  late _FakeUrlLauncherPlatform launcher;

  setUp(() {
    launcher = _FakeUrlLauncherPlatform();
    UrlLauncherPlatform.instance = launcher;
  });

  test('opens web links', () async {
    for (final link in ['https://example.com/a?b=c', 'http://example.com']) {
      expect(await launchExternalLink(Uri.parse(link)), isTrue, reason: link);
    }
    expect(launcher.launched, [
      'https://example.com/a?b=c',
      'http://example.com',
    ]);
  });

  // The links come from other people's posts, profiles and messages, and the
  // server cannot check the ones in an encrypted chat.
  test('never hands another scheme to the system', () async {
    for (final link in [
      'javascript:alert(1)',
      'intent://scan/#Intent;scheme=zxing;end',
      'file:///etc/hosts',
      'tel:+15551234567',
      'dzeroth://post/1',
      '/post/1',
      'https:///no-host',
    ]) {
      expect(await launchExternalLink(Uri.parse(link)), isFalse, reason: link);
    }
    expect(launcher.launched, isEmpty);
  });
}
