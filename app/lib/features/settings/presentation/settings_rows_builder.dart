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
    required this.selected,
    required this.onTap,
  });

  final String? statusLine;
  final EncryptedMessaging? port;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final port = this.port;
    Widget row(String? subtitle) => SettingsRow(
      icon: Icons.lock_outline,
      title: kEncryptionSettingsTitle,
      subtitle: subtitle,
      selected: selected,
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
    required this.signOut,
    required this.plansOn,
    required this.help,
  });

  final Widget? messages;
  final Widget? email;
  final Widget? editProfile;
  final Widget? changeHandle;
  final Widget? signInMethods;

  /// Plus status, Restore purchases and Manage subscription: in every build
  /// that has billing (a [SubscriptionCubit]), whatever the `shells` flag says,
  /// so a subscriber can always restore or cancel (Premium audit P1-3).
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
  final Widget? notifications;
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
  final SettingsRow signOut;

  /// Help & feedback: on every layout (phones under About & support, the
  /// About category, and the flat list's Data group).
  final Widget help;

  /// `beacons` is on: the Notifications summary names Plans.
  final bool plansOn;

  /// The rows of [category]'s page, in order.
  List<Widget> of(SettingsCategory category) => switch (category) {
    SettingsCategory.account => [
      ?email,
      ?editProfile,
      ?changeHandle,
      ?signInMethods,
      ?subscription,
      ?export,
      ?unsent,
      ?deleteAccount,
    ],
    SettingsCategory.privacy => [
      ?protect,
      ?blockedAndMuted,
      ?messageSettings,
      ?encryption,
      ?location,
      ?readReceipts,
      ...telemetry,
      ?messages,
    ],
    // Only decides whether the category shows: its page is the push
    // switches themselves (`NotificationSettingsBody`).
    SettingsCategory.notifications => [?notifications],
    SettingsCategory.display => [appearance, ?textSize, ?dataUsage, ?undoSend],
    SettingsCategory.about => [
      help,
      communityRules,
      accountStatus,
      ?moderation,
      privacyPolicy,
    ],
  };

  /// [category]'s page as labelled boxes (the tablet / desktop mocks' "Your
  /// account": Profile, then Data). The same rows as [of], in the mocks'
  /// order.
  List<(String?, List<Widget>)> groupsOf(SettingsCategory category) =>
      switch (category) {
        SettingsCategory.account => [
          ('Profile', [?editProfile, ?changeHandle, ?email, ?signInMethods]),
          if (subscription case final row?) ('Subscription', [row]),
          ('Data', [?export, ?unsent, ?deleteAccount]),
        ],
        _ => [(category.label, of(category))],
      };

  /// Settings landing groups. On phones, rows are grouped by intent with
  /// session actions below the cards; non-phone flat layouts keep the legacy
  /// grouping until tablet/desktop reordering is planned.
  List<(String?, List<Widget>)> landingGroups({required bool phone}) {
    if (phone) {
      return [
        (
          'Your account',
          [?editProfile, ?changeHandle, ?email, ?signInMethods, ?subscription],
        ),
        (
          'Privacy & safety',
          [
            ?protect,
            ?blockedAndMuted,
            ?messageSettings,
            ?readReceipts,
            ?encryption,
            ?messages,
            ?location,
            ...telemetry,
          ],
        ),
        ('Posting & content', [?scheduled, ?undoSend]),
        ('Preferences', [?notifications, appearance, ?textSize, ?dataUsage]),
        ('Data', [?export, ?unsent, ?deleteAccount]),
        (
          'About & support',
          [help, communityRules, accountStatus, ?moderation, privacyPolicy],
        ),
      ];
    }
    return [
      (
        'Your account',
        [?editProfile, ?changeHandle, ?email, ?signInMethods, ?subscription],
      ),
      (
        'Privacy & safety',
        [
          ?blockedAndMuted,
          ?messageSettings,
          ?encryption,
          ?location,
          ?readReceipts,
          ?protect,
          ...telemetry,
          ?messages,
        ],
      ),
      (
        'App',
        [
          appearance,
          ?textSize,
          ?dataUsage,
          ?undoSend,
          ?notifications,
          ?scheduled,
        ],
      ),
      (
        'Data',
        [
          ?export,
          ?unsent,
          help,
          privacyPolicy,
          communityRules,
          accountStatus,
          ?moderation,
          ?deleteAccount,
        ],
      ),
      ('Session', [signOut]),
    ];
  }

  /// The categories list's subtitle for [category]: what its page holds,
  /// named only from the rows the caller sees (at most three).
  String summary(SettingsCategory category) {
    final parts = switch (category) {
      SettingsCategory.account => [
        if (editProfile != null) 'edit profile',
        if (changeHandle != null) 'handle',
        if (email != null) 'email',
        if (signInMethods != null) 'sign-in methods',
        if (subscription != null) 'subscription',
        if (export != null || unsent != null || deleteAccount != null)
          'your data',
      ],
      SettingsCategory.privacy => [
        if (blockedAndMuted != null) 'blocked and muted accounts',
        if (messageSettings != null || messages != null) 'messages',
        if (encryption != null) 'encrypted messages',
        if (protect != null) 'protect your posts',
        if (location != null) 'location',
        if (readReceipts != null) 'read receipts',
        if (telemetry.isNotEmpty) 'usage data',
      ],
      SettingsCategory.notifications => [
        if (plansOn) 'plans',
        'mentions',
        'followers',
      ],
      SettingsCategory.display => [
        'appearance',
        if (textSize != null) 'text size',
        if (dataUsage != null) 'data usage',
        if (undoSend != null) 'undo send',
      ],
      SettingsCategory.about => ['Help', 'Privacy Policy', 'Community rules'],
    };
    final shown = parts.take(3).join(', ');
    if (shown.isEmpty) return shown;
    return shown[0].toUpperCase() + shown.substring(1);
  }
}

