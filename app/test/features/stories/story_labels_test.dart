import 'package:dzeroth/features/stories/domain/story_labels.dart';
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/stories/v1/stories.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_stories_repository.dart';

void main() {
  test('act labels follow the story type', () {
    final e = StoryActLabels.of(StoryType.STORY_TYPE_EVENT);
    expect(
      [e.before, e.here, e.after],
      ['BEFORE', 'THIS CLIP (YOU ARE HERE)', 'AFTER'],
    );
    final c = StoryActLabels.of(StoryType.STORY_TYPE_CLAIM);
    expect(
      [c.before, c.here, c.after],
      ['ORIGINAL SOURCE', 'THIS POST', 'VERIFIED CONTEXT'],
    );
    expect(c.phase(StoryPhase.STORY_PHASE_AFTER), 'VERIFIED CONTEXT');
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
      StoryPillTone.developing,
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

  test('source links must be full http(s) links to a site', () {
    expect(sourceUrlError(''), isNotNull);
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
}
