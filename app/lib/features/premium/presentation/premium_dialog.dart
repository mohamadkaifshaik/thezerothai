import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../shared/widgets/primitives/display/app_note.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../domain/premium_plans.dart';
import '../domain/subscription_models.dart';
import 'bloc/subscription_cubit.dart';
import 'subscription_view.dart';

/// The Subscriptions page (`/premium`): Free and Plus side by side in plain
/// lines, over the current page and reached only by `push`. Full screen below
/// 600 dp with Plus first and its button at the bottom; a dialog at most
/// [AppSize.plansDialog] wide from 600 dp. Escape, system Back and a tap on
/// the barrier close it.
///
/// With billing configured it says how the account's subscription stands and
/// offers what the store allows now; the price is the store's. While nothing
/// can be bought, a line stands in the button's place.
class PremiumDialog extends StatelessWidget {
  const PremiumDialog({super.key});

  static const title = 'Room for longer thoughts';
  static const subtitle = 'Plus is for people who write.';
  static const titleKey = ValueKey('premium-dialog-title');

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SubscriptionCubit?>();
    if (cubit != null && !cubit.offeringsRequested) {
      unawaited(cubit.ensureOfferingsLoaded());
    }
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final content = cubit == null
        ? _Page(phone: phone)
        : BlocBuilder<SubscriptionCubit, SubscriptionState>(
            bloc: cubit,
            builder: (context, state) => _Page(
              phone: phone,
              billing: _Billing(
                cubit,
                state,
                SubscriptionView.of(cubit, state),
              ),
            ),
          );
    if (phone) {
      return Dialog.fullscreen(
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: SafeArea(child: content),
      );
    }
    return AppDialogFrame(maxWidth: AppSize.plansDialog, child: content);
  }
}

/// The page of the Premium route: a barrier-dismissible dialog on the root
/// navigator, so the page underneath (and its selected tab) stays as it was.
class PremiumDialogPage extends Page<void> {
  const PremiumDialogPage({super.key});

  @override
  Route<void> createRoute(BuildContext context) {
    return DialogRoute<void>(
      context: context,
      settings: this,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: context.appColors.scrim,
      // The dialog keeps clear of the safe area itself.
      useSafeArea: false,
      builder: (_) => const PremiumDialog(),
    );
  }
}

/// The store side of the page; absent while billing is not configured.
class _Billing {
  const _Billing(this.cubit, this.state, this.view);

  final SubscriptionCubit cubit;
  final SubscriptionState state;
  final SubscriptionView view;

  /// A purchase the store or the server still checks.
  bool get waiting =>
      state.phase == SubscriptionPhase.pending ||
      state.phase == SubscriptionPhase.verifying;

  SubscriptionOffering? get offering =>
      view.canBuy ? state.offerings.single : null;
}

class _Page extends StatelessWidget {
  const _Page({required this.phone, this.billing});