/// Builds the rows the caller may see. [open] navigates to a leaf page;
/// [selected] marks the row of the open page (the desktop master-detail).
_SettingsRows _rowsFor(
  BuildContext context, {
  required bool showProtect,
  required MessagingAccess messaging,
  required void Function(String path) open,
  bool Function(String path)? selected,
  bool phone = false,
}) {
  bool isSelected(String path) => selected?.call(path) ?? false;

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
  // Billing is configured in this build (Premium audit P1-3).
  final billingConfigured = context.select<SubscriptionCubit?, bool>(
    (cubit) => cubit != null,
  );
  final signInMethodsNeedReview = context.select(
    (OnboardingBloc bloc) => bloc.state.signInMethodsNeedReview,
  );
  final plansOn = isFeatureEnabled(context, kFeatureBeacons);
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
          selected: isSelected(AppRouter.encryptionSettingsPath),
          onTap: () => open(AppRouter.encryptionSettingsPath),
        )
      : null;

  Widget external(IconData icon, String title, VoidCallback onTap) =>
      SettingsRow(
        icon: icon,
        title: title,
        trailing: Icon(
          Icons.open_in_new,
          size: AppIconSize.md,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        onTap: onTap,
      );

  return _SettingsRows(
    messages: messagesEntry
        ? SettingsRow(
            icon: Icons.mail_outline,
            title: 'Messages',
            subtitle: 'Your inbox and message requests',
            onTap: () => context.push(AppRouter.messagesPath),
          )
        : null,
    email: user?.email != null
        ? SettingsRow(
            icon: Icons.email_outlined,
            title: 'Email',
            // Masked on every layout: Settings is often on a shared screen.
            subtitle: _maskedEmail(user!.email!),
          )
        : null,
    editProfile: profileEnabled
        ? SettingsRow(
            icon: Icons.person_outline,
            title: 'Edit profile',
            selected: isSelected(AppRouter.editProfilePath),
            onTap: () => open(AppRouter.editProfilePath),
          )
        : null,
    changeHandle: profileEnabled
        ? SettingsRow(
            icon: Icons.alternate_email,
            title: 'Change handle',
            subtitle: handle.isEmpty ? null : '@$handle',
            selected: isSelected(AppRouter.changeHandlePath),
            onTap: () => open(AppRouter.changeHandlePath),
          )
        : null,
    signInMethods: signInMethodsEnabled
        ? SettingsRow(
            icon: Icons.key_outlined,
            title: kSignInMethodsTitle,
            subtitle: signInMethodsNeedReview
                ? 'Review your sign-in methods'
                : null,
            selected: isSelected(AppRouter.signInMethodsPath),
            onTap: () => open(AppRouter.signInMethodsPath),
          )
        : null,
    // The Subscriptions dialog: pushed with the in-app extra on every layout
    // (a `go` would carry none and land Home), so it opens with `shells` off.
    subscription: billingConfigured
        ? SettingsRow(
            icon: Icons.workspace_premium_outlined,
            title: kSubscriptionRowTitle,
            subtitle: kSubscriptionRowSubtitle,
            onTap: () => context.push(
              AppRouter.premiumPath,
              extra: kUpsellPushExtra,
            ),
          )
        : null,
    signInMethodsReviewBanner: signInMethodsEnabled && signInMethodsNeedReview
        ? SignInMethodsReviewBanner(
            onReview: () => open(AppRouter.signInMethodsPath),
          )
        : null,
    // A full-screen page over the shell, also in master-detail and in the
    // tablet list (never a detail page; the selection stays).
    scheduled: scheduledEnabled ? const ScheduledPostsRow() : null,
    // Applies at once; System follows the device's light or dark setting.
    appearance: SettingsChoiceRow<ThemeMode>(
      icon: Icons.dark_mode_outlined,
      title: kAppearanceTitle,
      selected: themeMode,
      choices: const [
        SettingsChoice(ThemeMode.system, 'System'),
        SettingsChoice(ThemeMode.light, 'Light'),
        SettingsChoice(ThemeMode.dark, 'Dark'),
      ],
      onSelected: (mode) => context.read<ThemeModeCubit>().select(mode),
    ),
    // Phones keep the mock's plain row; elsewhere it is an external link
    // like its About neighbours.
    help: phone
        ? SettingsRow(
            icon: Icons.help_outline,
            title: 'Help & feedback',
            onTap: () => unawaited(launchHelpPage(context)),
          )
        : external(
            Icons.help_outline,
            'Help & feedback',
            () => unawaited(launchHelpPage(context)),
          ),
    // F7: device level, no flag. Absent without the cubit (a test harness).
    textSize: textSize == null
        ? null
        : SettingsChoiceRow<AppTextSize>(
            icon: Icons.format_size,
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
            icon: Icons.data_usage_outlined,
            title: kDataUsageTitle,
            subtitle: kDataUsageRowSubtitle,
            selected: isSelected(AppRouter.dataUsagePath),
            onTap: () => open(AppRouter.dataUsagePath),
          )
        : null,
    undoSend: undoSendOn == null
        ? null
        : SettingsRow(
            icon: Icons.undo,
            title: kUndoSendTitle,
            subtitle: kUndoSendSubtitle,
            subtitleMaxLines: 3,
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
            icon: Icons.block_outlined,
            title: 'Blocked & Muted Accounts',
            selected:
                isSelected(AppRouter.blockedAccountsPath) ||
                isSelected(AppRouter.mutedAccountsPath),
            onTap: () => open(AppRouter.blockedAccountsPath),
          )
        : null,
    messageSettings: privacy.whoCanMessage
        ? SettingsRow(
            icon: Icons.forum_outlined,
            title: kMessageSettingsTitle,
            subtitle: whoCanMessage?.label,
            selected: isSelected(AppRouter.messageSettingsPath),
            onTap: () => open(AppRouter.messageSettingsPath),
          )
        : null,
    encryption: encryptionRow,
    location: locationReady && (locationOn || locationState != null)
        ? SettingsRow(
            icon: Icons.place_outlined,
            title: kLocationSettingsTitle,
            subtitle: locationState?.label ?? kLocationNotSet,
            selected: isSelected(AppRouter.locationSettingsPath),
            onTap: () => open(AppRouter.locationSettingsPath),
          )
        : null,
    readReceipts: privacy.readReceipts ? const ReadReceiptsRow() : null,
    notifications: notificationPrefsEnabled(context)
        ? SettingsRow(
            icon: Icons.notifications_none,
            title: phone ? 'Push notifications' : kNotificationSettingsRowTitle,
            subtitle: plansOn
                ? 'Plans, mentions, followers'
                : 'Mentions, followers',
            selected: isSelected(AppRouter.notificationSettingsPath),
            onTap: () => open(AppRouter.notificationSettingsPath),
          )
        : null,
    export: lifecycleEnabled
        ? SettingsRow(
            icon: Icons.download_outlined,
            title: 'Download my data',
            selected: isSelected(AppRouter.exportDataPath),
            onTap: () => open(AppRouter.exportDataPath),
          )
        : null,
    accountStatus: SettingsRow(
      icon: Icons.gpp_maybe_outlined,
      title: kAccountStatusTitle,
      subtitle: kAccountStatusSubtitle,
      selected: isSelected(AppRouter.accountStatusPath),
      onTap: () => open(AppRouter.accountStatusPath),
    ),
    // Opens full screen (never a detail page): the console has its own
    // list and detail panes.
    moderation: StaffRoleCubit.isStaff(staffRole)
        ? SettingsRow(
            icon: Icons.shield_outlined,
            title: kModerationConsoleTitle,
            subtitle: 'Reports queue and appeals',
            onTap: () => context.push(AppRouter.moderationPath),
          )
        : null,
    // Whatever the `drafts` flag says, while rows are here.
    unsent: unsentPosts > 0 ? UnsentPostsRow(count: unsentPosts) : null,
    communityRules: external(
      Icons.rule_outlined,
      'Community rules',
      () => launchCommunityRules(context),
    ),
    privacyPolicy: external(
      Icons.privacy_tip_outlined,
      'Privacy Policy',
      () => launchPrivacyPolicy(context),
    ),
    deleteAccount: deleteEnabled
        ? SettingsRow(
            icon: Icons.delete_forever_outlined,
            title: 'Delete account',
            destructive: true,
            selected: isSelected(AppRouter.deleteAccountPath),
            onTap: () => open(AppRouter.deleteAccountPath),
          )
        : null,
    signOut: SettingsRow(
      icon: Icons.logout,
      title: 'Sign out',
      showChevron: false,
      onTap: () => unawaited(requestSignOut(context)),
    ),
    plansOn: plansOn,
  );
}

/// The theme row's title.
const kAppearanceTitle = 'Appearance';

/// The Subscription row (builds with billing only).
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
