import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'entry_page.dart';

/// A page that stands between signing in and the app, and says why: a sign, a
/// title, a sentence, what belongs to it ([children]) and the [actions], the
/// main one first. On a phone the actions are pinned at the bottom.
class EntryGate extends StatelessWidget {
  const EntryGate({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.actions,
    this.children = const [],
    this.tint,
  });

  final Widget icon;
  final String title;
  final String message;
  final List<Widget> children;
  final List<Widget> actions;

  /// Behind [icon]; the app's mint when null.
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return EntryPage(
      centred: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color:
                    tint ?? context.appColors.accentText.withValues(alpha: .14),
                shape: BoxShape.circle,
              ),
              child: icon,
            ),
          ),
          const SizedBox(height: 16),
          // Announced: the page may take the place of the one that was open.
          Semantics(
            liveRegion: true,
            container: true,
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.displaySmall),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          for (final child in children) ...[
            const SizedBox(height: 12),
            child,
          ],
        ],
      ),
      actions: Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: actions,
        ),
      ),
    );
  }
}
