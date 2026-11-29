import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/post_card.dart';
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../../../shared/widgets/primitives/app_pill_button.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import 'home_top_bar.dart';

/// The entry row under the Home tab bar: the viewer's avatar and a "What's
/// your plan?" prompt drawn as an outlined pill field (the Feed designs). It
/// only navigates: the row opens the existing composer (`/compose`); nothing
/// is typed here. The tablet and desktop layouts add a Post button at the
/// end that opens the same composer. In line with the post cards below it:
/// their gutter, a 42 dp avatar and the 12 dp gap.
///
/// The pill is ink on the page's Material (an [Ink]), so the row's ripple
/// and keyboard focus highlight paint over it; keyboard focus also draws the
/// field's 2 dp teal focus border (`.search.on`).
///
/// Shown by [HomeScreen] under the same rule as the shell's "New post"
/// button (`canComposeAt`). Rebuilds only when the viewer's avatar or name
/// changes.
class HomeComposerEntry extends StatefulWidget {
  const HomeComposerEntry({super.key, this.referenceStyle = false});

  final bool referenceStyle;

  // The artboard's 46 px content height plus two 1.5 px borders.
  static const _referencePromptHeight = 49.0;

  static const promptLabel = "What's your plan?";

  @override
  State<HomeComposerEntry> createState() => _HomeComposerEntryState();
}

class _HomeComposerEntryState extends State<HomeComposerEntry> {
  bool _focused = false;

  static void _openComposer(BuildContext context) =>
      context.push(AppRouter.composePath);

  @override
  Widget build(BuildContext context) {
    const promptLabel = HomeComposerEntry.promptLabel;
    final theme = Theme.of(context);
    final avatarUrl = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.avatarThumbUrl ?? '',
    );
    final name = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.displayName ?? '',
    );
    final referenceStyle = widget.referenceStyle;
    final referenceLight =
        referenceStyle && theme.brightness == Brightness.light;
    final gutter = referenceStyle ? AppSpacing.md : postCardGutterOf(context);
    final outline = referenceLight
        ? AppPalette.mutedOnDark
        : theme.colorScheme.outline;
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: referenceLight
                ? AppPalette.lightContainerHighest
                : theme.colorScheme.outlineVariant,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: gutter,
          vertical: AppSpacing.smd,
        ),
        child: Row(
          children: [
            Expanded(
              // One button for the avatar and the prompt, announced once.
              child: Semantics(
                button: true,
                enabled: true,
                label: promptLabel,
                onTap: () => _openComposer(context),
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  onTap: () => _openComposer(context),
                  onFocusChange: (focused) =>
                      setState(() => _focused = focused),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: referenceStyle
                          ? HomeComposerEntry._referencePromptHeight
                          : AppSpacing.minTapTarget,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: referenceStyle ? 40 : AppSpacing.minTapTarget,
                          child: Center(
                            child: referenceStyle
                                ? avatarUrl.isEmpty
                                      ? const HomeMonogram()
                                      : AppAvatar(url: avatarUrl, name: name)
                                : AppAvatar.sized(
                                    url: avatarUrl,
                                    size: AppAvatarSize.post,
                                    name: name,
                                  ),
                          ),
                        ),
                        const SizedBox(width: kPostAvatarGap),
                        Expanded(
                          // The look of a field (dz.css `.search`): white,
                          // the 3:1 outline, a pill; still only a button.
                          // Ink, not a box: the InkWell's highlight paints
                          // over it.
                          child: Ink(
                            decoration: BoxDecoration(
                              color: referenceStyle
                                  ? null
                                  : theme.colorScheme.surfaceContainer,
                              borderRadius: BorderRadius.circular(
                                referenceStyle
                                    ? HomeComposerEntry._referencePromptHeight /
                                          2
                                    : AppRadius.pill,
                              ),
                              border: _focused
                                  ? Border.all(
                                      color: theme.colorScheme.primary,
                                      width: 2,
                                    )
                                  : Border.all(
                                      color: outline,
                                      width: referenceStyle ? 1.5 : 1,
                                    ),
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: referenceStyle
                                    ? HomeComposerEntry._referencePromptHeight
                                    : AppSpacing.minTapTarget,
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: referenceStyle
                                      ? 18
                                      : AppSpacing.md,
                                  vertical: AppSpacing.sm,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    promptLabel,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontWeight: referenceStyle
                                          ? FontWeight.w400
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (wide) ...[
              const SizedBox(width: AppSpacing.smd),
              AppPillButton(
                label: 'Post',
                compact: true,
                onPressed: () => _openComposer(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
