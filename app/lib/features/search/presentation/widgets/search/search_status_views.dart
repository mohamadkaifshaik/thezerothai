import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/widgets/states/app_error_view.dart'
    show rateLimitedMessage;
import '../../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

const kSearchUnavailableTitle = "Search isn't available right now";
const kSearchUnavailableBody = 'Please check back later.';

/// "Not available" (FEATURE_DISABLED): no Retry.
const searchUnavailableView = AppEmptyView(
  icon: DzIcons.search,
  title: kSearchUnavailableTitle,
  subtitle: kSearchUnavailableBody,
);

/// A first-page rate limit: friendly words, and Retry unless it is daily.
class SearchRateLimitedView extends StatelessWidget {
  const SearchRateLimitedView({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final RateLimitedException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return AppEmptyView(
      icon: DzIcons.clock,
      title: 'Too many searches',
      subtitle: rateLimitedMessage(error),
      action: error.isDaily
          ? null
          : AppPillButton(
              label: 'Try again',
              compact: true,
              onPressed: onRetry,
            ),
    );
  }
}
