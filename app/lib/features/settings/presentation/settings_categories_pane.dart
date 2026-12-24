part of 'settings_screen.dart';

/// The empty detail pane of the master-detail layout (>= 1200dp, no page chosen
/// yet; on the tablet layout from 840dp, no category chosen). The tablet one
/// adds the settings icon above the line ([showIcon]).
class SettingsDetailPlaceholder extends StatelessWidget {
  const SettingsDetailPlaceholder({super.key, this.showIcon = false});

  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    const line = Text('Select a setting', textAlign: TextAlign.center);
    if (!showIcon) return const Center(child: line);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.settings_outlined,
                    size: AppSpacing.xxl,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                line,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The list pane of Settings on the tablet layout from 840dp (band B), built
/// by the shell beside the [SettingsScreen] detail: the categories, then
/// Sign out. [selected] (from the URL) is highlighted.
///
/// On the desktop the shell also passes [sidePages] (the shells the caller
/// has: Creator Studio, Calls, Advertise); they are listed after Scheduled
/// posts, as in the desktop mock, and open as detail pages of their own
/// routes. [selectedSidePage] is the path of the one open.
class SettingsCategoriesPane extends StatelessWidget {
  const SettingsCategoriesPane({
    super.key,
    this.selected,
    this.sidePages = const [],
    this.selectedSidePage,
  });

  final SettingsCategory? selected;
  final List<ShellEntry> sidePages;
  final String? selectedSidePage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppPageBar(title: 'Settings', showBack: false),
      body: _SettingsRowsScope(
        builder: (context, {required showProtect, required messaging}) {
          final rows = _rowsFor(
            context,
            showProtect: showProtect,
            messaging: messaging,
            // The detail's rows navigate; the list opens categories only.
            open: context.go,
          );
          return _CategoriesList(
            rows: rows,
            selected: selected,
            open: context.go,
            sidePages: settingsSidePagesOf(sidePages),
            selectedSidePage: selectedSidePage,
          );
        },
      ),
    );
  }
}

/// The detail pane of the desktop Settings (>= 1200dp), beside
/// the shell's [SettingsCategoriesPane]: the category of `/settings?c=<id>`
/// ([categoryId]), Your account when none is chosen (the desktop mock). A
/// row opens its page in this pane (`go`), as in tablet band B.
class SettingsDesktopDetail extends StatelessWidget {
  const SettingsDesktopDetail({super.key, this.categoryId});

  /// The `c` query parameter of `/settings`.
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    return _SettingsPage(
      category: settingsCategoryFromId(categoryId),
      split: true,
      fallback: SettingsCategory.account,
    );
  }
}

/// The categories, the placeholder or one category's page.
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({
    required this.category,
    required this.split,
    this.fallback,
  });

  final SettingsCategory? category;

  /// This page is the detail beside the categories pane.
  final bool split;

  /// The category shown when none is chosen (desktop: Your account); null
  /// shows the placeholder, or the list when nothing is beside this page.
  final SettingsCategory? fallback;

  @override
  Widget build(BuildContext context) {
    return _SettingsRowsScope(
      builder: (context, {required showProtect, required messaging}) {
        // Beside the pane a page replaces the detail; else it goes on top.
        void open(String location) =>
            split ? context.go(location) : context.push(location);
        final rows = _rowsFor(
          context,
          showProtect: showProtect,
          messaging: messaging,
          open: open,
        );
        final chosen = this.category;
        final category = chosen == null || !rows.shows(chosen)
            ? fallback
            : chosen;
        if (category == null || !rows.shows(category)) {
          if (split) return const SettingsDetailPlaceholder(showIcon: true);
          final onTablet = ShellGeometry.maybeOf(context)?.tablet ?? false;
          return Scaffold(
            appBar: AppPageBar(
              title: 'Settings',
              showBack: !onTablet,
              onBack: () => (ModalRoute.of(context)?.canPop ?? false)
                  ? unawaited(Navigator.of(context).maybePop())
                  : context.go(AppRouter.homePath),
            ),
            body: _readable(_SettingsHome(rows: rows, open: open)),
          );
        }
        return Scaffold(
          appBar: AppPageBar(
            title: category.label,
            showBack: !split,
            onBack: () => (ModalRoute.of(context)?.canPop ?? false)
                ? unawaited(Navigator.of(context).maybePop())
                : context.go(AppRouter.settingsPath),
          ),
          body: _readable(
            category == SettingsCategory.notifications
                // The push switches load and save themselves (F6).
                ? const NotificationSettingsBody()
                : ListView(
                    padding: EdgeInsets.only(
                      top: AppSpacing.md,
                      bottom:
                          AppSpacing.sm + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      if (category == SettingsCategory.account)
                        ?rows.signInMethodsReviewBanner,
                      for (final (title, groupRows) in rows.groupsOf(category))
                        SettingsGroup(title: title, rows: groupRows),
                    ],
                  ),
          ),
        );
      },
    );
  }

  /// The reading column: at most [_readableMax], centred, so a value stays
  /// near its title; the bar above spans the pane.
  static Widget _readable(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _readableMax),
      child: child,
    ),
  );

  static const double _readableMax = 640;
}

