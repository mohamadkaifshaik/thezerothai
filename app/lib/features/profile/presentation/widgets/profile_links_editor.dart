import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../domain/social_links.dart';

/// Null is the website; else a social profile.
typedef _Kind = identity.SocialPlatform?;

/// The links of a profile, edited where they stand: a tap on one opens its
/// field, the cross takes it off, and the last row adds a website or one of
/// the social profiles that are not there yet. Every edit goes to [onChanged];
/// the form's Save keeps them.
class ProfileLinksEditor extends StatefulWidget {
  const ProfileLinksEditor({
    super.key,
    required this.website,
    required this.socialLinks,
    required this.enabled,
    required this.onChanged,
    this.websiteError,
    this.onAddStatus,
  });

  final String website;
  final List<identity.SocialLink> socialLinks;
  final bool enabled;
  final void Function({
    required String website,
    required List<identity.SocialLink> socialLinks,
  })
  onChanged;

  /// What is wrong with the website as typed; its field stays open then.
  final String? websiteError;

  /// Offers a status among what can be added; null once there is one.
  final VoidCallback? onAddStatus;

  @override
  State<ProfileLinksEditor> createState() => _ProfileLinksEditorState();
}

class _ProfileLinksEditorState extends State<ProfileLinksEditor> {
  static const List<_Kind> _kinds = [null, ...kSupportedSocialPlatforms];

  late final Map<_Kind, TextEditingController> _text;

  /// The kinds whose field is open.
  final Set<_Kind> _open = {};

  /// The one opened last takes the focus.
  _Kind _focused;
  bool _focus = false;

  /// Which kind to add is being asked.
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    final handles = handlesFromSocialLinks(widget.socialLinks);
    _text = {
      for (final kind in _kinds)
        kind: TextEditingController(
          text: kind == null ? widget.website : handles[kind] ?? '',
        ),
    };
  }

  @override
  void dispose() {
    for (final controller in _text.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _send() => widget.onChanged(
    website: _text[null]!.text,
    socialLinks: buildSocialLinksPayload({
      for (final platform in kSupportedSocialPlatforms)
        platform: _text[platform]!.text,
    }),
  );

  void _changed(_Kind kind, String raw) {
    if (kind != null) {
      // A pasted address becomes the handle in it.
      final handle = sanitizeSocialHandle(kind, raw);
      if (handle != raw) {
        _text[kind]!.value = TextEditingValue(
          text: handle,
          selection: TextSelection.collapsed(offset: handle.length),
        );
      }
    }
    setState(() {});
    _send();
  }

  void _openField(_Kind kind) => setState(() {
    _open.add(kind);
    _focused = kind;
    _focus = true;
    _adding = false;
  });

  void _remove(_Kind kind) {
    setState(() {
      _open.remove(kind);
      _text[kind]!.clear();
    });
    _send();
  }

  static String _label(_Kind kind) =>
      kind == null ? 'Website' : socialProtoPlatformLabel(kind);

  String _shown(_Kind kind) {
    final text = _text[kind]!.text.trim();
    if (kind != null) return '${socialPlatformPrefix(kind)}$text';
    return text.replaceFirst(RegExp('^https?://'), '');
  }

  Widget _cross(_Kind kind) => AppIconButton(
    icon: DzIcons.close,
    glyphSize: 18,
    tooltip: 'Remove ${_label(kind)}',
    onPressed: widget.enabled ? () => _remove(kind) : null,
  );

  Widget _row(_Kind kind) {
    final open =
        _open.contains(kind) || (kind == null && widget.websiteError != null);
    if (!open) {
      return Row(
        children: [
          Expanded(
            child: SettingsRow(
              icon: DzIcons.link,
              title: _shown(kind),
              showChevron: false,
              onTap: widget.enabled ? () => _openField(kind) : null,
            ),
          ),
          _cross(kind),
          const SizedBox(width: AppSpacing.xs),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      child: AppTextField(
        key: ValueKey('edit-link-${kind?.name ?? 'website'}'),
        label: _label(kind),
        controller: _text[kind]!,
        enabled: widget.enabled,
        kind: AppFieldKind.verbatim,
        autofocus: _focus && _focused == kind,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.done,
        hint: kind == null ? 'example.com' : 'handle',
        // The address it makes stands under the field: before the handle it
        // would leave no room to type at large text.
        helper: kind == null
            ? null
            : _text[kind]!.text.isEmpty
            ? 'Your handle, or paste the full address'
            : _shown(kind),
        error: kind == null ? widget.websiteError : null,
        suffixIcon: _cross(kind),
        onChanged: (value) => _changed(kind, value),
        gapAbove: AppSpacing.md,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final there = [
      for (final kind in _kinds)
        if (_text[kind]!.text.trim().isNotEmpty || _open.contains(kind)) kind,
    ];
    final left = [
      for (final kind in _kinds)
        if (!there.contains(kind)) kind,
    ];
    return SettingsGroup(
      title: 'Links',
      rows: [
        for (final kind in there) _row(kind),
        if (_adding && (left.isNotEmpty || widget.onAddStatus != null))
          Padding(
            padding: const EdgeInsets.all(SettingsRow.inset),
            child: Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final kind in left)
                  AppFilterPill(
                    label: _label(kind),
                    selected: false,
                    onPressed: widget.enabled ? () => _openField(kind) : null,
                  ),
                if (widget.onAddStatus case final add?)
                  AppFilterPill(
                    label: 'Status',
                    selected: false,
                    onPressed: widget.enabled
                        ? () {
                            setState(() => _adding = false);
                            add();
                          }
                        : null,
                  ),
              ],
            ),
          )
        else if (left.isNotEmpty || widget.onAddStatus != null)
          SettingsRow(
            key: const ValueKey('edit-links-add'),
            icon: DzIcons.plus,
            title: left.contains(null)
                ? 'Add a website or social profile'
                : left.isEmpty
                ? 'Add a status'
                : 'Add a social profile',
            showChevron: false,
            onTap: widget.enabled ? () => setState(() => _adding = true) : null,
          ),
      ],
    );
  }
}
