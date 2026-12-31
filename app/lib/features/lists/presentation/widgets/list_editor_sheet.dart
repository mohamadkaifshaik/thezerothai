import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/lists/v1/lists.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../data/lists_repository.dart';
import '../../domain/list_look.dart';
import '../../domain/list_text_rules.dart';
import '../../domain/lists_feature_flag.dart';
import '../bloc/list_editor_cubit.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';

/// Opens the create / edit form of a List: a full-screen page below
/// 600dp, a dialog from 600dp. Resolves with the [ListEditorOutcome] (saved or
/// deleted), or null when the user cancelled. Pass [existing] to edit.
///
/// The create flow is not captured from X (UNKNOWN); the defaults
/// are X-like. Private is on by default (founder F3).
Future<ListEditorOutcome?> showListEditor(
  BuildContext context, {
  required ListsRepository repository,
  pb.ListInfo? existing,
}) {
  Widget body() => BlocProvider(
    create: (_) => ListEditorCubit(repository: repository, existing: existing),
    child: const ListEditorSheet(),
  );
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
    return Navigator.of(context, rootNavigator: true).push<ListEditorOutcome>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(body: SafeArea(child: body())),
      ),
    );
  }
  return showAppMaterialDialog<ListEditorOutcome>(
    context: context,
    maxWidth: 480,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: body(),
      ),
    ),
  );
}

/// The form itself: name (25) and description (100) with counters, a topic
/// (it picks the List's drawing and its place in Discover), a Private switch, Save, and (editing) Delete with a confirm.
class ListEditorSheet extends StatefulWidget {
  const ListEditorSheet({super.key});

  @override
  State<ListEditorSheet> createState() => _ListEditorSheetState();
}

class _ListEditorSheetState extends State<ListEditorSheet> {
  late final ListEditorCubit _cubit = context.read<ListEditorCubit>();
  late final _name = TextEditingController(text: _cubit.existing?.name ?? '');
  late final _description = TextEditingController(
    text: _cubit.existing?.description ?? '',
  );
  late bool _private = _cubit.existing?.isPrivate ?? true;
  late pb.ListTopic _topic =
      _cubit.existing?.topic ?? pb.ListTopic.LIST_TOPIC_UNSPECIFIED;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    _description.addListener(_changed);
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _canSave {
    final name = _name.text.trim();
    if (name.isEmpty) return false;
    if (listNameIssue(name) != null) return false;
    if (listDescriptionIssue(_description.text) != null) return false;
    final before = _cubit.existing;
    if (before == null) return true;
    return name != before.name ||
        _description.text.trim() != before.description ||
        _private != before.isPrivate ||
        _topic != before.topic;
  }

  void _save() => _cubit.save(
    name: _name.text.trim(),
    description: _description.text.trim(),
    isPrivate: _private,
    topic: _topic,
  );

  bool get _dirty {
    final before = _cubit.existing;
    return _name.text.trim() != (before?.name ?? '').trim() ||
        _description.text.trim() != (before?.description ?? '').trim() ||
        _private != (before?.isPrivate ?? true) ||
        _topic != (before?.topic ?? pb.ListTopic.LIST_TOPIC_UNSPECIFIED);
  }

  /// Close, Back and a tap beside the dialog: nothing written leaves at once,
  /// the rest asks first, and a save on its way is waited for.
  Future<void> _close() async {
    if (_cubit.state.busy) return;
    if (_dirty &&
        !await showAppDiscardConfirm(
          context,
          message: 'What you wrote about this list will not be saved.',
        )) {
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmDelete() async {
    final yes = await showAppAlertConfirm(
      context,
      title: 'Delete this list?',
      message:
          'Its members are removed and it leaves your Home timelines. '
          "This can't be undone.",
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (yes) _cubit.delete();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = _cubit.existing != null;
    // A public List being made private: its followers are removed for good
    // (the server revokes them), so say so before Save.
    final goingPrivate = editing && !_cubit.existing!.isPrivate && _private;
    return BlocConsumer<ListEditorCubit, ListEditorState>(
      listenWhen: (a, b) => a.outcome != b.outcome && b.outcome != null,
      listener: (context, state) => Navigator.of(context).pop(state.outcome),
      builder: (context, state) {
        final busy = state.busy;
        final form = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBackHeader(
              title: editing ? 'Edit list' : 'Create a list',
              close: true,
              onBack: busy ? null : _close,
              actions: [
                AppPillButton(
                  label: 'Save',
                  compact: true,
                  busy: busy,
                  busySemanticsLabel: 'Saving',
                  onPressed: _canSave && !busy ? _save : null,
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      label: 'Name',
                      controller: _name,
                      enabled: !busy,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(kListNameMaxLength),
                      ],
                      error: listNameFieldError(listNameIssue(_name.text)),
                      limit: kListNameMaxLength,
                      remaining:
                          kListNameMaxLength - _name.text.characters.length,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppTextField(
                      label: 'Description',
                      controller: _description,
                      enabled: !busy,
                      minLines: 2,
                      maxLines: 4,
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(
                          kListDescriptionMaxLength,
                        ),
                      ],
                      error: listDescriptionFieldError(
                        listDescriptionIssue(_description.text),
                      ),
                      limit: kListDescriptionMaxLength,
                      remaining:
                          kListDescriptionMaxLength -
                          _description.text.characters.length,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text('Topic (optional)', style: theme.textTheme.titleSmall),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        for (final topic in kListTopics)
                          AppFilterPill(
                            label: listTopicLabel(topic),
                            selected: topic == _topic,
                            onPressed: busy
                                ? null
                                : () => setState(
                                    () => _topic = topic == _topic
                                        ? pb.ListTopic.LIST_TOPIC_UNSPECIFIED
                                        : topic,
                                  ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SettingsRow(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      icon: DzIcons.lock,
                      title: 'Private',
                      subtitle: goingPrivate
                          ? 'Only you will see this list. Its followers are removed and won\'t come back if you make it public again.'
                          : _private
                          ? 'Only you can see this list.'
                          : 'Anyone can see this list and who is in it.',
                      toggled: _private,
                      onTap: busy
                          ? null
                          : () => setState(() => _private = !_private),
                    ),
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
                    if (editing) ...[
                      const SizedBox(height: AppSpacing.lg),
                      AppPillButton(
                        label: 'Delete list',
                        variant: AppButtonVariant.dangerText,
                        stretch: true,
                        onPressed: busy ? null : _confirmDelete,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
        return PopScope(
          canPop: !busy && !_dirty,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_close());
          },
          child: form,
        );
      },
    );
  }
}
