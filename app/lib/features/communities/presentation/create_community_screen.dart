import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../core/widgets/shell/shell_side_column.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../shared/widgets/primitives/inputs/app_form_header.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../media/data/image/image_picker_service.dart';
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/image_processor.dart';
import '../../media/domain/media_feature_flag.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../data/communities_repository.dart';
import '../domain/communities_feature_flag.dart';
import '../domain/community_search.dart';
import '../domain/community_text_rules.dart';
import 'widgets/communities_phone.dart';
import 'bloc/create_community_cubit.dart';
import 'widgets/community_avatar_editor.dart';
import 'widgets/community_preview.dart';

/// `/communities/new`: name, description and a rules editor (up to
/// [kMaxCommunityRules], each a title and a text), and Create.
///
/// - 1 `CreateCommunity` per submit, one idempotency key per action (reused on
///   a retry, renewed when the payload changes).
/// - Limits are counted in code points after trim and NFC, as the server does
///   (`community_text_rules.dart`); the server stays authoritative and a
///   refusal (not a creator, the owned cap, validation) shows inline as its
///   friendly text with the form kept for a retry.
/// - On success it opens the new community's page.
/// - The route needs the `communities` flag. The entry on `/communities` is
///   shown only with the server's `can_create`; a direct visit by someone who
///   is not a creator gets the server's FORBIDDEN text on Create.
///
/// With [existing] it is the Edit community form (opened from the page's
/// owner menu): the same fields prefilled, "Save" instead of "Create", one
/// `UpdateCommunity` of the changed fields, and it pops with the saved
/// community instead of opening a page.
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

class _RuleFields {
  _RuleFields(this.id);

  /// Stable across reorders and removals (the row key).
  final int id;
  final title = TextEditingController();
  final text = TextEditingController();

  void dispose() {
    title.dispose();
    text.dispose();
  }
}

class _CreateCommunityScreenState extends State<CreateCommunityScreen> {
  late final CreateCommunityCubit _cubit = _buildCubit();

  /// The avatar control needs FEATURE_MEDIA and the media pieces; editing only
  /// (a new community gets its avatar from Edit).
  CreateCommunityCubit _buildCubit() {
    final media =
        widget.existing != null &&
        (_tryRead<OnboardingBloc>(context)?.state.enabledFeatures
                .contains(kFeatureMedia) ??
            false);
    final mediaRepository = media ? _tryRead<MediaRepository>(context) : null;
    return CreateCommunityCubit(
      repository: context.read<CommunitiesRepository>(),
      existing: widget.existing,
      existingRules: widget.existingRules,
      picker: media ? _tryRead<ImagePickerService>(context) : null,
      processor: media ? _tryRead<ImageProcessor>(context) : null,
      uploader: mediaRepository == null
          ? null
          : MediaUploader(
              repository: mediaRepository,
              onUnexpectedError: _tryRead<UnexpectedErrorReporter>(context),
            ),
    );
  }

  bool get _editing => widget.existing != null;
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  final List<_RuleFields> _rules = [];

  /// The picked category (UNSPECIFIED: none yet; it cannot be cleared once
  /// stored).
  late pb.CommunityCategory _category =
      widget.existing?.category ??
      pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED;
  var _nextRuleId = 0;

  /// The form as typed, for the Preview dialog. Follows every field, rules
  /// added and removed.
  final _draft = ValueNotifier(const CommunityDraft());

  @override
  void initState() {
    super.initState();
    for (final r in widget.existingRules) {
      final fields = _RuleFields(_nextRuleId++);
      fields.title.text = r.title;
      fields.text.text = r.text;
      fields.title.addListener(_changed);
      fields.text.addListener(_changed);
      _rules.add(fields);
    }
    _name.addListener(_changed);
    _description.addListener(_changed);
    _syncDraft();
  }

  @override
  void dispose() {
    _sideColumn.dispose();
    _draft.dispose();
    _name.dispose();
    _description.dispose();
    for (final r in _rules) {
      r.dispose();
    }
    _cubit.close();
    super.dispose();
  }

  static const _previewTitle = kCommunityPreviewTitle;

  void _changed() {
    _syncDraft();
    setState(() {});
  }

  void _syncDraft() => _draft.value = CommunityDraft(
    name: _name.text.trim(),
    description: _description.text.trim(),
    rules: [
      for (final r in _rules)
        CommunityDraftRule(
          title: r.title.text.trim(),
          text: r.text.text.trim(),
        ),
    ],
  );

