import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/primitives/feedback/app_load_more_footer.dart';
import 'console_copy.dart';

/// The severity as a small label: urgent in the error colour, high in the
/// warning colour, normal muted. Always with its word (never colour
/// alone).
class SeverityBadge extends StatelessWidget {
  const SeverityBadge({super.key, required this.severity});

  final pb.CaseSeverity severity;

  @override
  Widget build(BuildContext context) {
    return AppTintBadge(
      label: severityLabel(severity),
      tone: switch (severity) {
        pb.CaseSeverity.CASE_SEVERITY_URGENT => AppTintTone.danger,
        pb.CaseSeverity.CASE_SEVERITY_HIGH => AppTintTone.warning,
        _ => AppTintTone.neutral,
      },
    );
  }
}

/// The end of a paged list: "Load more", its progress, or a page error.
class ConsoleListFooter extends StatelessWidget {
  const ConsoleListFooter({
    super.key,
    required this.hasMore,
    required this.loadingMore,
    required this.error,
    required this.onMore,
  });

  final bool hasMore;
  final bool loadingMore;
  final AppException? error;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    if (loadingMore) {
      return const AppLoadMoreFooter.loading();
    }
    final e = error;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          if (e != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                consoleErrorMessage(e),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (hasMore || e != null)
            AppPillButton(
              key: const ValueKey('console-load-more'),
              label: e == null ? 'Load more' : 'Try again',
              variant: AppButtonVariant.outline,
              stretch: true,
              onPressed: onMore,
            ),
        ],
      ),
    );
  }
}

/// A titled block of the case detail.
class ConsoleSection extends StatelessWidget {
  const ConsoleSection({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleSmall),
          ),
          const SizedBox(height: AppSpacing.xs),
          ...children,
        ],
      ),
    );
  }
}
