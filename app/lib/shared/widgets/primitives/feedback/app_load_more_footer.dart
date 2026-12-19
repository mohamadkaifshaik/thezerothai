import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../format/rate_limited_message.dart';

/// The end of a paged list: a small spinner while the next page loads, or one
/// line and Retry when it failed. The rows above stay where they are.
///
/// A rate-limited failure explains the wait instead of offering Retry: the
/// list never retries one on its own, and a tap would only be refused again.
class AppLoadMoreFooter extends StatelessWidget {
  const AppLoadMoreFooter.loading({super.key}) : error = null, onRetry = null;

  const AppLoadMoreFooter.failed({
    super.key,
    required AppException this.error,
    required VoidCallback this.onRetry,
  });

  final AppException? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    if (error == null) {
      return Semantics(
        label: 'Loading more',
        liveRegion: true,
        child: const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: SizedBox(
              width: AppIconSize.md,
              height: AppIconSize.md,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      );
    }
    final rateLimited = error is RateLimitedException;
    final message = switch (error) {
      final RateLimitedException e => rateLimitedMessage(e),
      NetworkException() => "No connection. Couldn't load more.",
      _ => "Couldn't load more.",
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (!rateLimited)
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, AppSpacing.minTapTarget),
                ),
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
          ],
        ),
      ),
    );
  }
}
