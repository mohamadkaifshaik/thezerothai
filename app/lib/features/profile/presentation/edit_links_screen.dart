import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../domain/profile_extras_rules.dart';
import '../domain/social_links.dart';
import 'profile_edit_error_messages.dart';
import '../../../core/widgets/states/app_tap_area.dart';
import '../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// Result returned when the user saves changes in [EditLinksScreen].
class EditedLinksResult {
  const EditedLinksResult({
    required this.website,
    required this.socialLinks,
  });

  final String website;
  final List<identity.SocialLink> socialLinks;
}

/// Opens [EditLinksScreen]: a full-height modal bottom sheet on a phone, a
/// dialog from 600 dp up (centred on the content area on the tablet and
/// desktop layouts). Both follow the light or dark theme.
/// Returns [EditedLinksResult] when saved, or `null` when dismissed.
Future<EditedLinksResult?> showEditLinksModal(
  BuildContext context, {
  required String initialWebsite,
  required List<identity.SocialLink> initialSocialLinks,
  required bool extrasEnabled,
}) {
  EditLinksScreen editor({required bool inDialog}) => EditLinksScreen(
    initialWebsite: initialWebsite,
    initialSocialLinks: initialSocialLinks,
    extrasEnabled: extrasEnabled,
    inDialog: inDialog,
  );
  if (MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile) {
    return showAppDialog<EditedLinksResult>(
      context: context,
      maxWidth: AppSize.dialogMax,
      // The editor scrolls its own fields: a fixed height, which the dialog
      // still shortens to fit the window and the keyboard.
      builder: (context) => SizedBox(
        height: AppSize.formDialogHeight,
        child: editor(inDialog: true),
      ),
    );
  }
  return showModalBottomSheet<EditedLinksResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.sheetTop),
      ),
    ),
    builder: (context) => editor(inDialog: false),
  );
}

/// Full-height modal editor for Personal Website and the 5 prefix-locked
/// social profile handles (X, Instagram, YouTube, LinkedIn, Facebook).
class EditLinksScreen extends StatefulWidget {
  const EditLinksScreen({
    super.key,
    required this.initialWebsite,
    required this.initialSocialLinks,
    this.extrasEnabled = true,
    this.inDialog = false,
  });

  final String initialWebsite;
  final List<identity.SocialLink> initialSocialLinks;
  final bool extrasEnabled;

  /// In a dialog the dialog keeps the editor above the keyboard; the phone
  /// sheet pads by the keyboard inset itself.
  final bool inDialog;

  @override
  State<EditLinksScreen> createState() => _EditLinksScreenState();
}

class _EditLinksScreenState extends State<EditLinksScreen> {
  late final TextEditingController _website;
  late final Map<identity.SocialPlatform, TextEditingController> _social;
  String? _websiteError;

  @override
  void initState() {
    super.initState();
    _website = TextEditingController(text: widget.initialWebsite);
    final handles = handlesFromSocialLinks(widget.initialSocialLinks);
    _social = {
      for (final platform in kSupportedSocialPlatforms)
        platform: TextEditingController(text: handles[platform] ?? ''),
    };
  }

  @override
  void dispose() {
    _website.dispose();
    for (final controller in _social.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onSocialChanged(identity.SocialPlatform platform, String raw) {
    final sanitized = sanitizeSocialHandle(platform, raw);
    final controller = _social[platform]!;
    if (sanitized != raw) {
      controller.value = TextEditingValue(
        text: sanitized,
        selection: TextSelection.collapsed(offset: sanitized.length),
      );
    }
    setState(() {});
  }

  void _onWebsiteChanged(String raw) {
    final normalized = normalizeEditedProfileWebsite(raw);
    final issue = widget.extrasEnabled ? websiteIssue(normalized) : null;
    setState(() => _websiteError = websiteFieldError(issue));
  }

  void _save() {
    final websiteText = widget.extrasEnabled
        ? normalizeEditedProfileWebsite(_website.text)
        : '';
    if (widget.extrasEnabled) {
      final issue = websiteIssue(websiteText);
      if (issue != null) {
        setState(() => _websiteError = websiteFieldError(issue));
        return;
      }
    }
    final handles = <identity.SocialPlatform, String>{
      for (final entry in _social.entries) entry.key: entry.value.text,
    };
    final socialLinks = widget.extrasEnabled
        ? buildSocialLinksPayload(handles)
        : const <identity.SocialLink>[];
    Navigator.of(context).pop(
      EditedLinksResult(
        website: websiteText,
        socialLinks: socialLinks,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final viewInsets = widget.inDialog
        ? EdgeInsets.zero
        : MediaQuery.viewInsetsOf(context);
    final canSave = _websiteError == null;
    final label = theme.textTheme.labelLarge?.copyWith(
      fontWeight: FontWeight.w700,
      color: colors.onSurface,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ColoredBox(
        color: colors.surface,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.smd,
                AppSpacing.smd,
                AppSpacing.smd,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text('Links', style: AppTextStyles.dzTitle(theme)),
                    ),
                  ),
                  AppTapArea(
                    child: FilledButton(
                      key: const ValueKey('edit-links-save'),
                      onPressed: canSave ? _save : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, AppSize.dzHeaderAction),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                      ),
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  Text('Personal Website', style: label),
                  const SizedBox(height: AppSpacing.xs),
                  TextField(
                    key: const ValueKey('edit-links-website'),
                    controller: _website,
                    enabled: widget.extrasEnabled,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: kMaxWebsiteLength,
                    onChanged: _onWebsiteChanged,
                    decoration: InputDecoration(
                      hintText: 'https://example.com',
                      errorText: _websiteError,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Social Profiles', style: label),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Enter your handle or paste a full profile URL.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  for (final platform in kSupportedSocialPlatforms) ...[
                    Text(
                      socialProtoPlatformLabel(platform),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.actionGap),
                    TextField(
                      key: ValueKey('edit-links-${platform.name}'),
                      controller: _social[platform],
                      enabled: widget.extrasEnabled,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction:
                          platform == kSupportedSocialPlatforms.last
                          ? TextInputAction.done
                          : TextInputAction.next,
                      onChanged: (value) => _onSocialChanged(platform, value),
                      decoration: InputDecoration(
                        prefixText: socialPlatformPrefix(platform),
                        prefixStyle: theme.textTheme.bodyLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                        hintText: 'handle',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