  final bool phone;
  final _Billing? billing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final billing = this.billing;
    // Nullable: a preview of the page has no session around it.
    bool on(String feature) => context.select<OnboardingBloc?, bool>(
      (bloc) => bloc?.state.enabledFeatures.contains(feature) ?? false,
    );
    final plus = _PlanCard.plus(
      lines: plusCardLines(
        scheduling: on(kFeaturePosts) && on(kFeatureScheduledPosts),
        ticks: on(kFeatureVerifiedTicks),
      ),
      price: switch (billing) {
        null => formatRupees(kPremiumPlans.single.pricePaise),
        final b => b.offering?.localizedPrice,
      },
      yours:
          billing?.view.tier == SubscriptionTier.plus ||
          billing?.view.tier == SubscriptionTier.premium,
    );
    final free = _PlanCard.free(
      yours: billing?.view.tier == SubscriptionTier.free,
    );
    final heading = Focus(
      autofocus: true,
      skipTraversal: true,
      child: Semantics(
        header: true,
        child: Text(
          PremiumDialog.title,
          key: PremiumDialog.titleKey,
          style: theme.textTheme.displaySmall?.copyWith(
            fontSize: phone ? 30 : 28,
          ),
        ),
      ),
    );
    final lead = Text(
      PremiumDialog.subtitle,
      style: theme.textTheme.bodyLarge?.copyWith(
        fontSize: AppFontSize.row,
        height: 24 / 16,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final close = AppIconButton(
      icon: DzIcons.close,
      tooltip: 'Close',
      onPressed: () => Navigator.of(context).pop(),
    );
    final status = billing == null ? null : _Status(billing);
    final beside = !phone && MediaQuery.textScalerOf(context).scale(1) < 1.5;
    if (phone) {
      return SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.sm,
                ),
                child: close,
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                // A tall phone pins the actions at the bottom; where the
                // page scrolls they follow the plans.
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        0,
                        AppSpacing.md,
                        AppSpacing.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.xs,
                                  0,
                                  AppSpacing.xs,
                                  18,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [heading, lead],
                                ),
                              ),
                              ?status,
                              plus,
                              const SizedBox(height: 14),
                              free,
                              const SizedBox(height: 14),
                            ],
                          ),
                          _Actions(billing: billing, phone: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 20, 28, AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [heading, lead],
                ),
              ),
              Transform.translate(offset: const Offset(10, 0), child: close),
            ],
          ),
          const SizedBox(height: 18),
          ?status,
          if (beside)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Expanded(child: free),
                  Expanded(child: plus),
                ],
              ),
            )
          else ...[
            free,
            const SizedBox(height: 14),
            plus,
          ],
          const SizedBox(height: 18),
          _Actions(billing: billing, phone: false),
        ],
      ),
    );
  }
}

/// How the subscription stands, when it is more than "You are on Free":
/// announced as it changes.
class _Status extends StatelessWidget {
  const _Status(this.billing);

  final _Billing billing;

  @override
  Widget build(BuildContext context) {
    final view = billing.view;
    // Said by the badge on the card, or by the line in the button's place.
    final quiet =
        billing.state.phase == SubscriptionPhase.ready &&
        view.tier == SubscriptionTier.free;
    return Semantics(
      liveRegion: true,
      container: true,
      child: quiet && !view.busy
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppNote(
                    [
                      quiet ? 'Asking the store…' : view.message,
                      ?view.lastCheck,
                    ].join('\n'),
                    icon: billing.waiting ? DzIcons.clock : null,
                    tone:
                        billing.waiting ||
                            billing.state.phase == SubscriptionPhase.unavailable
                        ? AppNoteTone.warning
                        : AppNoteTone.info,
                  ),
                  if (view.busy)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.sm),
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Get Plus or the line in its place, and what else the store offers now.
class _Actions extends StatelessWidget {
  const _Actions({required this.billing, required this.phone});

  final _Billing? billing;
  final bool phone;

  static const _staysFree =
      'Plans, messages and communities stay free for everyone.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fine = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final billing = this.billing;
    if (billing == null) {
      return Text(
        'India launch price includes GST. Checkout is currently unavailable. '
        '$_staysFree',
        textAlign: phone ? TextAlign.center : null,
        style: fine,
      );
    }
    final cubit = billing.cubit;
    final view = billing.view;
    final offering = billing.offering;
    final signedIn = billing.state.uid != null;
    final buy = offering == null
        ? null
        : AppPillButton(
            label: 'Get Plus',
            size: AppButtonSize.large,
            onPressed: () => cubit.purchase(offering),
          );
    final closed =
        offering == null &&
        billing.state.phase == SubscriptionPhase.ready &&
        view.tier == SubscriptionTier.free &&
        !view.busy;
    AppPillButton link(String label, VoidCallback? onPressed) => AppPillButton(
      label: label,
      variant: AppButtonVariant.text,
      onPressed: onPressed,
    );
    final links = [
      if (closed &&
          view.hasStoreUi &&
          billing.state.access?.purchasesAvailable == true)
        link('Retry', cubit.retryOfferings),
      if (signedIn)
        link(
          view.hasStoreUi ? 'Restore purchases' : 'Recover subscription status',
          view.busy || billing.state.phase == SubscriptionPhase.pending
              ? null
              : cubit.restore,
        ),
      if (view.hasStoreUi && view.tier != SubscriptionTier.free && signedIn)
        link(
          'Manage subscription',
          view.busy ? null : cubit.manageSubscription,
        ),
      if (signedIn &&
          (billing.waiting ||
              billing.state.phase == SubscriptionPhase.unavailable))
        link(
          'Refresh status',
          view.busy ? null : () => cubit.refresh(loadOfferings: true),
        ),
      link('Get help', () => unawaited(launchHelpPage(context))),
    ];
    // The stores ask for both wherever a subscription is sold.
    final legal = offering == null
        ? null
        : Wrap(
            alignment: phone ? WrapAlignment.center : WrapAlignment.start,
            children: [
              link('Terms', () => unawaited(launchTerms(context))),
              link(
                'Privacy Policy',
                () => unawaited(launchPrivacyPolicy(context)),
              ),
            ],
          );
    final renews = offering == null
        ? null
        : phone
        ? 'Renews monthly until you cancel in your store account.'
        : 'Renews monthly until you cancel in Google Play or the App Store.';
    if (phone) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          ?buy,
          if (closed) AppNote(view.message),
          Text(
            [?renews, if (offering == null) _staysFree].join(' '),
            textAlign: TextAlign.center,
            style: fine,
          ),
          Wrap(alignment: WrapAlignment.center, children: links),
          ?legal,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        if (closed) AppNote(view.message),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: AppSpacing.xs,
          children: [
            if (buy != null)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 200),
                child: buy,
              ),
            ...links,
          ],
        ),
        Text([?renews, _staysFree].join(' '), style: fine),
        ?legal,
      ],
    );
  }
}

