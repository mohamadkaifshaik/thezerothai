import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/format/joined_date.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';

/// The account in four lines: followers, following, posts and the month it
/// joined. Counts are plain integers, exactly as the profile header prints
/// them; the month is left out when the server did not say (never a 1970
/// date).
class AccountCard extends StatelessWidget {
  const AccountCard(this.profile, {super.key});

  final identity.Profile profile;

  static const title = 'Your account';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = [
      ('Followers', '${profile.followersCount}'),
      ('Following', '${profile.followingCount}'),
      ('Posts', '${profile.postsCount}'),
      if (profile.hasCreatedAt() && profile.createdAt.seconds > 0)
        ('Joined', formatJoinedMonth(profile.createdAt)),
    ];
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.textTheme.titleSmall),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final (i, (label, value)) in rows.indexed)
            // Read as one line ("Followers, 12"), not as two loose texts.
            Semantics(
              container: true,
              label: '$label, $value',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : Border(
                          top: BorderSide(color: context.appColors.hairline),
                        ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: AppSpacing.sm,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
