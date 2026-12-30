import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../../premium/domain/subscription_models.dart';
import '../../../premium/presentation/plus_upsell.dart';
import '../../domain/post_text_rules.dart';
import '../post_subscription_policy.dart';

/// What to say when a post is past its length limit ([problem] is
/// [PostDraftProblem.tooLong]; otherwise nothing). Under the Plus limit, and
/// where Plus can be bought, the Plus upsell with an "Upgrade" button;
/// otherwise the limit itself. Renders an [Expanded], so place it in a `Row`.
class PostLimitHint extends StatelessWidget {
  const PostLimitHint({super.key, required this.problem, required this.limit});

  final PostDraftProblem? problem;

  /// The draft's current limit in characters (`subscriptionPostLimit`).
  final int limit;

  @override
  Widget build(BuildContext context) {
    if (problem != PostDraftProblem.tooLong) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall;
    if (limit < SubscriptionCapabilities.plus.maxPostRunes &&
        subscriptionCanUpsell(context)) {
      return Expanded(
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              context.select<OnboardingBloc?, String>(plusUpsellText),
              style: style,
            ),
            AppPillButton(
              label: 'Upgrade',
              variant: AppButtonVariant.text,
              onPressed: () => openPlusUpsell(context),
            ),
          ],
        ),
      );
    }
    return Expanded(
      child: Text(
        'Posts can be up to '
        '${NumberFormat.decimalPattern('en').format(limit)} characters.',
        style: style?.copyWith(color: theme.colorScheme.error),
      ),
    );
  }
}
