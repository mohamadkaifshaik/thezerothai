part of 'settings_screen.dart';

/// The empty detail pane of the master-detail layout (>= 1200dp, no page
/// chosen yet; on the tablet layout from 840dp, no category chosen). The
/// tablet one adds the settings icon above the line ([showIcon], tablet plan
/// section 3: "icon, one line").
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
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Settings'),
      ),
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

/// The detail pane of the desktop Settings (`ui_shell`, >= 1200dp), beside
/// the shell's [SettingsCategoriesPane]: the category of `/settings?c=<id>`
/// ([categoryId]), Your account when none is chosen (the desktop mock). A
/// row opens its page in this pane (`go`), as in tablet band B.
class SettingsDesktopDetail extends StatelessWidget {
  const SettingsDesktopDetail({super.key, this.categoryId});

  /// The `c` query parameter of `/settings`.
  final String? categoryId;

  @override
  Widget build(BuildContext context) {
    return _SettingsTabletPage(
      category: settingsCategoryFromId(categoryId),
      split: true,
      fallback: SettingsCategory.account,
    );
  }
}

/// Settings on the tablet layout: the categories list (band A), the
/// placeholder (band B) or one category's page.
class _SettingsTabletPage extends StatelessWidget {
  const _SettingsTabletPage({
    required this.category,
    required this.split,
    this.fallback,
  });

  final SettingsCategory? category;

  /// Band B: this page is the detail beside the categories pane.
  final bool split;

  /// The category shown when none is chosen (desktop: Your account, as the
  /// desktop mock); null shows the placeholder (band B) or the list (A).
  final SettingsCategory? fallback;

  @override
  Widget build(BuildContext context) {
    return _SettingsRowsScope(
      builder: (context, {required showProtect, required messaging}) {
        // Band B replaces the detail (`go`); band A pushes over the list.
        void open(String location) =>
            split ? context.go(location) : context.push(location);
        final rows = _rowsFor(
          context,
          showProtect: showProtect,
          messaging: messaging,
          open: open,
        );
        final chosen = this.category;
        final category = chosen == null || rows.of(chosen).isEmpty
            ? fallback
            : chosen;
        final categoryRows = category == null
            ? const <Widget>[]
            : rows.of(category);
        if (category == null || categoryRows.isEmpty) {
          if (split) return const SettingsDetailPlaceholder(showIcon: true);
          return Scaffold(
            appBar: AppBar(title: const Text('Settings')),
            body: _readable(_CategoriesList(rows: rows, open: open)),
          );
        }
        final body = category == SettingsCategory.notifications
            // The push switches load and save themselves (F6).
            ? const NotificationSettingsBody()
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  if (category == SettingsCategory.account &&
                      rows.signInMethodsReviewBanner != null)
                    rows.signInMethodsReviewBanner!,
                  for (final (title, groupRows) in rows.groupsOf(category))
                    if (groupRows.isNotEmpty)
                      SettingsGroup(
                        title: title,
                        rows: groupRows,
                        style: SettingsGroupStyle.phone,
                      ),
                ],
              );
        return Scaffold(
          backgroundColor: SettingsPhoneStyle.background(context),
          appBar: AppBar(
            // Band B: the categories are beside it, so no back arrow (even
            // with a page under it after a resize). Band A: back to the
            // list; with nothing to pop (a typed URL), up goes to it.
            automaticallyImplyLeading: !split,
            backgroundColor: SettingsPhoneStyle.background(context),
            leading: split
                ? null
                : settingsUpButton(context, AppRouter.settingsPath),
            title: Text(category.label),
          ),
          body: _readable(body),
        );
      },
    );
  }

  /// The reading column of the tablet layout: at most
  /// [AppSize.readableMax], centred; the bar above spans the pane.
  static Widget _readable(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSize.readableMax),
      child: child,
    ),
  );
}

/// The categories that have rows, in the design's order, with Scheduled
/// posts (a full-screen page, never a selection) between Display and About,
/// then Sign out on its own, always last.
///
/// Drawn as the tablet / desktop mocks' list: "Search settings" on top, then
/// the categories as flat rows (no card); the open category ([selected]) is
/// tinted with the selection bar at its end. A search lists the categories
/// and rows whose title matches; a row result opens its category.
class _CategoriesList extends StatefulWidget {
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

