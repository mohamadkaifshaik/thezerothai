import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../domain/media_feature_flag.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// Opens the image description (alt text) editor: a full-screen route below
/// [AppBreakpoints.mobile] wide, a centred dialog above (the same split as
/// the Schedule dialog). Returns the text to keep on Save, or null when the
/// editor is cancelled or dismissed (nothing changes then). The caller writes
/// the result into its attachment state.
Future<String?> showAltTextEditor(
  BuildContext context, {
  required String initial,
  Uint8List? preview,
}) {
  final view = AltTextEditorView(initial: initial, preview: preview);
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
    return Navigator.of(context).push(
      MaterialPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(body: SafeArea(child: view)),
      ),
    );
  }
  return showAppMaterialDialog<String>(
    context: context,
    maxWidth: 440,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: view,
      ),
    ),
  );
}

/// The content of the editor: Cancel, the "Description" title and a Save pill
/// ([AppBackHeader]); the image preview; the description field with a
/// [CharacterCounter] against [kMaxAltTextLength] counted in code points (the
/// unit `AttachmentsCubit.setAltText` clips to). Over the limit the counter
/// turns red and Save is off; an empty description is valid (it clears the
/// text). Scrolls, so it fits any text scale.
class AltTextEditorView extends StatefulWidget {
  const AltTextEditorView({super.key, required this.initial, this.preview});

  final String initial;

  /// The thumbnail of the image being described (null: no preview shown).
  final Uint8List? preview;

  /// Tallest the preview grows (dp).
  static const double previewMaxHeight = 200;

  @override
  State<AltTextEditorView> createState() => _AltTextEditorViewState();
}

class _AltTextEditorViewState extends State<AltTextEditorView> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Back and a tap beside the dialog are easily done by accident, so they
  /// ask before they drop the text. The close button says what it does.
  Future<void> _askToLeave() async {
    final discard = await showAppDiscardConfirm(
      context,
      message: 'Your description will not be saved.',
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) {
        final remaining = kMaxAltTextLength - value.text.runes.length;
        final form = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppBackHeader(
              title: 'Description',
              close: true,
              onBack: () => Navigator.of(context).pop(),
              actions: [
                AppPillButton(
                  label: 'Save',
                  compact: true,
                  onPressed: remaining < 0
                      ? null
                      : () => Navigator.of(context).pop(_controller.text),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (preview != null) ...[
                      Semantics(
                        image: true,
                        label: 'Photo being described',
                        excludeSemantics: true,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxHeight: AltTextEditorView.previewMaxHeight,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(
                              AppRadius.thumb,
                            ),
                            child: Image.memory(
                              preview,
                              fit: BoxFit.contain,
                              cacheWidth:
                                  (AltTextEditorView.previewMaxHeight *
                                          MediaQuery.devicePixelRatioOf(
                                            context,
                                          ))
                                      .ceil(),
                              errorBuilder: (_, _, _) => DzIcon(
                                DzIcons.image,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    AppTextField(
                      label: 'Description',
                      controller: _controller,
                      autofocus: true,
                      minLines: 3,
                      maxLines: 6,
                      textCapitalization: TextCapitalization.sentences,
                      hint: 'Describe the photo for people who cannot see it',
                      error: remaining < 0
                          ? 'At most $kMaxAltTextLength characters.'
                          : null,
                      limit: kMaxAltTextLength,
                      remaining: remaining,
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
        return PopScope(
          canPop: value.text == widget.initial,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_askToLeave());
          },
          child: form,
        );
      },
    );
  }
}
