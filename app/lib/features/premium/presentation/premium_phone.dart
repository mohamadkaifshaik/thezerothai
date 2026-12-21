import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../domain/premium_plans.dart';
import '../domain/subscription_models.dart';
import 'bloc/subscription_cubit.dart';
import 'premium_dialog.dart';
import 'subscription_view.dart';

/// The phone Plus page (design screen 27), the body of [PremiumDialog] below
/// 600 dp: a full navy page, teal rings top-right, the close X, the Plus card
/// and its actions. Billing state, actions and copy are the same as the wide
/// dialog's; there is no billing-period switch because the app sells one
/// monthly Plus product (`kPremiumPlans`) and no yearly one.
class PremiumPhonePage extends StatelessWidget {
  const PremiumPhonePage({super.key, required this.cubit});

  /// Null when billing is not configured: the informational preview.
  final SubscriptionCubit? cubit;

  /// The Plus benefits, from the plan comparison of the wide dialog.
  static const perks = [
    'Everything in Free',
    'Posts up to 15,000 characters',
    'Article publishing',
  ];

  static const freeSummary =
      'Free plan: read and follow conversations, reply, message, and write '
      'posts up to 280 characters.';

  @override
  Widget build(BuildContext context) {
    if (cubit case final c? when !c.offeringsRequested) {
      unawaited(c.ensureOfferingsLoaded());
    }
    final Widget content = switch (cubit) {
      final cubit? => BlocBuilder<SubscriptionCubit, SubscriptionState>(
        bloc: cubit,
        builder: (context, state) => _PhoneBody(cubit: cubit, state: state),
      ),
      _ => const _PhoneBody(),
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        const Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(child: CustomPaint(painter: _RingsPainter())),
          ),
        ),
        SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: AppPremiumPhone.headerHeight,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppPremiumPhone.headerPadH,
                    ),
                    child: IconButton(
                      tooltip: 'Close',
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(
                          AppPremiumPhone.closeTarget,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const DzIcon(
                        DzIcons.close,
                        size: AppPremiumPhone.closeIcon,
                        color: AppPremiumPhone.ink,
                        strokeWidth: AppPremiumPhone.closeStroke,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ),
              Expanded(child: SingleChildScrollView(child: content)),
            ],
          ),
        ),
      ],
    );
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(
      size.width - AppPremiumPhone.ringsFromTopEnd.dx,
      AppPremiumPhone.ringsFromTopEnd.dy,
    );
    for (final (radius, alpha) in AppPremiumPhone.rings) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppPremiumPhone.accent.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter oldDelegate) => false;
}

class _PhoneBody extends StatelessWidget {
  const _PhoneBody({this.cubit, this.state});

  final SubscriptionCubit? cubit;
  final SubscriptionState? state;