  static const _icons = {
    SettingsCategory.account: Icons.person_outline,
    SettingsCategory.privacy: Icons.shield_outlined,
    SettingsCategory.notifications: Icons.notifications_none,
    SettingsCategory.display: Icons.brightness_6_outlined,
    SettingsCategory.about: Icons.info_outline,
  };

  @override
  State<_CategoriesList> createState() => _CategoriesListState();
}

class _CategoriesListState extends State<_CategoriesList> {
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
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    final selected = widget.selected;
    final indicator = context.appColors.selectedIndicator;
    Widget markSelected(Widget row) => DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: BorderDirectional(
          end: BorderSide(
            color: indicator,
            width: AppSettingsLayout.selectedBarWidth,
          ),
        ),
      ),
      child: row,
    );
    Widget categoryRow(SettingsCategory category) {
      final row = SettingsRow(
        icon: _CategoriesList._icons[category]!,
        title: category.label,
        subtitle: rows.summary(category),
        selected: category == selected,
        onTap: () => widget.open(settingsCategoryLocation(category)),
      );
      return category == selected ? markSelected(row) : row;
    }

    Widget sidePageRow(ShellEntry entry) {
      final row = SettingsRow(
        icon: entry.icon,
        title: entry.label,
        subtitle: _sidePageSummary(entry.kind),
        selected: entry.path == widget.selectedSidePage,
        onTap: () => widget.open(entry.path),
      );
      return entry.path == widget.selectedSidePage ? markSelected(row) : row;
    }

    final visible = [
      for (final category in SettingsCategory.values)
        if (rows.of(category).isNotEmpty) category,
    ];
    final query = _query.trim().toLowerCase();
    final List<Widget> items;
    if (query.isEmpty) {
      items = [
        for (final category in visible)
          if (category != SettingsCategory.about) categoryRow(category),
        ?rows.scheduled,
        for (final entry in widget.sidePages) sidePageRow(entry),
        if (visible.contains(SettingsCategory.about))
          categoryRow(SettingsCategory.about),
      ];
    } else {
      bool matches(String title) => title.toLowerCase().contains(query);
      items = [
        for (final category in visible)
          if (matches(category.label)) categoryRow(category),
        if (rows.scheduled case final scheduled?
            when matches(ScheduledPostsRow.title))
          scheduled,
        for (final entry in widget.sidePages)
          if (matches(entry.label)) sidePageRow(entry),
        for (final category in visible)
          for (final row in rows.of(category))
            if (_titleOf(row) case (final title, final icon)
                when matches(title) && title != category.label)
              SettingsRow(
                icon: icon ?? _CategoriesList._icons[category]!,
                title: title,
                subtitle: category.label,
                onTap: () => widget.open(settingsCategoryLocation(category)),
              ),
      ];
    }
    return ListView(
      primary: false,
      padding: EdgeInsets.only(
        bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _SettingsSearchField(
          controller: _search,
          onChanged: (value) => setState(() => _query = value),
        ),
        // Flat rows (no card): the mocks' category list.
        SettingsGroupScope(
          style: SettingsGroupStyle.flat,
          child: Column(children: items),
        ),
        if (query.isNotEmpty && items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Text(
              'No settings match your search',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (query.isEmpty)
          SettingsGroup(rows: [rows.signOut], style: SettingsGroupStyle.flat),
      ],
    );
  }
}

/// The shells the desktop lists beside the categories, in the desktop mock's
/// order (Creator Studio, Calls, Advertise); Premium is a dialog, so it is
/// not one of them. Only the entries the caller has ([entries]).
List<ShellEntry> settingsSidePagesOf(List<ShellEntry> entries) => [
  for (final kind in const [
    ShellKind.creatorStudio,
    ShellKind.calls,
    ShellKind.advertise,
  ])
    ...entries.where((e) => e.kind == kind),
];

String _sidePageSummary(ShellKind kind) => switch (kind) {
  ShellKind.creatorStudio => 'Your reach',
  _ => 'Coming soon',
};

/// The "Search settings" pill of the tablet / desktop mocks (dz.css
/// `.search`): white, a hairline, fully rounded, a search icon.
class _SettingsSearchField extends StatelessWidget {
  const _SettingsSearchField({
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSettingsLayout.searchBottom,
      ),
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AppSettingsLayout.searchHeight,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSettingsLayout.searchPaddingH,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainer,
          border: Border.all(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search,
              size: AppIconSize.md,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppSettingsLayout.searchGap),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: 'Search settings',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
