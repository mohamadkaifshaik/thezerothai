import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../data/stories_repository.dart';
import '../../domain/story_labels.dart';

/// The words of the snackbar offered before sharing or reposting a post
/// whose story is still developing.
const kStoryStillDevelopingPrompt =
    'Context is still developing. Read Full Story first?';

/// Before an outside link of a post with a scam warning opens: one dialog
/// that names where the link goes and what our team wrote about it.
/// Resolves to true only when the user still chooses to open [uri].
///
/// The dialog shows only the operators' words (the warning's approved
/// title), never community notes: a note voted up inside a scam warning
/// could argue the scam is legitimate (Full Story audit P1-2).
Future<bool> confirmScamLink(
  BuildContext context, {
  required StoriesRepository? repository,
  required String postId,
  required pb.StorySummary summary,
  required Uri uri,
}) async {
  final open = await showAppDialog<bool>(
    context: context,
    destructive: true,
    builder: (_) => ScamLinkDialog(
      repository: repository,
      postId: postId,
      summary: summary,
      uri: uri,
    ),
  );
  return open ?? false;
}

class ScamLinkDialog extends StatelessWidget {
  const ScamLinkDialog({
    super.key,
    this.repository,
    this.postId = '',
    required this.summary,
    required this.uri,
  });

  /// Kept for callers; the dialog reads nothing (it shows the warning's own
  /// words, which ride on [summary]).
  final StoriesRepository? repository;

  /// The post whose link is opening.
  final String postId;
  final pb.StorySummary summary;
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final title = summary.title.trim();
    return AppDialog(
      eyebrow: '⚠ Scam / Fake Promo',
      title: 'Read before you open this link',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Our team marked this post as a scam or a fake promotion. '
            'The link goes to:',
          ),
          const SizedBox(height: AppSpacing.xs),
          _LinkDestination(host: uri.host),
          if (title.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.smd),
            Text(
              title,
              key: const ValueKey('scam-dialog-title'),
              style: theme.textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.smd),
          Text(
            'Never enter a password, a code or payment details on a page '
            'you reached from a post like this.',
            style: muted,
          ),
        ],
      ),
      actions: [
        AppPillButton(
          key: const ValueKey('scam-dialog-open'),
          label: 'Open anyway',
          variant: AppButtonVariant.outline,
          onPressed: () => navigator.pop(true),
        ),
        AppPillButton(
          key: const ValueKey('scam-dialog-back'),
          label: 'Go back',
          variant: AppButtonVariant.primary,
          autofocus: true,
          onPressed: () => navigator.pop(false),
        ),
      ],
    );
  }
}

/// Asks once before a context note is reported: reports from several people
/// take a published note off the timeline until it is reviewed. Resolves to
/// true only when the user confirms.
Future<bool> confirmReportNote(BuildContext context) async {
  final report = await showAppDialog<bool>(
    context: context,
    destructive: true,
    builder: (c) {
      final navigator = Navigator.of(c);
      return AppDialog(
        title: 'Report this note?',
        body: const Text(
          'Report a note that is false, misleading or links to a bad source. '
          'Notes that several people report are reviewed by our team.',
        ),
        actions: [
          AppPillButton(
            key: const ValueKey('report-note-cancel'),
            label: 'Cancel',
            variant: AppButtonVariant.outline,
            autofocus: true,
            onPressed: () => navigator.pop(false),
          ),
          AppPillButton(
            key: const ValueKey('report-note-confirm'),
            label: 'Report',
            variant: AppButtonVariant.primary,
            onPressed: () => navigator.pop(true),
          ),
        ],
      );
    },
  );
  return report ?? false;
}

/// Asks before the source of a note that is not published yet opens: nobody
/// has reviewed it, so it may not support the note (or may be a bad site).
/// Resolves to true only when the user still chooses to open it.
Future<bool> confirmUnreviewedSource(BuildContext context, Uri uri) async {
  final open = await showAppDialog<bool>(
    context: context,
    builder: (c) {
      final navigator = Navigator.of(c);
      final d = LinkDestination.of(uri.host);
      return AppDialog(
        title: 'This source has not been reviewed yet',
        body: Text(
          'This note is still in Pending Review, so nobody has checked its '
          'source. It goes to ${d.rootDomain}.'
          '${d.lookalike ? ' The address uses non-Latin characters that can imitate another site.' : ''}',
        ),
        actions: [
          AppPillButton(
            key: const ValueKey('unreviewed-source-back'),
            label: 'Go back',
            variant: AppButtonVariant.outline,
            autofocus: true,
            onPressed: () => navigator.pop(false),
          ),
          AppPillButton(
            key: const ValueKey('unreviewed-source-open'),
            label: 'Open anyway',
            variant: AppButtonVariant.primary,
            onPressed: () => navigator.pop(true),
          ),
        ],
      );
    },
  );
  return open ?? false;
}

/// Asks before a source whose address can imitate another site opens
/// (non-Latin letters or punycode), published or not: the chip shows the
/// real address, and this says why it matters. Resolves to true only when
/// the user still chooses to open it.
Future<bool> confirmLookalikeSource(BuildContext context, Uri uri) async {
  final open = await showAppDialog<bool>(
    context: context,
    destructive: true,
    builder: (c) {
      final navigator = Navigator.of(c);
      return AppDialog(
        title: 'This address can imitate another site',
        body: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Its letters can look like a familiar site but are not. '
              'The link goes to:',
            ),
            const SizedBox(height: AppSpacing.xs),
            _LinkDestination(host: uri.host),
          ],
        ),
        actions: [
          AppPillButton(
            key: const ValueKey('lookalike-source-open'),
            label: 'Open anyway',
            variant: AppButtonVariant.outline,
            onPressed: () => navigator.pop(true),
          ),
          AppPillButton(
            key: const ValueKey('lookalike-source-back'),
            label: 'Go back',
            variant: AppButtonVariant.primary,
            autofocus: true,
            onPressed: () => navigator.pop(false),
          ),
        ],
      );
    },
  );
  return open ?? false;
}

/// Offers to read the full story before a post whose story is still
/// developing is shared or reposted. The share goes on either way; the
/// snackbar only offers the sheet.
void offerFullStoryBeforeShare(
  BuildContext context, {
  required pb.StorySummary summary,
  required VoidCallback onRead,
}) {
  if (!FullStoryShareGuard.applies(summary)) return;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('story-developing-snackbar'),
        content: const Text(kStoryStillDevelopingPrompt),
        action: SnackBarAction(label: 'Read', onPressed: onRead),
      ),
    );
}

abstract final class FullStoryShareGuard {
  /// The post has a visible story that may still change.
  static bool applies(pb.StorySummary s) =>
      s.storyId.isNotEmpty &&
      s.publishedNodeCount > 0 &&
      storyStillDeveloping(s);
}

/// Where a link goes: the site's registrable domain in bold (what decides
/// who runs the page), the full host muted under it, and a warning when the
/// address uses non-Latin characters that can imitate another site.
class _LinkDestination extends StatelessWidget {
  const _LinkDestination({required this.host});

  final String host;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = LinkDestination.of(host);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          d.rootDomain,
          key: const ValueKey('scam-dialog-root-domain'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (d.host != d.rootDomain)
          Text(
            d.host,
            key: const ValueKey('scam-dialog-full-host'),
            style: muted,
          ),
        if (d.lookalike)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'This address uses non-Latin characters that can imitate '
              'another site.',
              key: const ValueKey('scam-dialog-lookalike'),
              style: muted?.copyWith(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
