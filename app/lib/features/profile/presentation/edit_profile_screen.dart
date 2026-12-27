import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../shared/widgets/primitives/layout/app_page_bar.dart';
import '../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../location/domain/location_feature_flag.dart';
import '../../location/domain/location_models.dart';
import '../../media/data/image/image_picker_service.dart';
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/image_processor.dart';
import '../../media/domain/media_feature_flag.dart';
import '../../onboarding/data/identity_repository.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_event.dart';
import '../../settings/presentation/settings_up.dart';
import '../domain/profile_edit_feature_flag.dart';
import '../domain/profile_extras_rules.dart';
import 'bloc/edit_profile_cubit.dart';
import 'profile_edit_error_messages.dart';
import 'widgets/avatar_editor.dart';
import 'widgets/edit_profile_preview.dart';
import 'widgets/profile_links_editor.dart';
import 'widgets/profile_edit_unavailable.dart';

/// Settings -> Edit profile (`/settings/profile`, only reachable with the
/// `profile_snapshot` flag on): display name, bio and, with `FEATURE_MEDIA`
/// on, the profile photo (resized on the device and uploaded on Save). With
/// media off the photo is only shown (the server answers MEDIA_NOT_READY).
///
/// With `profile_extras` on it also offers the location and the links.
/// Without that flag nothing can be set: a saved location or website is shown
/// read-only with Remove, which sends an exact `""` (the server accepts a clear
/// from any caller, Amendment 1 A2, and Remove needs no media either), and no
/// non-empty value can reach a request. Saves only the changed fields and pops
/// with the server's [identity.Profile] so the caller can show it without
/// another read.
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profile = context.read<OnboardingBloc>().state.profile;
    if (profile == null) {
      // Router redirects keep profile-less callers out; belt and braces.
      return const ProfileEditUnavailable(title: 'Edit profile');
    }
    final mediaEnabled = featureEnabledSnapshot(context, kFeatureMedia);
    final extrasEnabled = featureEnabledSnapshot(
      context,
      kFeatureProfileExtras,
    );
    return BlocProvider<EditProfileCubit>(
      create: (context) => EditProfileCubit(
        identityRepository: context.read<IdentityRepository>(),
        initial: profile,
        extrasEnabled: extrasEnabled,
        onUnexpectedError: context.read<UnexpectedErrorReporter>(),
        picker: mediaEnabled ? context.read<ImagePickerService>() : null,
        processor: mediaEnabled ? context.read<ImageProcessor>() : null,
        uploader: mediaEnabled
            ? MediaUploader(
                repository: context.read<MediaRepository>(),
                onUnexpectedError: context.read<UnexpectedErrorReporter>(),
              )
            : null,
      ),
      child: _EditProfileView(
        saved: profile,
        avatarUrl: profile.avatarThumbUrl,
      ),
    );
  }
}

class _EditProfileView extends StatefulWidget {
  const _EditProfileView({required this.saved, required this.avatarUrl});

  /// The profile as saved: what the preview starts from.
  final identity.Profile saved;
  final String avatarUrl;