  /// The Preview header action (tablet and desktop; the desktop mock's side
  /// card): a D 560 dialog on the content area that follows the form.
  void _openPreview() => showAppDialog<void>(
    context: context,
    maxWidth: AppSize.dialogMax,
    builder: (dialogContext) => AppDialog(
      title: _previewTitle,
      body: ValueListenableBuilder<CommunityDraft>(
        valueListenable: _draft,
        // The dialog pads its title and body already: the preview's lines
        // start where the title does.
        builder: (context, draft, _) =>
            CommunityPreview(draft: draft, inset: 0),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  final _sideColumn = ShellSideColumnLease();

  /// The desktop side column's preview card, over the form as typed.
  Widget _sidePreview(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text(
            _previewTitle.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: context.appColors.accentText,
              letterSpacing: 1.2,
            ),
          ),
        ),
        AppSurface(
          margin: const EdgeInsets.only(bottom: AppSpacing.md),
          padding: EdgeInsets.zero,
          child: ValueListenableBuilder<CommunityDraft>(
            valueListenable: _draft,
            builder: (context, draft, _) => CommunityPreview(draft: draft),
          ),
        ),
      ],
    );
  }

  /// Leaves the Edit form: back to the page below with [saved] (null on
  /// cancel), or to the community page when the form was opened by a link.
  void _leaveEdit([pb.Community? saved]) {
    final navigator = Navigator.of(context);
    if (!navigator.canPop() && GoRouter.maybeOf(context) != null) {
      context.go(AppRouter.communityPath(widget.existing!.communityId));
    } else {
      navigator.pop(saved);
    }
  }

  void _cancel() {
    if (_editing) {
      _leaveEdit();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.communitiesPath);
    }
  }

  void _addRule() {
    if (_rules.length >= kMaxCommunityRules) return;
    final rule = _RuleFields(_nextRuleId++);
    rule.title.addListener(_changed);
    rule.text.addListener(_changed);
    setState(() => _rules.add(rule));
  }

  void _removeRule(_RuleFields rule) {
    setState(() => _rules.remove(rule));
    rule.dispose();
    _syncDraft();
  }

  bool get _canCreate {
    if (communityNameIssue(_name.text) != null) return false;
    if (communityDescriptionIssue(_description.text) != null) return false;
    for (final r in _rules) {
      if (communityRuleTitleIssue(r.title.text) != null) return false;
      if (communityRuleTextIssue(r.text.text) != null) return false;
    }
    // As the Lists editor: Save waits for a difference from what is stored.
    return !_editing || _differsFromExisting;
  }

  bool get _differsFromExisting {
    final before = widget.existing!;
    final old = widget.existingRules;
    if (_cubit.state.avatarChanged ||
        _name.text.trim() != before.name ||
        _description.text.trim() != before.description ||
        _category != before.category ||
        _approval != effectivePostApproval(before) ||
        _rules.length != old.length) {
      return true;
    }
    for (var i = 0; i < old.length; i++) {
      if (_rules[i].title.text.trim() != old[i].title ||
          _rules[i].text.text.trim() != old[i].text) {
        return true;
      }
    }
    return false;
  }

  void _create() => _cubit.create(
    name: _name.text.trim(),
    description: _description.text.trim(),
    rules: [
      for (final r in _rules)
        pb.CommunityRule(title: r.title.text.trim(), text: r.text.text.trim()),
    ],
    category: _category,
    private: _private,
    postApproval: _editing
        ? _approval
        : pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_UNSPECIFIED,
  );

  /// Edit only: which new posts wait for a moderator.
  late pb.CommunityPostApproval _approval = widget.existing == null
      ? pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF
      : effectivePostApproval(widget.existing!);

  /// Create only: a private community (fixed once created).
  bool _private = false;

  void _pickCategory(pb.CommunityCategory category) =>
      setState(() => _category = category);

  Widget _addRuleButton(bool busy, {bool compact = false}) => AppPillButton(
    label: _rules.length >= kMaxCommunityRules
        ? 'Most rules added ($kMaxCommunityRules)'
        : 'Add a rule',
    variant: AppButtonVariant.outline,
    compact: compact,
    onPressed: busy || _rules.length >= kMaxCommunityRules ? null : _addRule,
  );

  Widget _counted(TextEditingController c, int max, Widget field) =>
      communityCounted(c, max, field);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    // Inside the desktop shell the preview is the side column's (the
    // CreateCommunity mock), live over the form; elsewhere it is the
    // header's Preview dialog.
    final beside = shellSideColumnBeside(context);
    _sideColumn.set(context, active: beside, builder: _sidePreview);
    return Scaffold(
      body: SafeArea(
        // The floating bar overlays the page: the form scrolls behind it and
        // its content ends with the bar's inset.
        bottom: false,
        child: AppMainColumn(
          child: BlocConsumer<CreateCommunityCubit, CreateCommunityState>(
            bloc: _cubit,
            listenWhen: (a, b) => a.created != b.created && b.created != null,
            listener: (context, state) => _editing
                ? _leaveEdit(state.created)
                : context.pushReplacement(
                    AppRouter.communityPath(state.created!.communityId),
                  ),
            builder: (context, state) {
              final busy = state.busy;
              return Column(
                children: [
                  AppFormHeader(
                    title: _editing ? 'Edit community' : 'Create a community',
                    actionLabel: _editing ? 'Save' : 'Create',
                    busy: busy,
                    busySemanticsLabel: _editing
                        ? 'Saving community'
                        : 'Creating community',
                    onCancel: _cancel,
                    onAction: _canCreate && !busy && !state.preparingAvatar
                        ? _create
                        : null,
                    secondaryLabel: wide && !beside ? _previewTitle : null,
                    onSecondary: wide && !beside ? _openPreview : null,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      // dz: 16 dp above and below, 20 dp each side.
                      padding:
                          const EdgeInsets.symmetric(
                            horizontal: _kFormInset,
                            vertical: AppSpacing.md,
                          ) +
                          shellBottomInsets(context),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_cubit.canChangeAvatar) ...[
                            CommunityAvatarEditor(
                              url: widget.existing!.avatarUrl,
                              state: state,
                              onPick: () => _cubit.pickAvatar(),
                              onRemove: _cubit.removeAvatar,
                            ),
                            const SizedBox(height: AppSpacing.smd),
                          ],
                          _counted(
                            _name,
                            kCommunityNameMaxLength,
                            AppTextField(
                              label: 'Name',
                              kind: AppFieldKind.plain,
                              controller: _name,
                              enabled: !busy,
                              textInputAction: TextInputAction.next,
                              errorText: communityFieldError(
                                communityNameIssue(_name.text),
                                max: kCommunityNameMaxLength,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.smd),
                          _counted(
                            _description,
                            kCommunityDescriptionMaxLength,
                            AppTextField(
                              label: 'Description',
                              kind: AppFieldKind.plain,
                              controller: _description,
                              enabled: !busy,
                              area: true,
                              minLines: 3,
                              maxLines: 6,
                              errorText: communityFieldError(
                                communityDescriptionIssue(_description.text),
                                max: kCommunityDescriptionMaxLength,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.smd),
                          CommunityCategoryPicker(
                            selected: _category,
                            enabled: !busy,
                            onChanged: _pickCategory,
                          ),
                          const SizedBox(height: AppSpacing.smd),
                          if (widget.existing == null) ...[
                            CommunityPrivateSwitch(
                              value: _private,
                              enabled: !busy,
                              onChanged: (v) => setState(() => _private = v),
                            ),
                            const SizedBox(height: AppSpacing.smd),
                          ] else ...[
                            CommunityPostApprovalPicker(
                              selected: _approval,
                              enabled: !busy,
                              onChanged: (v) => setState(() => _approval = v),
                            ),
                            const SizedBox(height: AppSpacing.smd),
                          ],
                          Semantics(
                            header: true,
                            // dz: a 13 w600 label in text2.
                            child: Text(
                              'Rules',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: context.appColors.text2,
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Optional. Up to $kMaxCommunityRules rules, shown '
                            'in the order you add them.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          for (var i = 0; i < _rules.length; i++)
                            _RuleEditor(
                              key: ValueKey('rule-${_rules[i].id}'),
                              number: i + 1,
                              fields: _rules[i],
                              enabled: !busy,
                              counted: communityCounted,
                              onRemove: () => _removeRule(_rules[i]),
                            ),
                          const SizedBox(height: AppSpacing.smd),
                          // The tablet and desktop mocks size it to its label,
                          // at the start (`.btn.outline.sm`).
                          wide
                              ? Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: _addRuleButton(busy, compact: true),
                                )
                              : _addRuleButton(busy),
                          if (state.error != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                state.error!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A field with the design's "13 / 30" counter under it, at the start (the
/// design's hint line), spoken "13 of 30 characters"; past the limit it turns
/// to the error colour.
Widget communityCounted(TextEditingController c, int max, Widget field) {
  return ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final theme = Theme.of(context);
      final used = communityTextLength(c.text);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          field,
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Semantics(
              label: '$used of $max characters',
              excludeSemantics: true,
              child: Text(
                '$used / $max',
                // dz: 12 w500, muted.
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: used > max
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// The form's side inset (dz `20px`).
const double _kFormInset = 20;

/// One rule: an [AppCard] with its "RULE n" eyebrow, a remove button (a 48 dp
/// target) and its two fields (the design's card shows the rule read-only;
/// here it is where the rule is written).
/// The Category choice of Create and Edit: one pill per category, the
/// picked one filled. Optional on Create; Edit can change it but not clear
/// it (there is no "none" pill).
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Category',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.appColors.text2,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Helps people find your Community in Explore.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final c in kCommunityCategoryChoices)
              CommunityChoicePill(
                key: ValueKey('category-${c.name}'),
                label: communityCategoryLabel(c)!,
                semanticLabel: 'Category ${communityCategoryLabel(c)}',
                selected: c == selected,
                onTap: enabled ? () => onChanged(c) : null,
              ),
          ],
        ),
      ],
    );
  }
}

/// The choices of [CommunityPostApprovalPicker], in order.
const kCommunityPostApprovalChoices = [
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF, 'Off'),
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS, 'New members'),
  (pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL, 'Everyone'),
];

/// Edit's "Post approval" choice: one pill per setting, the picked one
/// filled, and a line that says what the pick does. The owner and moderators
/// never wait; replies never wait.
class CommunityPostApprovalPicker extends StatelessWidget {
  const CommunityPostApprovalPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
  });

  final pb.CommunityPostApproval selected;
  final ValueChanged<pb.CommunityPostApproval> onChanged;
  final bool enabled;

  static String explain(pb.CommunityPostApproval a) => switch (a) {
    pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS =>
      'Posts from people who joined in the last 7 days wait for a '
          'moderator to approve them.',
    pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL =>
      "Every member's new post waits for a moderator to approve it.",
    _ => 'Members\' posts show in the Community right away.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Post approval',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: context.appColors.text2,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${explain(selected)} You and your moderators never wait.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          children: [
            for (final (value, label) in kCommunityPostApprovalChoices)
              CommunityChoicePill(
                key: ValueKey('post-approval-${value.name}'),
                label: label,
                semanticLabel: 'Post approval $label',
                selected: value == selected,
                onTap: enabled ? () => onChanged(value) : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _RuleEditor extends StatelessWidget {
  const _RuleEditor({
    super.key,
    required this.number,
    required this.fields,
    required this.enabled,
    required this.counted,
    required this.onRemove,
  });

  final int number;
  final _RuleFields fields;
  final bool enabled;
  final Widget Function(TextEditingController, int, Widget) counted;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.smd),
      child: AppCard(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    label: 'Rule $number',
                    excludeSemantics: true,
                    // dz: the eyebrow, in the accent text colour.
                    child: Text(
                      'Rule $number'.toUpperCase(),
                      style: AppTextStyles.eyebrow(theme)
                          .copyWith(color: context.appColors.accentText),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove rule $number',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: enabled ? onRemove : null,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: counted(
                fields.title,
                kCommunityRuleTitleMaxLength,
                AppTextField(
                  label: 'Rule $number title',
                  kind: AppFieldKind.plain,
                  controller: fields.title,
                  enabled: enabled,
                  textInputAction: TextInputAction.next,
                  errorText: communityFieldError(
                    communityRuleTitleIssue(fields.title.text),
                    max: kCommunityRuleTitleMaxLength,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: counted(
                fields.text,
                kCommunityRuleTextMaxLength,
                AppTextField(
                  label: 'Rule $number details',
                  kind: AppFieldKind.plain,
                  controller: fields.text,
                  enabled: enabled,
                  area: true,
                  minLines: 2,
                  maxLines: 5,
                  errorText: communityFieldError(
                    communityRuleTextIssue(fields.text.text),
                    max: kCommunityRuleTextMaxLength,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [context]'s [T], or null where none is provided (a test, or media not
/// wired).
T? _tryRead<T>(BuildContext context) {
  try {
    return context.read<T>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// Create's "Private community" choice: a 48 dp row with a switch. Private
/// is fixed once the community exists, so Edit never shows it.
class CommunityPrivateSwitch extends StatelessWidget {
  const CommunityPrivateSwitch({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: InkWell(
        key: const ValueKey('community-private-switch'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: enabled ? () => onChanged(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Row(
            children: [
              Icon(
                Icons.lock_outline,
                size: AppIconSize.md,
                color: theme.colorScheme.onSurface,
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Private community',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Only members see posts and members. People ask to '
                      "join and you approve them. This can't be changed "
                      'later.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Switch(value: value, onChanged: enabled ? onChanged : null),
            ],
          ),
        ),
      ),
    );
  }
}
