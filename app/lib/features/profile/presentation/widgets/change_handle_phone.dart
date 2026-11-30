part of '../change_handle_screen.dart';

class _ChangeHandlePhone extends StatelessWidget {
  const _ChangeHandlePhone({
    required this.currentHandle,
    required this.controller,
    required this.state,
    required this.cooldownNote,
    required this.onChanged,
    required this.onLeave,
    required this.onSave,
    required this.suggestions,
  });

  final String currentHandle;
  final TextEditingController controller;
  final ChangeHandleState state;
  final String? cooldownNote;
  final ValueChanged<String> onChanged;
  final VoidCallback? onLeave;
  final VoidCallback? onSave;
  final Widget suggestions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final ink = light ? AppPalette.navy : colors.onSurface;
    final muted = light ? AppPalette.mutedOnLight : colors.onSurfaceVariant;
    final warningInk = light ? AppPalette.text2 : colors.onSurface;
    final accent = context.appColors.accentText;
    final error = light ? AppPalette.danger : colors.error;
    final check = cooldownNote == null
        ? state.checkStatus
        : HandleCheckStatus.idle;
    final available = check == HandleCheckStatus.available;
    final rejected =
        check == HandleCheckStatus.unavailable &&
        state.checkMessage != kHandleFormatMessage &&
        state.checkMessage != kSameHandleMessage;
    final status =
        cooldownNote ??
        switch (check) {
          HandleCheckStatus.available => 'Handle is available',
          HandleCheckStatus.checking => 'Checking availability…',
          _ => switch (state.checkMessage) {
            '' ||
            kHandleFormatMessage => '3–15 letters, numbers or underscores',
            kSameHandleMessage => 'That’s your current handle',
            kHandleTakenMessage => 'Handle is not available',
            _ => state.checkMessage,
          },
        };
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(
        color: rejected ? error : context.appColors.uiBorder,
        width: 1,
      ),
    );
    final inputStyle = _text(16, ink, height: 1.25);

    return Scaffold(
      backgroundColor: light ? AppPalette.pearl : null,
      body: SafeArea(
        child: Column(
          children: [
            AppBackHeader(
              title: 'Change handle',
              onBack: onLeave,
              leading: SizedBox(
                width: 50,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: onLeave,
                  color: ink,
                  icon: const Icon(Icons.chevron_left, size: 22),
                ),
              ),
              titleContent: Text(
                'Change handle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(
                  22,
                  ink,
                  weight: FontWeight.w800,
                ).copyWith(letterSpacing: -0.4),
              ),
              verticalPadding: 14,
              dividerColor: AppPostDetail.rule(context),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppAccentHeadline(
                      lead: 'Pick a new ',
                      accent: 'handle',
                      size: 28,
                      style: _text(
                        28,
                        ink,
                        weight: FontWeight.w800,
                        height: 34 / 28,
                      ).copyWith(letterSpacing: -0.7),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'People find and mention you by it.',
                      style: _text(15, muted, height: 21 / 15),
                    ),
                    const SizedBox(height: 20),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: light
                            ? AppPostDetail.repliesBackgroundLight
                            : colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'CURRENT',
                              style: _text(
                                12,
                                muted,
                                weight: FontWeight.w700,
                                height: 15 / 12,
                              ).copyWith(letterSpacing: 0.5),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '@$currentHandle',
                              style: _text(
                                16,
                                ink,
                                weight: FontWeight.w700,
                                height: 20 / 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    ExcludeSemantics(
                      child: Text(
                        'New handle',
                        style: _text(14, ink, weight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      label: 'New handle',
                      child: TextField(
                        controller: controller,
                        enabled: !state.isSaving,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.deny(RegExp(r'^@')),
                          LengthLimitingTextInputFormatter(15),
                        ],
                        style: inputStyle,
                        textAlignVertical: TextAlignVertical.center,
                        decoration: InputDecoration(
                          isDense: true,
                          filled: true,
                          fillColor: light
                              ? AppPalette.white
                              : colors.surfaceContainer,
                          constraints: const BoxConstraints(minHeight: 52),
                          contentPadding: const EdgeInsetsDirectional.fromSTEB(
                            16,
                            16,
                            14,
                            16,
                          ),
                          border: outline,
                          enabledBorder: outline,
                          disabledBorder: outline,
                          focusedBorder: outline.copyWith(
                            borderSide: BorderSide(
                              color: rejected ? error : accent,
                              width: 2,
                            ),
                          ),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 30,
                          ),
                          prefixIcon: ExcludeSemantics(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              widthFactor: 1,
                              heightFactor: 1,
                              child: Text(
                                '@',
                                style: inputStyle.copyWith(color: muted),
                              ),
                            ),
                          ),
                          suffixIcon: available
                              ? Icon(Icons.check, color: accent, size: 20)
                              : check == HandleCheckStatus.checking
                              ? const ExcludeSemantics(
                                  child: _StatusIcon(
                                    status: HandleCheckStatus.checking,
                                  ),
                                )
                              : null,
                        ),
                        onChanged: onChanged,
                        onSubmitted: (_) => onSave?.call(),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        status,
                        style: _text(
                          13,
                          available
                              ? accent
                              : rejected
                              ? error
                              : muted,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ),
                    suggestions,
                    const SizedBox(height: 20),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: light
                            ? AppPalette.warningSurfaceLight
                            : colors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 18,
                              color: context.appColors.warning,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'You can change your handle once every 7 days. '
                                'Your old handle may be taken by someone else.',
                                style: _text(13, warningInk, height: 19 / 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 54),
                      child: AppPillButton(
                        label: 'Cancel',
                        size: AppButtonSize.large,
                        variant: AppButtonVariant.outline,
                        onPressed: onLeave,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppPillButton(
                      label: 'Save',
                      size: AppButtonSize.large,
                      variant: AppButtonVariant.navy,
                      disabledFill: light ? AppPostDetail.ruleLight : null,
                      busy: state.isSaving,
                      busySemanticsLabel: 'Saving',
                      onPressed: onSave,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _text(
    double size,
    Color color, {
    FontWeight weight = FontWeight.w400,
    double height = 1.2,
  }) => TextStyle(
    fontFamily: AppFonts.body,
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
  );
}
