part of 'settings_screen.dart';

/// The state every Settings layout's rows read: the device's unsent-posts
/// count and the protect switch's cubit, around a [builder] that is told
/// whether the protect row shows and the caller's Messages access. The flat
/// list, the categories and each category page all gate their rows here.
class _SettingsRowsScope extends StatelessWidget {
  const _SettingsRowsScope({required this.builder});

  final Widget Function(
    BuildContext context, {
    required bool showProtect,
    required MessagingAccess messaging,
  })
  builder;

  @override
  Widget build(BuildContext context) {
    // The message-privacy cubit (no RPC on creation) is above every row, so
    // the list, the categories and their summaries see the same values.
    return MessagePrivacyScope(
      child: StaffRoleScope(
        child: LocationSettingsScope(
          // The encrypted-messages row follows the vault's status (the access
          // rule reads it): no EncryptionDevice in the tree = no row, nothing
          // else changes.
          child: EncryptionAccessBuilder(
            builder: (context, _) => Builder(builder: _withDrafts),
          ),
        ),
      ),
    );
  }

  Widget _withDrafts(BuildContext context) => UnsentPostsScope(
    child: MessagingAccessBuilder(
      builder: (context, access) => _withProtect(context, access),
    ),
  );

  Widget _withProtect(BuildContext context, MessagingAccess access) {
    // The protect switch's cubit exists only when the row can show, so a
    // caller without the flag reads no IdentityRepository here.
    final isPrivate = context.select(
      (OnboardingBloc bloc) => bloc.state.profile?.isPrivate ?? false,
    );
    final candidate =
        isPrivate || isFeatureEnabled(context, kFeaturePrivateAccounts);
    if (!candidate) {
      return builder(context, showProtect: false, messaging: access);
    }
    return BlocProvider<ProtectPostsCubit>(
      create: (context) => ProtectPostsCubit(
        identityRepository: context.read<IdentityRepository>(),
        onProfileUpdated: (profile) => context.read<OnboardingBloc>().add(
          OnboardingProfileUpdated(profile),
        ),
      ),
      child: Builder(
        builder: (context) => builder(
          context,
          messaging: access,
          showProtect:
              isPrivate ||
              !context.select((ProtectPostsCubit c) => c.state.refused),
        ),
      ),
    );
  }
}

/// The Encrypted messages row. Its subtitle is the status line when there is
/// one, else (while the port says a removal waits for a re-sign-in) the
/// parked-removals line, so a waiting removal is visible outside its page. A
/// port with nothing parked, or none, adds nothing; refs are only counted.
class _EncryptionRow extends StatelessWidget {
  const _EncryptionRow({
    required this.statusLine,
    required this.port,
    required this.onTap,
  });

  final String? statusLine;
  final EncryptedMessaging? port;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final port = this.port;
    Widget row(String? subtitle) => SettingsRow(
      icon: DzIcons.lock,
      title: kEncryptionSettingsTitle,
      subtitle: subtitle,
      onTap: onTap,
    );
    if (port == null || statusLine != null) return row(statusLine);
    return ListenableBuilder(
      listenable: Listenable.merge([port.needsReauth, port.parkedRemovals]),
      builder: (context, _) {
        final count = port.parkedRemovals.value.length;
        return row(
          port.needsReauth.value && count > 0
              ? parkedRemovalsText(count)
              : null,
        );
      },
    );
  }
}

/// Every Settings row the caller may see, each null (or empty) when gated
/// off. One source for the flat groups and the tablet categories, so a row
/// can never show in one and not the other.
class _SettingsRows {
  const _SettingsRows({
    required this.messages,
    required this.email,
    required this.editProfile,
    required this.changeHandle,
    required this.signInMethods,
    required this.subscription,
    required this.signInMethodsReviewBanner,
    required this.scheduled,
    required this.appearance,
    required this.textSize,
    required this.dataUsage,
    required this.undoSend,
    required this.protect,
    required this.telemetry,
    required this.blockedAndMuted,
    required this.messageSettings,
    required this.encryption,
    required this.location,
    required this.readReceipts,
    required this.notifications,
    required this.export,
    required this.accountStatus,
    required this.moderation,
    required this.unsent,
    required this.communityRules,
    required this.privacyPolicy,
    required this.deleteAccount,
    required this.dataSaver,
    required this.help,
  });

