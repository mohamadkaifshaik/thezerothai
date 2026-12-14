import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'console_copy.dart';

/// The severity as a small outlined label: urgent in the error colour, high
/// in the warning colour, normal muted. Always with its word (never colour
/// alone).
class SeverityBadge extends StatelessWidget {
  const SeverityBadge({super.key, required this.severity});

  final pb.CaseSeverity severity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (severity) {
      pb.CaseSeverity.CASE_SEVERITY_URGENT => theme.colorScheme.error,
      pb.CaseSeverity.CASE_SEVERITY_HIGH => context.appColors.warning,
      _ => theme.colorScheme.onSurfaceVariant,
    };
    return ConsolePill(label: severityLabel(severity), color: color);
  }
}

/// An outlined pill label in [color].
class ConsolePill extends StatelessWidget {
  const ConsolePill({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs / 2,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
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
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.md),
        child: Center(child: CircularProgressIndicator()),
      );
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
            OutlinedButton(
              key: const ValueKey('console-load-more'),
              onPressed: onMore,
              child: Text(e == null ? 'Load more' : 'Try again'),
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
