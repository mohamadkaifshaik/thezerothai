// Guard for the two public pages Google Play asks every social app for: how to
// delete an account without the app, and the child safety standards. Play links
// to them from the store listing, so they must exist, name the app, say how to
// reach us and stay linked from the site. Also keeps the privacy policy's text
// on crash reports and usage statistics true while the app ships both SDKs.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _page(String name) =>
    File('web/$name')
        .readAsStringSync()
        .replaceAll(RegExp('<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ');

void main() {
  test('the account deletion page has both ways in and what is kept', () {
    final text = _page('delete-account.html');
    expect(text, contains('How to delete your Dzeroth account'));
    expect(text, contains('Choose Delete account'));
    expect(text, contains('privacy@dzeroth.com'));
    expect(text, contains('What is deleted'));
    expect(text, contains('What is kept, and for how long'));
    expect(text, contains('does not cancel a subscription'));
  });

  test('the child safety page has the ban, the report path and a contact', () {
    final text = _page('child-safety.html');
    expect(
      text,
      contains('Dzeroth does not allow child sexual abuse or exploitation'),
    );
    // The label of ReportReason.REPORT_REASON_CHILD_SAFETY in the app.
    expect(text, contains('Harm to a child'));
    expect(text, contains('responsible for child safety'));
    expect(text, contains('privacy@dzeroth.com'));
  });

  test('every site page links to child safety, Help to account deletion', () {
    for (final name in const [
      'about.html',
      'child-safety.html',
      'delete-account.html',
      'help.html',
      'landing.html',
      'privacy.html',
      'rules.html',
      'terms.html',
    ]) {
      expect(
        File('web/$name').readAsStringSync(),
        contains('href="/child-safety.html"'),
        reason: name,
      );
    }
    for (final name in const ['help.html', 'privacy.html']) {
      expect(
        File('web/$name').readAsStringSync(),
        contains('href="/delete-account.html"'),
        reason: name,
      );
    }
  });

  test('the privacy policy names the opt-in SDKs the app ships', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('firebase_crashlytics:'));
    expect(pubspec, contains('firebase_analytics:'));
    final text = _page('privacy.html');
    expect(text, contains('Firebase Crashlytics'));
    expect(text, contains('Google Analytics for Firebase'));
    expect(text, contains('only if you switch them on'));
    expect(text, isNot(contains('has no crash reporting or analytics')));
  });
}