  final Widget? messages;
  final Widget? email;
  final Widget? editProfile;
  final Widget? changeHandle;
  final Widget? signInMethods;

  /// Plus status, Restore purchases and Manage subscription, whatever the
  /// `shells` flag says, so a subscriber can always restore or cancel (Premium
  /// audit P1-3). Absent in a build without billing (no [SubscriptionCubit]),
  /// and while the page has nothing for the account: Free, never subscribed,
  /// and Plus is not on sale ([SubscriptionState.hasSubscriptionPage]).
  final Widget? subscription;
  final Widget? signInMethodsReviewBanner;
  final Widget? scheduled;

  /// The theme: System, Light or Dark (System follows the device).
  final Widget appearance;
  final Widget? textSize;
  final Widget? dataUsage;
  final Widget? undoSend;
  final Widget? protect;
  final List<Widget> telemetry;
  final Widget? blockedAndMuted;
  final Widget? messageSettings;

  /// Encrypted messages: only with encryption access `full` or `manage`.
  final Widget? encryption;
  final Widget? location;
  final Widget? readReceipts;
  final bool notifications;
  final Widget? export;

  /// Account status: the caller's moderation decisions and their appeal.
  /// Every signed-in account has it (no flag).
  final Widget accountStatus;

  /// The moderator console: staff only (GetStaffRole, a display hint).
  final Widget? moderation;
  final Widget? unsent;
  final Widget communityRules;
  final Widget privacyPolicy;
  final Widget? deleteAccount;

  /// Among the quick settings, also on the data usage page.
  final Widget? dataSaver;

  final Widget help;

  /// The categories that have rows, in the design's order.
  List<SettingsCategory> get categories => [
    for (final category in SettingsCategory.values)
      if (shows(category)) category,
  ];

  bool shows(SettingsCategory category) =>
      category == SettingsCategory.notifications
      ? notifications
      : of(category).isNotEmpty;

  /// Found by the search only: their pages open from New post.
  List<Widget> get searchOnly => [?scheduled, ?unsent];

  /// The rows of [category]'s page, in order.
  List<Widget> of(SettingsCategory category) => [
    for (final (_, rows) in groupsOf(category)) ...rows,
  ];

  /// [category]'s page as titled cards. A card whose rows are all gated off is
  /// not drawn.
  List<(String?, List<Widget>)> groupsOf(SettingsCategory category) => [
    for (final group in switch (category) {
      SettingsCategory.account => [
        ('Profile', [?editProfile, ?changeHandle]),
        ('Sign-in', [?signInMethods, ?email]),
        ('Plan and data', [?subscription, ?export]),
        // On its own at the end, away from everything else.
        (null, [?deleteAccount]),
      ],
      SettingsCategory.privacy => [
        ('Who sees you', [?protect, ?blockedAndMuted]),
        ('Messages', [?messageSettings, ?readReceipts, ?encryption, ?messages]),
        ('Your area', [?location]),
        ('This app', telemetry),
      ],
      // Its page is the push switches themselves (`NotificationSettingsBody`).
      SettingsCategory.notifications => const [],
      SettingsCategory.display => [
        ('Look', [appearance, ?textSize]),
        ('Data', [?dataUsage]),
        ('Posting', [?undoSend]),
      ],
      SettingsCategory.about => [
        ('Your account', [accountStatus, ?moderation]),
        ('Help and rules', [help, communityRules, privacyPolicy]),
      ],
    })
      if (group.$2.isNotEmpty) group,
  ];

