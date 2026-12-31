import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/context_pane.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/widgets/shell/shell_side_column.dart'
    show ShellSideColumnLease;
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/inputs/app_choice_field.dart';
import '../../media/data/image/image_picker_service.dart';
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/image_processor.dart';
import '../../media/domain/media_feature_flag.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/communities_repository.dart';
import '../domain/communities_feature_flag.dart';
import '../domain/community_role.dart';
import '../domain/community_search.dart';
import '../domain/community_text_rules.dart';
import 'bloc/create_community_cubit.dart';
import 'widgets/community_about.dart';
import 'widgets/community_avatar_editor.dart';
import 'widgets/community_row.dart';
import 'widgets/community_rules_editor.dart';

/// `/communities/new`, and with [existing] the owner's
/// `/communities/:id/edit`: one form for both. The photo and the name come
/// first, the rules open on a page of their own, and beside the form stands
/// the row people will see in Communities.
///
/// - Create and Save are always there to tap: with something missing the form
///   says what, at the field.
/// - Limits are counted as the server counts them (`community_text_rules`);
///   a refusal of the server shows as its friendly text, with the form kept.
/// - Close and Back ask before they drop what was written.
/// - Create opens the new community's page. Save closes with the saved
///   community; a form with nothing changed just closes.
/// - Whether a community is private is chosen once: Edit states it.
class CreateCommunityScreen extends StatefulWidget {
  const CreateCommunityScreen({
    super.key,
    this.existing,
    this.existingRules = const [],
  });

  final pb.Community? existing;
  final List<pb.CommunityRule> existingRules;

  @override
  State<CreateCommunityScreen> createState() => _CreateCommunityScreenState();
}

class _CreateCommunityScreenState extends State<CreateCommunityScreen> {
  late final CreateCommunityCubit _cubit = _buildCubit();