  @override
  Widget build(BuildContext context) {
    final cubit = this.cubit;
    final state = this.state;
    final view = cubit != null && state != null
        ? SubscriptionView.of(cubit, state)
        : null;
    final preview = view == null;
    final canBuy = view?.canBuy ?? false;
    final offering = canBuy ? state!.offerings.single : null;
    final price = offering?.localizedPrice;
    final grey = const TextStyle(
      fontSize: AppPremiumPhone.noteSize,
      color: AppPremiumPhone.muted,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppPremiumPhone.bodyPadH,
        0,
        AppPremiumPhone.bodyPadH,
        AppPremiumPhone.bodyPadBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'DZEROTH PLUS',
            style: TextStyle(
              fontSize: AppPremiumPhone.eyebrowSize,
              fontWeight: FontWeight.w700,
              letterSpacing: AppPremiumPhone.eyebrowSpacing,
              color: AppPremiumPhone.accent,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Focus(
            autofocus: true,
            child: Semantics(
              header: true,
              child: const Text(
                'Write more.\nPublish articles.',
                key: PremiumDialog.titleKey,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontVariations: [
                    FontVariation('opsz', AppTypeTokens.opszDisplay),
                  ],
                  fontSize: AppPremiumPhone.titleSize,
                  height: AppPremiumPhone.titleHeight,
                  fontWeight: FontWeight.w800,
                  letterSpacing: AppPremiumPhone.titleSpacing,
                  color: AppPremiumPhone.ink,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppPremiumPhone.subtitleGap),
          Semantics(
            liveRegion: true,
            child: Text(
              view?.message ?? PremiumPhonePage.freeSummary,
              style: const TextStyle(
                fontSize: AppPremiumPhone.subtitleSize,
                color: AppPremiumPhone.muted,
              ),
            ),
          ),
          if (view?.lastCheck case final checked?)
            Semantics(liveRegion: true, child: Text(checked, style: grey)),
          if (view != null && view.busy) ...[
            const SizedBox(height: AppSpacing.sm),
            const LinearProgressIndicator(
              color: AppPremiumPhone.accent,
              backgroundColor: AppPremiumPhone.card,
            ),
          ],
          const SizedBox(height: AppPremiumPhone.cardTop),
          MergeSemantics(
            child: Container(
              padding: const EdgeInsets.all(AppPremiumPhone.cardPad),
              decoration: BoxDecoration(
                color: AppPremiumPhone.card,
                borderRadius: BorderRadius.circular(AppPremiumPhone.cardRadius),
                border: Border.all(
                  color: AppPremiumPhone.accent,
                  width: AppPremiumPhone.cardBorder,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: switch ((price, preview)) {
                            (final p?, _) => p,
                            (_, true) => formatRupees(
                              kPremiumPlans.single.pricePaise,
                            ),
                            _ => 'Plus',
                          },
                          style: const TextStyle(
                            fontFamily: AppFonts.display,
                            fontVariations: [
                              FontVariation('opsz', AppTypeTokens.opszDisplay),
                            ],
                            fontSize: AppPremiumPhone.priceSize,
                            fontWeight: FontWeight.w800,
                            color: AppPremiumPhone.ink,
                          ),
                        ),
                        TextSpan(
                          text: price != null || preview
                              ? ' / ${PremiumPlan.period}'
                              : '  Monthly subscription',
                          style: const TextStyle(
                            fontSize: AppPremiumPhone.periodSize,
                            color: AppPremiumPhone.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (preview)
                    Text(
                      'India launch price includes GST. Checkout is '
                      'currently unavailable.',
                      style: grey,
                    ),
                  const SizedBox(height: AppPremiumPhone.perksTop),
                  for (final (i, perk) in PremiumPhonePage.perks.indexed) ...[
                    if (i > 0) const SizedBox(height: AppPremiumPhone.perkGap),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const DzIcon(
                          DzIcons.check,
                          size: AppPremiumPhone.perkIcon,
                          color: AppPremiumPhone.accent,
                          strokeWidth: AppPremiumPhone.perkIconStroke,
                        ),
                        const SizedBox(width: AppPremiumPhone.perkGap),
                        Expanded(
                          child: Text(
                            perk,
                            style: const TextStyle(
                              fontSize: AppPremiumPhone.perkSize,
                              height: AppPremiumPhone.perkHeight,
                              color: AppPremiumPhone.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (offering != null) ...[
            const SizedBox(height: AppPremiumPhone.buttonTop),
            SizedBox(
              height: AppPremiumPhone.buttonHeight,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppPremiumPhone.accent,
                  foregroundColor: AppPremiumPhone.onAccent,
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    fontSize: AppPremiumPhone.buttonSize,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: () => cubit!.purchase(offering),
                child: const Text('Get Plus'),
              ),
            ),
          ],
          if (view != null)
            _Footer(cubit: cubit!, state: state!, view: view, grey: grey),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.cubit,
    required this.state,
    required this.view,
    required this.grey,
  });

  final SubscriptionCubit cubit;
  final SubscriptionState state;
  final SubscriptionView view;
  final TextStyle grey;

  @override
  Widget build(BuildContext context) {
    final busy = view.busy;
    final links = <Widget>[
      if (state.uid != null)
        _Link(
          view.hasStoreUi ? 'Restore purchases' : 'Recover subscription status',
          busy ? null : cubit.restore,
        ),
      if (state.phase == SubscriptionPhase.pending ||
          state.phase == SubscriptionPhase.verifying)
        _Link('Get help', () => launchHelpPage(context)),
      if (view.canBuy) ...[
        _Link('Terms', () => launchTerms(context)),
        _Link('Privacy Policy', () => launchPrivacyPolicy(context)),
      ],
      if (state.uid != null)
        _Link('Refresh status', busy ? null : cubit.refresh),
      if (view.hasStoreUi && view.tier != SubscriptionTier.free)
        _Link('Manage subscription', busy ? null : cubit.manageSubscription),
    ];
    final spaced = <Widget>[
      for (final (i, link) in links.indexed) ...[
        if (i > 0) Text('·', style: grey),
        link,
      ],
    ];
    final style = grey.copyWith(height: AppPremiumPhone.footerHeight);
    return Padding(
      padding: const EdgeInsets.only(top: AppPremiumPhone.footerTop),
      child: DefaultTextStyle.merge(
        style: style,
        textAlign: TextAlign.center,
        child: Column(
          children: [
            if (view.canBuy)
              const Text(
                'Renews monthly until canceled in your store account.',
              ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: spaced,
            ),
          ],
        ),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onPressed);

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: AppPremiumPhone.ink,
      disabledForegroundColor: AppPremiumPhone.muted,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      minimumSize: const Size(0, AppSpacing.minTapTarget),
      textStyle: const TextStyle(
        fontSize: AppPremiumPhone.footerSize,
        decoration: TextDecoration.underline,
      ),
    ),
    child: Text(label),
  );
}