/// One plan in plain lines: its name, its price and what it gives. Read as
/// one thing.
class _PlanCard extends StatelessWidget {
  const _PlanCard.plus({
    required String? price,
    required this.lines,
    required this.yours,
  }) : name = 'Plus',
      price = price ?? 'Monthly',
      period = price == null ? '' : 'a month',
      featured = true;

  const _PlanCard.free({required this.yours})
    : name = 'Free',
      // No amount: beside a store price it could be in the wrong currency.
      price = 'No charge',
      period = '',
      lines = const [
        'Posts up to 280 characters',
        'Read articles',
        'Plans, messages and communities',
      ],
      featured = false;

  final String name;
  final String price;
  final String period;
  final List<String> lines;
  final bool featured;

  /// The account is on this plan.
  final bool yours;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final muted = theme.colorScheme.onSurfaceVariant;
    return MergeSemantics(
      child: Container(
        // With the border, the same on both cards.
        padding: EdgeInsets.all(featured ? 19 : 20),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: featured
              ? Border.all(color: colors.accentText, width: 2)
              : Border.all(color: colors.controlBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            // As tall with the badge as without, so the two cards line up.
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 28),
              child: Row(
                spacing: 10,
                children: [
                  Text(name, style: theme.textTheme.titleLarge),
                  if (yours)
                    const Flexible(
                      child: AppTintBadge(
                        label: 'Your plan',
                        tone: AppTintTone.neutral,
                      ),
                    ),
                ],
              ),
            ),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: price,
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontSize: 34,
                      height: 40 / 34,
                      fontWeight: AppTypeTokens.weightDisplay,
                    ),
                  ),
                  if (period.isNotEmpty)
                    TextSpan(
                      text: ' $period',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: AppFontSize.body,
                        color: muted,
                      ),
                    ),
                ],
              ),
            ),
            Column(
              spacing: 10,
              children: [
                for (final line in lines)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      DzIcon(
                        DzIcons.check,
                        size: AppIconSize.md,
                        color: featured ? colors.accentText : muted,
                      ),
                      Expanded(
                        child: Text(
                          line,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: AppFontSize.body,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