  /// The photo needs `media` and its pieces.
  CreateCommunityCubit _buildCubit() {
    final media =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureMedia,
        ) ??
        false;
    final uploads = media ? context.read<MediaRepository?>() : null;
    return CreateCommunityCubit(
      repository: context.read<CommunitiesRepository>(),
      existing: widget.existing,
      existingRules: widget.existingRules,
      picker: media ? context.read<ImagePickerService?>() : null,
      processor: media ? context.read<ImageProcessor?>() : null,
      uploader: uploads == null
          ? null
          : MediaUploader(
              repository: uploads,
              onUnexpectedError: context.read<UnexpectedErrorReporter?>(),
            ),
    );
  }

  bool get _editing => widget.existing != null;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _description = TextEditingController(
    text: widget.existing?.description,
  );
  final _nameFocus = FocusNode();
  final _descriptionFocus = FocusNode();
  late List<pb.CommunityRule> _rules = widget.existingRules;

  /// UNSPECIFIED: none yet. One that is stored cannot be cleared.
  pb.CommunityCategory get _storedCategory =>
      widget.existing?.category ??
      pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED;
  late pb.CommunityCategory _category = _storedCategory;
  bool get _storedPrivate => widget.existing?.isPrivate ?? false;
  late bool _private = _storedPrivate;
  pb.CommunityPostApproval get _storedApproval => switch (widget.existing) {
    final existing? => effectivePostApproval(existing),
    null => pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF,
  };
  late pb.CommunityPostApproval _approval = _storedApproval;

  /// The action was tapped without a name: say so.
  bool _nameMissing = false;

  /// The community as the form has it, for the row beside it.
  late final _draft = ValueNotifier(_draftNow());
  final _sideColumn = ShellSideColumnLease();

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _description.addListener(_changed);
  }

  @override
  void dispose() {
    _sideColumn.dispose();
    _draft.dispose();
    _name.dispose();
    _description.dispose();
    _nameFocus.dispose();
    _descriptionFocus.dispose();
    unawaited(_cubit.close());
    super.dispose();
  }

  void _changed([VoidCallback? change]) {
    setState(() {
      change?.call();
      if (_name.text.trim().isNotEmpty) _nameMissing = false;
    });
    _draft.value = _draftNow();
  }

  ({pb.Community community, List<pb.CommunityRule> rules}) _draftNow() {
    final community = (widget.existing?.deepCopy() ?? pb.Community())
      ..name = _name.text.trim()
      ..category = _category
      ..visibility = _private
          ? pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE
          : pb.CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC
      // The row as other people see it, without the owner's badge.
      ..clearViewerRole();
    if (community.name.isEmpty) community.name = 'Your community';
    if (!_editing) community.memberCount += 1;
    return (community: community, rules: _rules);
  }

  Widget _side(BuildContext context) => ValueListenableBuilder(
    valueListenable: _draft,
    builder: (context, draft, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContextPaneCard(
          title: 'Preview',
          rows: 10,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BlocBuilder<CreateCommunityCubit, CreateCommunityState>(
                bloc: _cubit,
                builder: (context, state) => CommunityRow(
                  community: state.avatarRemoved
                      ? (draft.community.deepCopy()..clearAvatarThumbUrl())
                      : draft.community,
                  photo: state.avatarPreview,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  10,
                ),
                child: Text(
                  'This is how it looks in Communities and search.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (draft.rules.isNotEmpty)
          ContextPaneCard(
            title: 'Rules',
            rows: CommunityRuleRow.gap,
            actionLabel: 'Edit',
            onAction: _editRules,
            child: Column(
              children: [
                for (final (i, rule) in draft.rules.indexed)
                  CommunityRuleRow(
                    number: i + 1,
                    title: rule.title,
                    text: rule.text,
                  ),
              ],
            ),
          ),
      ],
    ),
  );

  Future<void> _chooseApproval(BuildContext row) async {
    final picked = await chooseAnswer(
      row,
      label: 'Approve posts first',
      values: [for (final (value, _) in _approvals) value],
      selected: _approval,
      text: _approvalLabel,
    );
    if (picked != null && mounted) _changed(() => _approval = picked);
  }

  Future<void> _editRules() async {
    final rules = await editCommunityRules(context, _rules);
    if (rules != null && mounted) _changed(() => _rules = rules);
  }

  /// Something here would be lost by leaving.
  bool _dirty(CreateCommunityState state) =>
      state.avatarChanged ||
      state.preparingAvatar ||
      _name.text.trim() != (widget.existing?.name ?? '').trim() ||
      _description.text.trim() != (widget.existing?.description ?? '').trim() ||
      _category != _storedCategory ||
      _private != _storedPrivate ||
      _approval != _storedApproval ||
      !sameCommunityRules(_rules, widget.existingRules);

  /// Close acts like Back: nothing written leaves at once, the rest asks
  /// first, and a save on its way is waited for.
  Future<void> _close() async {
    if (_cubit.state.busy) return;
    if (_dirty(_cubit.state)) {
      final discard = await showAppAlertConfirm(
        context,
        title: _editing ? 'Discard your changes?' : 'Discard this community?',
        message: _editing
            ? 'Your edits to this community will not be saved.'
            : 'What you entered will not be saved.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
        destructive: true,
      );
      if (!discard) return;
    }
    if (mounted) _leave();
  }

  /// Leaves the form: back to the page below with [saved] (null: nothing
  /// saved), or to the page above when it was opened by a link.
  void _leave([pb.Community? saved]) {
    final navigator = Navigator.of(context);
    if (navigator.canPop() || GoRouter.maybeOf(context) == null) {
      return navigator.pop(saved);
    }
    context.go(
      _editing
          ? AppRouter.communityPath(widget.existing!.communityId)
          : AppRouter.communitiesPath,
    );
  }

  void _submit() {
    if (communityNameIssue(_name.text) case final issue?) {
      setState(() => _nameMissing = issue == CommunityTextIssue.empty);
      return _nameFocus.requestFocus();
    }
    if (communityDescriptionIssue(_description.text) != null) {
      return _descriptionFocus.requestFocus();
    }
    unawaited(
      _cubit.create(
        name: _name.text.trim(),
        description: _description.text.trim(),
        rules: _rules,
        category: _category,
        private: _private,
        postApproval: _approval,
      ),
    );
  }

  void _saved(BuildContext context, CreateCommunityState state) {
    // The community is there; something added to it was not saved.
    if (state.error case final error?) showAppSnack(context, error);
    if (_editing) return _leave(state.created);
    context.pushReplacement(
      AppRouter.communityPath(state.created!.communityId),
    );
  }

  @override
  Widget build(BuildContext context) {
    _sideColumn.set(context, active: true, builder: _side);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: BlocConsumer<CreateCommunityCubit, CreateCommunityState>(
            bloc: _cubit,
            listenWhen: (a, b) => a.created != b.created && b.created != null,
            listener: _saved,
            builder: (context, state) {
              final busy = state.busy;
              final page = Column(
                children: [
                  AppBackHeader(
                    title: _editing ? 'Edit community' : 'New community',
                    namesRoute: true,
                    close: true,
                    onBack: busy ? null : _close,
                    actions: [
                      AppPillButton(
                        label: _editing ? 'Save' : 'Create',
                        compact: true,
                        busy: busy,
                        busySemanticsLabel: _editing
                            ? 'Saving community'
                            : 'Creating community',
                        onPressed: busy || state.preparingAvatar
                            ? null
                            : _submit,
                      ),
                    ],
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding:
                          const EdgeInsets.symmetric(vertical: AppSpacing.md) +
                          shellBottomInsets(context),
                      child: _form(context, state),
                    ),
                  ),
                ],
              );
              return PopScope(
                canPop: !busy && !_dirty(state),
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) unawaited(_close());
                },
                child: page,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _form(BuildContext context, CreateCommunityState state) {
    final theme = Theme.of(context);
    final busy = state.busy;
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (state.error case final error?)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        if (_cubit.canChangeAvatar)
          CommunityAvatarEditor(
            url: widget.existing?.avatarUrl ?? '',
            state: state,
            onPick: _cubit.pickAvatar,
            onRemove: _cubit.removeAvatar,
          ),
        AppTextField(
          label: 'Name',
          controller: _name,
          focusNode: _nameFocus,
          enabled: !busy,
          textInputAction: TextInputAction.next,
          error: _nameMissing
              ? 'Give your community a name.'
              : communityFieldError(
                  communityNameIssue(_name.text),
                  max: kCommunityNameMaxLength,
                ),
          limit: kCommunityNameMaxLength,
          remaining: kCommunityNameMaxLength - communityTextLength(_name.text),
        ),
        AppTextField(
          label: 'Description',
          controller: _description,
          focusNode: _descriptionFocus,
          enabled: !busy,
          minLines: 3,
          maxLines: 6,
          error: communityFieldError(
            communityDescriptionIssue(_description.text),
            max: kCommunityDescriptionMaxLength,
          ),
          limit: kCommunityDescriptionMaxLength,
          remaining:
              kCommunityDescriptionMaxLength -
              communityTextLength(_description.text),
        ),
        CommunityCategoryPicker(
          selected: _category,
          enabled: !busy,
          onChanged: (category) => _changed(() => _category = category),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: fields,
        ),
        SettingsGroup(
          rows: [
            if (_editing)
              SettingsRow(
                icon: DzIcons.lock,
                title: 'Private community',
                subtitle: "Set when it was created. This can't be changed.",
                value: AppStatusPill(
                  label: _private ? 'Private' : 'Public',
                  tone: AppStatusTone.neutral,
                ),
              )
            else
              SettingsRow(
                key: const ValueKey('community-private-switch'),
                icon: DzIcons.lock,
                title: 'Private community',
                subtitle:
                    'Only members see posts and members. You approve who '
                    "joins. This can't be changed later.",
                toggled: _private,
                onTap: busy ? null : () => _changed(() => _private = !_private),
              ),
            Builder(
              builder: (context) => SettingsRow(
                key: const ValueKey('community-post-approval'),
                icon: DzIcons.check,
                title: 'Approve posts first',
                subtitle: switch (_approval) {
                  pb
                      .CommunityPostApproval
                      .COMMUNITY_POST_APPROVAL_NEW_MEMBERS =>
                    'Posts from people who joined in the last 7 days wait '
                        'for you or a moderator.',
                  pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL =>
                    "Every member's new post waits for you or a moderator.",
                  _ => null,
                },
                onTap: busy ? null : () => _chooseApproval(context),
                trailing: _Answer(_approvalLabel(_approval)),
              ),
            ),
            SettingsRow(
              key: const ValueKey('community-rules'),
              icon: DzIcons.list,
              title: 'Rules',
              onTap: busy ? null : _editRules,
              trailing: _Answer(_rules.isEmpty ? 'Add' : '${_rules.length}'),
            ),
          ],
        ),
      ],
    );
  }
}

/// What a row has been answered, and that it opens.
class _Answer extends StatelessWidget {
  const _Answer(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
        DzIcon(DzIcons.chevronRight, size: AppIconSize.md, color: muted),
      ],
    );
  }
}

String _approvalLabel(pb.CommunityPostApproval approval) =>
    _approvals.firstWhere((a) => a.$1 == approval).$2;

/// Whose new posts wait for a moderator.
const _approvals = [
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF, 'Off'),
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS, 'New members'),
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL, 'Everyone'),
];

/// The category: one pill each, the picked one filled. Optional on a new
/// community; there is no pill for "none", as a stored one cannot be cleared.
class CommunityCategoryPicker extends StatelessWidget {
  const CommunityCategoryPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final pb.CommunityCategory selected;
  final ValueChanged<pb.CommunityCategory> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text('Category', style: appFieldLabelStyle(Theme.of(context))),
      ),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          for (final c in kCommunityCategoryChoices)
            AppFilterPill(
              key: ValueKey('category-${c.name}'),
              label: communityCategoryLabel(c)!,
              semanticsLabel: 'Category ${communityCategoryLabel(c)}',
              selected: c == selected,
              onPressed: enabled ? () => onChanged(c) : null,
            ),
        ],
      ),
    ],
  );
}
