import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../domain/communities_feature_flag.dart';
import '../../domain/community_text_rules.dart';

/// Writes the rules of a community: a page on a phone, a dialog from 600 dp.
/// Answers the rules as written, or null when it was closed without Done.
Future<List<pb.CommunityRule>?> editCommunityRules(
  BuildContext context,
  List<pb.CommunityRule> rules,
) {
  final body = _RulesEditor(rules: rules);
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(body: SafeArea(child: body)),
      ),
    );
  }
  return showAppMaterialDialog(
    context: context,
    maxWidth: AppSize.dialogMax,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSize.dialogMax,
          maxHeight: 640,
        ),
        child: body,
      ),
    ),
  );
}

class _RuleFields {
  _RuleFields(this.id, [pb.CommunityRule? rule])
    : title = TextEditingController(text: rule?.title),
      text = TextEditingController(text: rule?.text);

  /// Stable across removals (the row's key).
  final int id;
  final TextEditingController title;
  final TextEditingController text;

  void dispose() {
    title.dispose();
    text.dispose();
  }
}

class _RulesEditor extends StatefulWidget {
  const _RulesEditor({required this.rules});

  final List<pb.CommunityRule> rules;

  @override
  State<_RulesEditor> createState() => _RulesEditorState();
}

class _RulesEditorState extends State<_RulesEditor> {
  var _nextId = 0;
  late final List<_RuleFields> _rules = [
    for (final rule in widget.rules) _RuleFields(_nextId++, rule),
    // Opened to write the first one.
    if (widget.rules.isEmpty) _RuleFields(_nextId++),
  ];

  /// Done was tapped with something missing: say what, on each rule.
  bool _checked = false;

  @override
  void dispose() {
    for (final rule in _rules) {
      rule.dispose();
    }
    super.dispose();
  }

  void _remove(_RuleFields rule) {
    setState(() => _rules.remove(rule));
    rule.dispose();
  }

  void _done() {
    // A rule left wholly empty is no rule.
    final written = [
      for (final rule in _rules)
        if (rule.title.text.trim().isNotEmpty ||
            rule.text.text.trim().isNotEmpty)
          rule,
    ];
    final wrong = written.any(
      (rule) =>
          communityRuleTitleIssue(rule.title.text) != null ||
          communityRuleTextIssue(rule.text.text) != null,
    );
    if (wrong) {
      setState(() => _checked = true);
      return;
    }
    Navigator.of(context).pop([
      for (final rule in written)
        pb.CommunityRule(
          title: rule.title.text.trim(),
          text: rule.text.text.trim(),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final full = _rules.length >= kMaxCommunityRules;
    return Column(
      children: [
        AppBackHeader(
          title: 'Rules',
          namesRoute: true,
          backTooltip: 'Close',
          backIcon: Icons.close,
          onBack: () => Navigator.of(context).pop(),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: AppPillButton(
                label: 'Done',
                compact: true,
                onPressed: _done,
              ),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.smd,
              children: [
                Text(
                  'Up to $kMaxCommunityRules rules, shown in this order.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final (i, rule) in _rules.indexed)
                  _RuleCard(
                    key: ValueKey('rule-${rule.id}'),
                    number: i + 1,
                    fields: rule,
                    checked: _checked,
                    onRemove: () => _remove(rule),
                  ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppPillButton(
                    label: full
                        ? 'Most rules added ($kMaxCommunityRules)'
                        : 'Add a rule',
                    icon: full ? null : Icons.add,
                    variant: AppButtonVariant.outline,
                    compact: true,
                    onPressed: full
                        ? null
                        : () => setState(
                            () => _rules.add(_RuleFields(_nextId++)),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One rule: its number, Remove, and its two fields.
class _RuleCard extends StatelessWidget {
  const _RuleCard({
    super.key,
    required this.number,
    required this.fields,
    required this.checked,
    required this.onRemove,
  });

  final int number;
  final _RuleFields fields;
  final bool checked;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 14),
    child: ListenableBuilder(
      listenable: Listenable.merge([fields.title, fields.text]),
      builder: (context, _) {
        final titleIssue = communityRuleTitleIssue(fields.title.text);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Rule $number',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
                AppIconButton(
                  icon: Icons.delete_outline,
                  tooltip: 'Remove rule $number',
                  onPressed: onRemove,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.sm,
                children: [
                  communityCounted(
                    fields.title,
                    kCommunityRuleTitleMaxLength,
                    AppTextField(
                      label: 'Rule $number title',
                      kind: AppFieldKind.plain,
                      controller: fields.title,
                      textInputAction: TextInputAction.next,
                      errorText:
                          checked && titleIssue == CommunityTextIssue.empty
                          ? 'Give the rule a title.'
                          : communityFieldError(
                              titleIssue,
                              max: kCommunityRuleTitleMaxLength,
                            ),
                    ),
                  ),
                  communityCounted(
                    fields.text,
                    kCommunityRuleTextMaxLength,
                    AppTextField(
                      label: 'Rule $number details',
                      kind: AppFieldKind.plain,
                      controller: fields.text,
                      area: true,
                      minLines: 3,
                      maxLines: 5,
                      errorText: communityFieldError(
                        communityRuleTextIssue(fields.text.text),
                        max: kCommunityRuleTextMaxLength,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// A field with its "13 / 30" counter under it, spoken "13 of 30 characters";
/// past the limit it turns to the error colour.
Widget communityCounted(TextEditingController text, int max, Widget field) =>
    ListenableBuilder(
      listenable: text,
      builder: (context, _) {
        final theme = Theme.of(context);
        final used = communityTextLength(text.text);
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
                  textAlign: TextAlign.end,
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