const _categoryIcons = {
  SettingsCategory.account: Icons.person_outline,
  SettingsCategory.privacy: Icons.shield_outlined,
  SettingsCategory.notifications: Icons.notifications_none,
  SettingsCategory.display: Icons.wb_sunny_outlined,
  SettingsCategory.about: Icons.info_outline,
};

/// Settings on phones and narrow tablets: the search, who is signed in, the
/// categories, the switches used most, then Sign out.
class _SettingsHome extends StatelessWidget {
  const _SettingsHome({required this.rows, required this.open});

  final _SettingsRows rows;
  final void Function(String location) open;

  @override
  Widget build(BuildContext context) => _SettingsSearch(
    rows: rows,
    open: open,
    results: (items) => SettingsGroup(rows: items),
    browse: [
      ?rows.signInMethodsReviewBanner,
      const _Me(),
      SettingsGroup(
        rows: [
          for (final category in rows.categories)
            _categoryRow(rows, category, open),
        ],
      ),
      if ([?rows.protect, ?rows.dataSaver] case final quick
          when quick.isNotEmpty)
        SettingsGroup(title: 'Quick settings', rows: quick),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
        child: _SignOut(stretch: true),
      ),
      const SizedBox(height: AppSpacing.smd),
      const Center(child: _Version()),
    ],
  );
}

SettingsRow _categoryRow(
  _SettingsRows rows,
  SettingsCategory category,
  void Function(String location) open,
) => SettingsRow(
  icon: _categoryIcons[category],
  title: category.label,
  subtitle: rows.summary(category),
  onTap: () => open(settingsCategoryLocation(category)),
);

/// The signed-in account: it opens the profile.
class _Me extends StatelessWidget {
  const _Me();

  @override
  Widget build(BuildContext context) {
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    if (profile == null || profile.handle.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final line = switch (_planName(context)) {
      final plan? => '@${profile.handle}, $plan plan',
      null => '@${profile.handle}',
    };
    final name = profile.displayName.isEmpty
        ? '@${profile.handle}'
        : profile.displayName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        container: true,
        button: true,
        label: '$name, $line. Your profile',
        excludeSemantics: true,
        onTap: () => _open(context, profile.handle),
        child: InkWell(
          onTap: () => _open(context, profile.handle),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              spacing: 14,
              children: [
                AppAvatar(url: profile.avatarUrl, name: name, radius: 28),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: theme.textTheme.titleMedium),
                      Text(
                        line,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: AppIconSize.lg,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _open(BuildContext context, String handle) =>
      context.push(AppRouter.profilePath(handle));
}

class _SignOut extends StatelessWidget {
  const _SignOut({this.stretch = false});

  final bool stretch;

  @override
  Widget build(BuildContext context) => AppPillButton(
    label: 'Sign out',
    icon: Icons.logout,
    variant: AppButtonVariant.outline,
    compact: !stretch,
    onPressed: () => unawaited(requestSignOut(context)),
  );
}

/// "Version 1.24"; nothing until it is known.
class _Version extends StatefulWidget {
  const _Version();

  @override
  State<_Version> createState() => _VersionState();
}

class _VersionState extends State<_Version> {
  late final _package = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => FutureBuilder<PackageInfo>(
    future: _package,
    builder: (context, snapshot) {
      final version = snapshot.data?.version ?? '';
      if (version.isEmpty) return const SizedBox.shrink();
      return Text(
        'Version $version',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
    },
  );
}

/// The list beside an open page: the categories with the open one tinted, the
/// desktop's [sidePages], and Sign out at the foot.
class _CategoriesList extends StatelessWidget {
  const _CategoriesList({
    required this.rows,
    required this.open,
    this.selected,
    this.sidePages = const [],
    this.selectedSidePage,
  });

  final _SettingsRows rows;
  final void Function(String location) open;
  final SettingsCategory? selected;

  /// The desktop's extra rows ([settingsSidePagesOf]).
  final List<ShellEntry> sidePages;
  final String? selectedSidePage;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: _SettingsSearch(
          rows: rows,
          open: open,
          sidePages: sidePages,
          results: (items) => Column(children: items),
          browse: [
            for (final category in rows.categories)
              SettingsPaneRow(
                icon: _categoryIcons[category]!,
                title: category.label,
                subtitle: rows.summary(category),
                selected: category == selected,
                onTap: () => open(settingsCategoryLocation(category)),
              ),
            for (final entry in sidePages)
              SettingsPaneRow(
                icon: entry.icon,
                title: entry.label,
                subtitle: _sidePageSummary(entry.kind),
                selected: entry.path == selectedSidePage,
                onTap: () => open(entry.path),
              ),
          ],
        ),
      ),
      Divider(height: 1, color: context.appColors.hairline),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: AppSpacing.xs,
          children: [_SignOut(), _Version()],
        ),
      ),
    ],
  );
}

