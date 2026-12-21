import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../domain/profile_extras_rules.dart';
import '../domain/social_links.dart';
import 'profile_edit_error_messages.dart';
import '../../../core/widgets/states/app_tap_area.dart';

/// Result returned when the user saves changes in [EditLinksScreen].
class EditedLinksResult {
  const EditedLinksResult({
    required this.website,
    required this.socialLinks,
  });

  final String website;
  final List<identity.SocialLink> socialLinks;
}

/// Opens [EditLinksScreen] as a full-height modal bottom sheet.
/// Returns [EditedLinksResult] when saved, or `null` when dismissed.
Future<EditedLinksResult?> showEditLinksModal(
  BuildContext context, {
  required String initialWebsite,
  required List<identity.SocialLink> initialSocialLinks,
  required bool extrasEnabled,
}) {
  return showModalBottomSheet<EditedLinksResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppPalette.navy,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (context) => EditLinksScreen(
      initialWebsite: initialWebsite,
      initialSocialLinks: initialSocialLinks,
      extrasEnabled: extrasEnabled,
    ),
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
  });

  final String initialWebsite;
  final List<identity.SocialLink> initialSocialLinks;
  final bool extrasEnabled;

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
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final canSave = _websiteError == null;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: ColoredBox(
        color: AppPalette.navy,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: AppPalette.pearl),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Links',
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppPalette.pearl,
                      ),
                    ),
                  ),
                  AppTapArea(
                    child: FilledButton(
                      key: const ValueKey('edit-links-save'),
                      onPressed: canSave ? _save : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: AppPalette.tealElectric,
                        foregroundColor: AppPalette.navy,
                        disabledBackgroundColor: AppPalette.tealElectric
                            .withValues(alpha: 0.35),
                        disabledForegroundColor: AppPalette.navy.withValues(
                          alpha: 0.6,
                        ),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                      ),
                      child: const Text(
                        'Save',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: AppPalette.white.withValues(alpha: 0.10),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  const Text(
                    'Personal Website',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.pearl,
                    ),
                  ),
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
                    style: const TextStyle(color: AppPalette.pearl),
                    decoration: _inputDecoration(
                      context,
                      hintText: 'https://example.com',
                      errorText: _websiteError,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const Text(
                    'Social Profiles',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppPalette.pearl,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Enter your handle or paste a full profile URL.',
                    style: TextStyle(
                      fontFamily: AppFonts.body,
                      fontSize: 12,
                      color: AppPalette.pearl.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  for (final platform in kSupportedSocialPlatforms) ...[
                    Text(
                      socialProtoPlatformLabel(platform),
                      style: const TextStyle(
                        fontFamily: AppFonts.body,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppPalette.pearl,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                      style: const TextStyle(color: AppPalette.pearl),
                      decoration: _inputDecoration(
                        context,
                        prefixText: socialPlatformPrefix(platform),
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

  InputDecoration _inputDecoration(
    BuildContext context, {
    String? prefixText,
    String? hintText,
    String? errorText,
  }) {
    final borderColor = AppPalette.white.withValues(alpha: 0.16);
    final errorColor = Theme.of(context).colorScheme.error;
    return InputDecoration(
      prefixText: prefixText,
      prefixStyle: TextStyle(
        color: AppPalette.pearl.withValues(alpha: 0.6),
        fontFamily: AppFonts.body,
        fontSize: 14,
      ),
      hintText: hintText,
      hintStyle: TextStyle(color: AppPalette.pearl.withValues(alpha: 0.35)),
      errorText: errorText,
      counterStyle: TextStyle(color: AppPalette.pearl.withValues(alpha: 0.5)),
      filled: true,
      fillColor: AppPalette.navy2,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppPalette.tealElectric,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: errorColor),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: errorColor, width: 1.5),
      ),
    );
  }
}
