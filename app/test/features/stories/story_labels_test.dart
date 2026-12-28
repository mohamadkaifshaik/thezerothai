import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/stories/domain/story_labels.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_stories_repository.dart';

void main() {
  test('every refusal says why, and an unknown one what to do', () {
    // decide.go and source.go, metadata["reason"].
    const reasons = [
      'account_too_new',
      'story_mismatch',
      'post_kind',
      'already_added',
      'story_full',
      'own_node',
      'node_closed',
      'circular_source',
      'source_too_new',
      'url_shortener',
      'source_redirects',
      'link_not_allowed',
      'story_locked',
      'source_unreachable',
      'scam_source',
    ];
    final said = {
      for (final r in reasons) storyErrorMessage(StateConflictException(r)),
    };
    expect(said, hasLength(reasons.length));
    final unknown = storyErrorMessage(const StateConflictException('new'));
    expect(said, isNot(contains(unknown)));
    expect(unknown, "That can't be done right now. Please try again later.");
    expect(storyErrorMessage(const NetworkException('off')), 'off');
  });

  test('act labels follow the story type', () {
    final e = StoryActLabels.of(StoryType.STORY_TYPE_EVENT);
    expect(
      [e.before, e.here, e.after],
      ['BEFORE', 'THIS CLIP (YOU ARE HERE)', 'AFTER'],
    );
    final c = StoryActLabels.of(StoryType.STORY_TYPE_CLAIM);
    expect(
      [c.before, c.here, c.after],
      ['ORIGINAL SOURCE', 'THIS POST', 'LATER CONTEXT'],
    );
    expect(c.phase(StoryPhase.STORY_PHASE_AFTER), 'LATER CONTEXT');
  });

  test('pill tone and words follow the status', () {
    expect(
      storyPillTone(StoryStatus.STORY_STATUS_VERIFIED),
      StoryPillTone.verified,
    );
    expect(
      storyPillTone(StoryStatus.STORY_STATUS_DEVELOPING),
      StoryPillTone.developing,
    );
    expect(
      storyPillTone(StoryStatus.STORY_STATUS_DISPUTED),
      StoryPillTone.disputed,
    );
    expect(
      storyPillTone(StoryStatus.STORY_STATUS_SCAM_WARNING),
      StoryPillTone.scam,
    );
    expect(
      storyPillLabel(
        storySummary(status: StoryStatus.STORY_STATUS_SCAM_WARNING),
      ),
      '⚠ Scam / Fake Promo · Read Before Clicking',
    );
    expect(storyStillDeveloping(storySummary()), isTrue);
    expect(
      storyStillDeveloping(
        storySummary(status: StoryStatus.STORY_STATUS_VERIFIED),
      ),
      isFalse,
    );
  });

  test('a source link is optional, or a full http(s) link to a site', () {
    expect(sourceUrlError(''), isNull);
    expect(sourceUrlError('  '), isNull);
    expect(sourceUrlError('example.org/a'), isNotNull);
    expect(sourceUrlError('javascript:alert(1)'), isNotNull);
    expect(sourceUrlError('ftp://example.org/a'), isNotNull);
    expect(sourceUrlError('https://user:pw@example.org/a'), isNotNull);
    expect(sourceUrlError('https://localhost/a'), isNotNull);
    expect(sourceUrlError('https://example.org/a'), isNull);
    expect(sourceUrlError(' http://news.example.org/x?y=1 '), isNull);
  });

  test('source chip shows the bare domain', () {
    expect(sourceChipLabel(storyNode('a')), 'example.org');
    final n = storyNode('b')
      ..sourceDomain = ''
      ..sourceUrl = 'https://www.news.example.com/p';
    expect(sourceChipLabel(n), 'news.example.com');
  });

  test('storyHeading is neutral until a title is approved', () {
    expect(storyHeading(pb.StorySummary()), 'Full Story');
    expect(
      storyHeading(pb.StorySummary(publishedNodeCount: 1)),
      'Full Story · 1 note',
    );
    expect(
      storyHeading(pb.StorySummary(publishedNodeCount: 3)),
      'Full Story · 3 notes',
    );
    expect(
      storyHeading(
        pb.StorySummary(title: 'Bridge closure', publishedNodeCount: 3),
      ),
      'Bridge closure',
    );
  });

  test(
    'LinkDestination shows the registrable domain and flags look-alikes',
    () {
      final a = LinkDestination.of('login.paypal.com.evil-promo.co');
      expect(a.rootDomain, 'evil-promo.co');
      expect(a.host, 'login.paypal.com.evil-promo.co');
      expect(a.lookalike, isFalse);
      expect(LinkDestination.of('news.bbc.co.uk').rootDomain, 'bbc.co.uk');
      expect(LinkDestination.of('example.com').rootDomain, 'example.com');
      final cyr = LinkDestination.of(
        Uri.parse('https://p\u0430ypal.com/x').host,
      );
      expect(cyr.lookalike, isTrue);
      expect(cyr.rootDomain, 'p\u0430ypal.com');
      expect(LinkDestination.of('xn--pypal-4ve.com').lookalike, isTrue);
    },
  );

  test('a page on a shared host names its own subdomain', () {
    expect(
      LinkDestination.of('paypal-refunds.github.io').rootDomain,
      'paypal-refunds.github.io',
    );
    expect(
      LinkDestination.of('a.b.shop-promo.vercel.app').rootDomain,
      'shop-promo.vercel.app',
    );
    expect(LinkDestination.of('github.io').rootDomain, 'github.io');
    expect(LinkDestination.of('docs.github.com').rootDomain, 'github.com');
  });

  test('a note still being rated reads as proposed', () {
    expect(proposedLabel('AFTER'), 'PROPOSED · AFTER');
    expect(
      proposedLabel(StoryActLabels.claim.after),
      'PROPOSED · LATER CONTEXT',
    );
  });
}