  /// The categories list's subtitle for [category]: what its page holds,
  /// named only from the rows the caller sees (at most four).
  String summary(SettingsCategory category) {
    final parts = switch (category) {
      SettingsCategory.account => [
        if (editProfile != null) 'profile',
        if (changeHandle != null) 'handle',
        if (signInMethods != null || email != null) 'sign-in',
        if (export != null || deleteAccount != null) 'data',
      ],
      SettingsCategory.privacy => [
        if (blockedAndMuted != null) 'blocks',
        if (messageSettings != null || messages != null) 'messages',
        if (encryption != null) 'encryption',
        if (location != null) 'area',
        if (protect != null) 'who sees your posts',
        if (telemetry.isNotEmpty) 'usage data',
      ],
      SettingsCategory.notifications => ['push', 'previews', 'quiet hours'],
      SettingsCategory.display => [
        'theme',
        if (textSize != null) 'text size',
        if (dataUsage != null) 'data saver',
      ],
      SettingsCategory.about => ['account status', 'help', 'rules'],
    };
    final shown = parts.take(4).join(', ');
    if (shown.isEmpty) return shown;
    return shown[0].toUpperCase() + shown.substring(1);
  }
}

/// Builds the rows the caller may see. [open] navigates to a leaf page.
_SettingsRows _rowsFor(
  BuildContext context, {
  required bool showProtect,
  required MessagingAccess messaging,
  required void Function(String path) open,
}) {
  final user = context.select((AuthBloc bloc) => bloc.state.user);
  final handle = context.select(
    (OnboardingBloc bloc) => bloc.state.profile?.handle ?? '',
  );
  final themeMode = context.select((ThemeModeCubit cubit) => cubit.state);
  // Null without the cubit (no admin repository, nobody signed in).
  final staffRole = context.select<StaffRoleCubit?, StaffRole?>(
    (cubit) => cubit?.state,
  );
  final graphEnabled = isGraphEnabled(context);
  final profileEnabled = isFeatureEnabled(context, kFeatureProfileSnapshot);
  final lifecycleEnabled = isAccountLifecycleEnabled(context);
  final deleteEnabled = isAccountDeleteEnabled(context);
  final signInMethodsEnabled = isFeatureEnabled(context, kFeatureSignInMethods);
  final hasSubscriptionPage = context.select<SubscriptionCubit?, bool>(
    (cubit) => cubit?.state.hasSubscriptionPage ?? false,
  );
  final signInMethodsNeedReview = context.select(
    (OnboardingBloc bloc) => bloc.state.signInMethodsNeedReview,
  );
  // 0 without the cubit (no repository, nobody signed in).
  final unsentPosts = context.select<UnsentPostsCubit?, int>(
    (cubit) => cubit?.state ?? 0,
  );
  // The ROUTE needs only `posts` (a user dropped from the allowlist
  // may still list and cancel), but this ENTRY shows
  // only with both flags for now: the client cannot tell "globally off" from
  // "not in the allowlist" (both just leave `scheduled_posts` out of
  // `enabled_features`). Whether every posts user gets the row is a product
  // decision still open.
  final scheduledEnabled =
      isFeatureEnabled(context, kFeaturePosts) &&
      isFeatureEnabled(context, kFeatureScheduledPosts);
  // F3 / F9: the server's values (none known yet: no rows), the flags and
  // the undo rule decide (see `MessagePrivacyVisibility`).
  final privacy = MessagePrivacyVisibility.of(
    context,
    messagingOn: messaging == MessagingAccess.full,
  );
  final whoCanMessage = context.select<MessagePrivacyCubit?, WhoCanMessage?>(
    (cubit) => cubit?.state.confirmed?.whoCanMessage,
  );
  // Location: the full row while `location` is on; with it off only while an
  // area is stored (so it can always be cleared). No cubit = no row.
  final locationOn = isFeatureEnabled(context, kFeatureLocation);
  final locationState = context.select<LocationSettingsCubit?, AreaRef?>(
    (cubit) => cubit?.state.area,
  );
  final locationReady = context.select<LocationSettingsCubit?, bool>(
    (cubit) => cubit != null,
  );
  final textSize = context.select<TextSizeCubit?, AppTextSize?>(
    (cubit) => cubit?.state,
  );
  // Device level, no flag. Absent without the cubit (a test harness).
  final dataUsageReady = context.select<DataUsageCubit?, bool>(
    (cubit) => cubit != null,
  );
  final dataSaver = context.select<DataUsageCubit?, bool?>(
    (cubit) => cubit?.state.dataSaver,
  );
  // Known on the device; 0 when it is not.
  final linked = signInMethodsEnabled
      ? context.read<AuthRepository?>()?.linkedSignInProviders.length ?? 0
      : 0;
  final plan = _planName(context);
  // Undo send: device level, no flag; absent without the cubit.
  final undoSendOn = context.select<UndoSendCubit?, bool?>(
    (cubit) => cubit?.state,
  );

  // The bar / rail destination is the way into Messages. Read-only Messages
  // (off for this caller only, with a cached conversation) keeps a row
  // here: the destination is gone, so it is the only way in.
  final messagesEntry = messaging == MessagingAccess.readOnly;

  // Unsupported platforms show help only when the feature is enabled. The subtitle is the status card's title while
  // the status blocks messaging or the user has to act on the device (the
  // device limit, an unusable device record); no device call is made from
  // this list.
  // `of` is a snapshot read, correct here because the access scope above
  // rebuilds this list when the access changes.
  final encryptionAccess = EncryptionAccessBuilder.of(context);
  final encryptionStatusLine = context.select<EncryptionStatusCubit?, String?>(
    (cubit) => cubit != null && cubit.state.needsAttentionInSettings
        ? encryptionStatusTitle(cubit.state)
        : null,
  );
  final encryptionRow =
      encryptionAccess == EncryptionAccess.full ||
          encryptionAccess == EncryptionAccess.manage ||
          (encryptionAccess == EncryptionAccess.unsupported &&
              isFeatureEnabled(context, kFeatureE2eeDm))
      ? _EncryptionRow(
          statusLine: encryptionAccess == EncryptionAccess.unsupported
              ? kEncryptionSettingsUnavailableTitle
              : encryptionStatusLine,
          port: context.read<EncryptedMessaging?>(),
          onTap: () => open(AppRouter.encryptionSettingsPath),
        )
      : null;

  Widget external(DzIconData icon, String title, VoidCallback onTap) =>
      SettingsRow(
        icon: icon,
        title: title,
        trailing: DzIcon(
          DzIcons.open,
          size: AppIconSize.md,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      );

  return _SettingsRows(
    messages: messagesEntry
        ? SettingsRow(
            icon: DzIcons.mail,
            title: 'Messages',
            subtitle: 'Your inbox and message requests',
            onTap: () => context.push(AppRouter.messagesPath),
          )
        : null,
    email: user?.email != null
        ? SettingsRow(
            icon: DzIcons.mail,
            title: 'Email',
            // Masked on every layout: Settings is often on a shared screen.
            value: Text(_maskedEmail(user!.email!)),
          )
        : null,
    editProfile: profileEnabled
        ? SettingsRow(
            icon: DzIcons.person,
            title: 'Edit profile',
            subtitle: 'Name, photo, bio, links',
            onTap: () => open(AppRouter.editProfilePath),
          )
        : null,
    changeHandle: profileEnabled
        ? SettingsRow(
            icon: DzIcons.at,
            title: 'Change handle',
            value: handle.isEmpty ? null : Text('@$handle'),
            onTap: () => open(AppRouter.changeHandlePath),
          )
        : null,
    signInMethods: signInMethodsEnabled
        ? SettingsRow(
            icon: DzIcons.key,
            title: kSignInMethodsTitle,
            subtitle: signInMethodsNeedReview
                ? 'Review your sign-in methods'
                : null,
            value: linked == 0 ? null : Text('$linked linked'),
            onTap: () => open(AppRouter.signInMethodsPath),
          )
        : null,
    // The Subscriptions dialog: pushed with the in-app extra on every layout
    // (a `go` would carry none and land Home), so it opens with `shells` off.
    subscription: hasSubscriptionPage
        ? SettingsRow(
            icon: DzIcons.card,
            title: kSubscriptionRowTitle,
            subtitle: kSubscriptionRowSubtitle,
            value: plan == null ? null : Text(plan),
            onTap: () =>
                context.push(AppRouter.premiumPath, extra: kUpsellPushExtra),
          )
        : null,
    signInMethodsReviewBanner: signInMethodsEnabled && signInMethodsNeedReview
        ? SignInMethodsReviewBanner(
            onReview: () => open(AppRouter.signInMethodsPath),
          )
        : null,
    // A full-screen page over the shell, also in master-detail and in the
    // tablet list (never a detail page; the selection stays).
    scheduled: scheduledEnabled
        ? SettingsRow(
            icon: DzIcons.clock,
            title: 'Scheduled posts',
            onTap: () => context.push(AppRouter.scheduledPostsPath),
          )
        : null,
    // Applies at once; System follows the device's light or dark setting.
    appearance: SettingsChoiceRow<ThemeMode>(
      icon: DzIcons.sun,
      title: kAppearanceTitle,
      selected: themeMode,
      choices: const [
        SettingsChoice(ThemeMode.system, 'System'),
        SettingsChoice(ThemeMode.light, 'Light'),
        SettingsChoice(ThemeMode.dark, 'Dark'),
      ],
      onSelected: (mode) => context.read<ThemeModeCubit>().select(mode),
    ),
    help: external(
      DzIcons.help,
      'Help and feedback',
      () => unawaited(launchHelpPage(context)),
    ),
    // F7: device level, no flag. Absent without the cubit (a test harness).
    textSize: textSize == null
        ? null
        : SettingsChoiceRow<AppTextSize>(
            icon: DzIcons.text,
            title: 'Text size',
            selected: textSize,
            choices: [
              for (final size in AppTextSize.values)
                SettingsChoice(size, size.label),
            ],
            onSelected: (size) => context.read<TextSizeCubit>().select(size),
            // The device text is already at the cap: the choice changes
            // nothing visible, so say why (R4 review UX 10).
            note:
                AppTextSizeScope.systemScalerOf(context).scale(_capProbe) >=
                    kAppTextScaleCap * _capProbe
                ? 'Your device text size is already large.'
                : null,
          ),
    dataUsage: dataUsageReady
        ? SettingsRow(
            icon: DzIcons.gear,
            title: kDataUsageTitle,
            subtitle: kDataUsageRowSubtitle,
            onTap: () => open(AppRouter.dataUsagePath),
          )
        : null,
    undoSend: undoSendOn == null
        ? null
        : SettingsRow(
            icon: DzIcons.undo,
            title: kUndoSendTitle,
            subtitle: kUndoSendSubtitle,
            toggled: undoSendOn,
            onTap: () => context.read<UndoSendCubit>().set(!undoSendOn),
          ),
    protect: showProtect ? const ProtectPostsRow() : null,
    // Only on Android, only while the kind's flag is on.
    telemetry: [
      for (final kind in TelemetryKind.values)
        if (telemetryRowVisible(context, kind)) TelemetryConsentRow(kind: kind),
    ],
    blockedAndMuted: graphEnabled
        ? SettingsRow(
            icon: DzIcons.ban,
            title: 'Blocked and muted accounts',
            onTap: () => open(AppRouter.blockedAccountsPath),
          )
        : null,
    messageSettings: privacy.whoCanMessage || privacy.groupAdds
        ? SettingsRow(
            icon: DzIcons.mail,
            title: kMessageSettingsTitle,
            value: switch (whoCanMessage) {
              final who? when privacy.whoCanMessage => Text(who.label),
              _ => null,
            },
            onTap: () => open(AppRouter.messageSettingsPath),
          )
        : null,
    encryption: encryptionRow,
    location: locationReady && (locationOn || locationState != null)
        ? SettingsRow(
            icon: DzIcons.mapPin,
            title: kLocationSettingsTitle,
            value: Text(locationState?.name ?? kLocationNotSet),
            onTap: () => open(AppRouter.locationSettingsPath),
          )
        : null,
    readReceipts: privacy.readReceipts ? const ReadReceiptsRow() : null,
    notifications: notificationPrefsEnabled(context),
    export: lifecycleEnabled
        ? SettingsRow(
            icon: DzIcons.download,
            title: 'Download my data',
            onTap: () => open(AppRouter.exportDataPath),
          )
        : null,
    accountStatus: SettingsRow(
      icon: DzIcons.flag,
      title: kAccountStatusTitle,
      subtitle: kAccountStatusSubtitle,
      onTap: () => open(AppRouter.accountStatusPath),
    ),
    // Opens full screen (never a detail page): the console has its own
    // list and detail panes.
    moderation: StaffRoleCubit.isStaff(staffRole)
        ? SettingsRow(
            icon: DzIcons.shield,
            title: kModerationConsoleTitle,
            subtitle: 'Reports queue and appeals',
            onTap: () => context.push(AppRouter.moderationPath),
          )
        : null,
    // Whatever the `drafts` flag says, while rows are here.
    unsent: unsentPosts > 0 ? UnsentPostsRow(count: unsentPosts) : null,
    communityRules: external(
      DzIcons.list,
      'Community rules',
      () => launchCommunityRules(context),
    ),
    privacyPolicy: external(
      DzIcons.shield,
      'Privacy Policy',
      () => launchPrivacyPolicy(context),
    ),
    deleteAccount: deleteEnabled
        ? SettingsRow(
            icon: DzIcons.trash,
            title: 'Delete account',
            destructive: true,
            onTap: () => open(AppRouter.deleteAccountPath),
          )
        : null,
    dataSaver: dataSaver == null
        ? null
        : SettingsRow(
            icon: DzIcons.download,
            title: 'Data saver',
            subtitle: 'Smaller images, nothing loaded ahead',
            toggled: dataSaver,
            onTap: () =>
                context.read<DataUsageCubit>().setDataSaver(!dataSaver),
          ),
  );
}

/// The theme row's title.
const kAppearanceTitle = 'Appearance';

/// The Subscription row (see `_SettingsRows.subscription`).
const kSubscriptionRowTitle = 'Subscription';
const kSubscriptionRowSubtitle = 'Plus, restore purchases, manage or cancel';

String _maskedEmail(String email) {
  final separator = email.lastIndexOf('@');
  if (separator <= 0) return '•••••';
  final local = email.substring(0, separator).runes.toList();
  final first = String.fromCharCode(local.first);
  final last = local.length > 2 ? String.fromCharCode(local.last) : '';
  return '$first•••••$last${email.substring(separator)}';
}

/// The font size the Text size row checks the device scale at (body text).
const double _capProbe = 14;

/// "Free" or "Plus"; null while the plan is not known for certain, so nothing
/// is claimed.
String? _planName(BuildContext context) =>
    switch (context.select<SubscriptionCubit?, SubscriptionTier?>(
      (cubit) => cubit?.state.access?.effectiveTier(DateTime.now()),
    )) {
      SubscriptionTier.free => 'Free',
      SubscriptionTier.plus => 'Plus',
      SubscriptionTier.premium => 'Premium',
      SubscriptionTier.unknown || null => null,
    };
