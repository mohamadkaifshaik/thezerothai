import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/shared/widgets/post/link_preview/open_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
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

  const post = '/post/1000000000000000001';

  testWidgets('a link to this app opens its page here, any other outside', (
    tester,
  ) async {
    late BuildContext page;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) {
            page = context;
            return const Text('feed');
          },
        ),
        GoRoute(path: post, builder: (_, _) => const Text('the post')),
      ],
    );
    await tester.pumpWidget(
      ShareLinksScope(
        links: const ShareLinks(origin: 'https://dzeroth.com'),
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    final outside = [
      'https://example.com$post',
      'https://dzeroth.com.example.net$post',
      // Ours, but not a page people share: never opened from a post.
      'https://dzeroth.com/settings/delete-account',
      'https://dzeroth.com//example.net/post/1',
    ];
    for (final link in outside) {
      await openLink(page, Uri.parse(link));
      await tester.pumpAndSettle();
      expect(find.text('feed'), findsOneWidget, reason: link);
    }
    expect(launcher.launched, outside);

    await openLink(page, Uri.parse('https://dzeroth.com$post?utm_source=x'));
    await tester.pumpAndSettle();
    expect(find.text('the post'), findsOneWidget);
    expect(launcher.launched, outside);
    // Pushed: Back returns to the feed.
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('feed'), findsOneWidget);
  });
}