/// One entry of the list beside an open page.
class SettingsPaneRow extends StatelessWidget {
  const SettingsPaneRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final radius = BorderRadius.circular(AppRadius.field);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
      child: Semantics(
        container: true,
        button: true,
        selected: selected ? true : null,
        label: '$title\n$subtitle',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: selected ? colors.tealTint : Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                spacing: 12,
                children: [
                  AppTileIcon(icon: icon, size: SettingsRow.tile),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Search settings" over [browse]. A search lists the categories, the
/// [sidePages] and the settings whose title matches; a setting opens the
/// category it is in.
class _SettingsSearch extends StatefulWidget {
  const _SettingsSearch({
    required this.rows,
    required this.open,
    required this.browse,
    required this.results,
    this.sidePages = const [],
  });

  final _SettingsRows rows;
  final void Function(String location) open;
  final List<Widget> browse;
  final Widget Function(List<Widget> items) results;
  final List<ShellEntry> sidePages;

  @override
  State<_SettingsSearch> createState() => _SettingsSearchState();
}

class _SettingsSearchState extends State<_SettingsSearch> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The title (and icon) a search matches a row by; null for a row without
  /// a known title.
  static (String, IconData?)? _titleOf(Widget row) => switch (row) {
    SettingsRow(:final title, :final icon) => (title, icon),
    SettingsChoiceRow(:final title, :final icon) => (title, icon),
    ProtectPostsRow() => (kProtectPostsTitle, null),
    ReadReceiptsRow() => (kReadReceiptsTitle, null),
    UnsentPostsRow() => (kUnsentPostsRowTitle, null),
    TelemetryConsentRow(:final kind) => (
      TelemetryConsentCopy.label(kind),
      null,
    ),
    ScheduledPostsRow() => (ScheduledPostsRow.title, null),
    _EncryptionRow() => (kEncryptionSettingsTitle, null),
    _ => null,
  };

  List<Widget> _found(String query) {
    final rows = widget.rows;
    bool matches(String title) => title.toLowerCase().contains(query);
    return [
      for (final category in rows.categories)
        if (matches(category.label)) _categoryRow(rows, category, widget.open),
      for (final entry in widget.sidePages)
        if (matches(entry.label))
          SettingsRow(
            icon: entry.icon,
            title: entry.label,
            onTap: () => widget.open(entry.path),
          ),
      for (final category in rows.categories)
        for (final row in rows.of(category))
          if (_titleOf(row) case (final title, final icon) when matches(title))
            SettingsRow(
              icon: icon ?? _categoryIcons[category],
              title: title,
              subtitle: category.label,
              onTap: () => widget.open(settingsCategoryLocation(category)),
            ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final found = query.isEmpty ? const <Widget>[] : _found(query);
    return ListView(
      primary: false,
      padding: EdgeInsets.only(
        bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: AppSearchBox(
            controller: _search,
            hint: 'Search settings',
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        if (query.isEmpty)
          ...widget.browse
        else if (found.isNotEmpty)
          widget.results(found)
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              'No settings match your search',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// The shells the desktop lists beside the categories, in the desktop mock's
/// order (Creator Studio, Calls, Advertise); Premium is a dialog, so it is
/// not one of them. Only the entries the caller has ([entries]).
List<ShellEntry> settingsSidePagesOf(List<ShellEntry> entries) => [
  for (final kind in const [ShellKind.creatorStudio])
    ...entries.where((e) => e.kind == kind),
];

String _sidePageSummary(ShellKind kind) => switch (kind) {
  ShellKind.creatorStudio => 'Your reach',
  _ => 'Coming soon',
};