  @override
  State<_EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<_EditProfileView> {
  late final TextEditingController _name;
  late final TextEditingController _bio;
  late final TextEditingController _status;

  /// The status field was asked for on a phone.
  bool _statusOpen = false;
  late final TextEditingController _location;
  late final TextEditingController _website;

  @override
  void initState() {
    super.initState();
    final state = context.read<EditProfileCubit>().state;
    _name = TextEditingController(text: state.displayName);
    _bio = TextEditingController(text: state.bio);
    _status = TextEditingController(text: state.profileStatus);
    _location = TextEditingController(text: state.location);
    _website = TextEditingController(text: state.website);
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _status.dispose();
    _location.dispose();
    _website.dispose();
    super.dispose();
  }

  void _leave(BuildContext context, {identity.Profile? saved}) {
    if (context.canPop()) {
      context.pop(saved);
    } else {
      // Settings, or its Your account category on the tablet layout.
      context.go(settingsUpLocation(AppRouter.editProfilePath));
    }
  }

  Future<bool> _confirmDiscard(BuildContext context) async {
    final discard = await showAppAlertConfirm(
      context,
      title: 'Discard changes?',
      message: 'Your edits to your profile are not saved yet.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    );
    return discard;
  }

  /// Close acts like Back: nothing to discard leaves at once, edits ask
  /// first, and a save in flight cannot be abandoned.
  Future<void> _close(BuildContext context) async {
    final cubit = context.read<EditProfileCubit>();
    if (cubit.state.isSaving) return;
    if (!cubit.hasChanges || await _confirmDiscard(context)) {
      if (context.mounted) _leave(context);
    }
  }

  void _onState(BuildContext context, EditProfileState state) {
    final saved = state.saved;
    if (state.status == EditProfileStatus.saved && saved != null) {
      context.read<OnboardingBloc>().add(OnboardingProfileUpdated(saved));
      _leave(context, saved: saved);
      return;
    }
    // The extras were switched off mid-edit: the cubit put the saved values
    // back, so the (now read-only) fields follow. A removed one reads empty.
    final location = state.locationRemoved ? '' : state.location;
    final website = state.websiteRemoved ? '' : state.website;
    if (_location.text != location) _location.text = location;
    if (_website.text != website) _website.text = website;
    final message = editProfileErrorMessage(state);
    final error = state.error;
    if (message == null || error == null) return;
    showAppSnack(context, message);
    // Whole feature off for this caller: refresh the flag set, which also
    // sends the router's flag redirect back to Settings. (A `profile_extras`
    // answer only hides the extras; the refresh keeps later visits in line.)
    if (error is FeatureDisabledException) {
      context.read<OnboardingBloc>().add(const OnboardingRefreshRequested());
    }
    context.read<EditProfileCubit>().errorShown();
  }

  /// "How others see you": a header action that opens a dialog.
  void _openPreview(BuildContext context) => showEditProfilePreview(
    context,
    cubit: context.read<EditProfileCubit>(),
    saved: widget.saved,
  );

  static const EdgeInsets _inset = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
  );

  /// From this width on, city and status share a line.
  static const double _pairWidth = 560;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditProfileCubit>();
    return BlocConsumer<EditProfileCubit, EditProfileState>(
      listener: _onState,
      builder: (context, state) => PopScope(
        canPop:
            state.status == EditProfileStatus.saved ||
            (!state.isSaving && !cubit.hasChanges),
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          // A save in flight cannot be discarded: leaving now would drop
          // the answer (and the profile update it carries) unseen.
          if (cubit.state.isSaving) return;
          if ((!cubit.hasChanges || await _confirmDiscard(context)) &&
              context.mounted) {
            _leave(context);
          }
        },
        child: Scaffold(
          appBar: AppPageBar.close(
            title: 'Edit profile',
            busy: state.isSaving,
            onBack: () => _close(context),
            actions: [
              if (_previewInHeader(context))
                AppIconButton(
                  icon: DzIcons.eye,
                  tooltip: kEditProfilePreviewTitle,
                  onPressed: state.isSaving
                      ? null
                      : () => _openPreview(context),
                ),
              AppPillButton(
                label: 'Save',
                compact: true,
                singleLine: true,
                busy: state.isSaving,
                busySemanticsLabel: 'Saving',
                onPressed: cubit.canSave ? cubit.save : null,
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: LayoutBuilder(
                builder: (context, box) => ListView(
                  padding: EdgeInsets.only(
                    top: AppSpacing.md,
                    bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: _form(
                    context,
                    cubit,
                    state,
                    pair: box.maxWidth >= _pairWidth,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The desktop has the room to show the profile as it is written; a tablet
  /// opens it from the header.
  static bool _previewBelow(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;

  static bool _previewInHeader(BuildContext context) =>
      !_previewBelow(context) &&
      MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;

  List<Widget> _form(
    BuildContext context,
    EditProfileCubit cubit,
    EditProfileState state, {
    required bool pair,
  }) {
    final saved = widget.saved;
    final photoBusy = state.isPreparingAvatar || state.isSaving;
    final location = _locationField(cubit, state);
    // A phone shows the status once there is one: Links offers it.
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final statusHidden =
        phone && state.extrasEnabled && !_statusOpen && _status.text.isEmpty;
    final status = statusHidden ? null : _statusField(cubit, state);
    return [
      Padding(
        padding: _inset,
        child: AvatarEditor(
          url: widget.avatarUrl,
          previewBytes: state.avatarPreview,
          busy: photoBusy,
          preparing: state.isPreparingAvatar,
          onChange: cubit.canChangeAvatar ? cubit.pickAvatar : null,
          name: state.displayName,
        ),
      ),
      Padding(
        padding: _inset,
        child: AppTextField(
          label: 'Display name',
          controller: _name,
          enabled: !state.isSaving,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          hint: 'Your name',
          limit: kMaxDisplayNameLength,
          remaining: state.displayNameRemaining,
          error: displayNameFieldError(state.displayNameProblem),
          onChanged: cubit.displayNameChanged,
          gapAbove: AppSpacing.md,
        ),
      ),
      Padding(
        padding: _inset,
        child: AppTextField(
          label: 'Bio',
          controller: _bio,
          enabled: !state.isSaving,
          minLines: 3,
          maxLines: 6,
          hint: 'A line about you',
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          limit: kMaxBioLength,
          remaining: state.bioRemaining,
          error: bioFieldError(state.bioProblem),
          onChanged: cubit.bioChanged,
          gapAbove: AppSpacing.md,
        ),
      ),
      if (pair && location != null)
        Padding(
          padding: _inset,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(child: location),
              if (status != null) Expanded(child: status),
            ],
          ),
        )
      else ...[
        if (location != null) Padding(padding: _inset, child: location),
        if (status != null) Padding(padding: _inset, child: status),
      ],
      if (state.extrasEnabled) ...[
        const SizedBox(height: 18),
        ProfileLinksEditor(
          website: state.website,
          socialLinks: state.socialLinks,
          enabled: !state.isSaving,
          websiteError: state.websiteRejected
              ? kWebsiteRejectedMessage
              : websiteFieldError(state.websiteProblem),
          onChanged: cubit.linksChanged,
          onAddStatus: statusHidden
              ? () => setState(() => _statusOpen = true)
              : null,
        ),
      ] else ...[
        if (cubit.hasSavedWebsite)
          Padding(
            padding: _inset,
            child: _removableField(
              state,
              controller: _website,
              label: 'Website',
              noun: 'website',
              removed: state.websiteRemoved,
              onRemove: cubit.removeWebsite,
            ),
          ),
        const SizedBox(height: 18),
      ],
      if (_previewBelow(context))
        Padding(
          padding: _inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SettingsGroupTitle(kEditProfilePreviewTitle),
              EditProfilePreview(
                profile: editProfilePreviewProfile(saved, state),
                avatarBytes: state.avatarPreview,
              ),
            ],
          ),
        ),
    ];
  }

  Widget _statusField(EditProfileCubit cubit, EditProfileState state) =>
      AppTextField(
        label: 'Status',
        controller: _status,
        autofocus: _statusOpen,
        enabled: !state.isSaving,
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.sentences,
        hint: 'What are you into right now?',
        limit: kMaxProfileStatusLength,
        remaining:
            kMaxProfileStatusLength -
            normalizeProfileStatus(state.profileStatus).runes.length,
        error: profileStatusError(state.profileStatus),
        onChanged: cubit.profileStatusChanged,
        gapAbove: AppSpacing.md,
      );

  /// Null when there is none and none can be set.
  Widget? _locationField(EditProfileCubit cubit, EditProfileState state) {
    if (!state.extrasEnabled) {
      if (!cubit.hasSavedLocation) return null;
      return _removableField(
        state,
        controller: _location,
        label: _locationLabel,
        noun: 'location',
        removed: state.locationRemoved,
        onRemove: cubit.removeLocation,
      );
    }
    return AppTextField(
      key: const ValueKey('edit-location'),
      label: _locationLabel,
      fieldName: 'Location',
      controller: _location,
      enabled: !state.isSaving,
      hint: 'Bengaluru, India',
      prefixIcon: DzIcons.mapPin,
      suffixIcon: featureEnabledSnapshot(context, kFeatureLocation)
          ? AppIconButton(
              icon: DzIcons.chevronDown,
              tooltip: 'Choose a public city',
              onPressed: state.isSaving
                  ? null
                  : () async {
                      final place = await context.push<AreaRef>(
                        AppRouter.areaPickerPath,
                      );
                      if (!mounted || place == null || cubit.isClosed) return;
                      cubit.citySelected(place);
                    },
            )
          : null,
      textInputAction: TextInputAction.next,
      textCapitalization: TextCapitalization.words,
      limit: kMaxLocationLength,
      // The count comes when it starts to matter.
      remaining: state.locationRemainingChars <= _locationWarnAt
          ? state.locationRemainingChars
          : null,
      error: state.locationRejected
          ? kLocationRejectedMessage
          : locationFieldError(state.locationProblem),
      onChanged: cubit.locationChanged,
      gapAbove: AppSpacing.md,
    );
  }

  static const _locationLabel = 'City or area';
  static const int _locationWarnAt = 5;

  /// A saved location or website for a caller without `profile_extras`: the
  /// same field as the editable ones, `readOnly` (not disabled, so the
  /// 48dp close button in it keeps taking taps). After Remove it reads empty
  /// and says the value goes when the form is saved; there is no way to type
  /// a new one. [noun] is lower case, for the button's spoken label ("Remove
  /// location").
  AppTextField _removableField(
    EditProfileState state, {
    required TextEditingController controller,
    required String label,
    required String noun,
    required bool removed,
    required VoidCallback onRemove,
  }) {
    final canRemove = !state.removalRefused;
    return AppTextField(
      key: ValueKey('edit-$noun'),
      label: label,
      fieldName: noun == 'location' ? 'Location' : null,
      controller: controller,
      enabled: !state.isSaving,
      readOnly: true,
      helper: removed
          ? 'Removed when you save.'
          : canRemove
          ? "You can't change this right now, but you can remove it."
          : "You can't change this right now.",
      suffixIcon: removed || !canRemove
          ? null
          : AppIconButton(
              icon: DzIcons.close,
              tooltip: 'Remove $noun',
              onPressed: state.isSaving ? null : onRemove,
            ),
      gapAbove: AppSpacing.md,
    );
  }
}
