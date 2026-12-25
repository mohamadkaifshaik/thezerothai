import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';
import 'editor_session.dart';
import 'layer_painter.dart';

/// The visible (cropped) photo of an [EditorCanvas]. It has no semantics
/// label of its own (X's photo has none); tests find it by this key.
const kEditorPhotoKey = ValueKey('editor-photo');

/// Where the photo sits in an [EditorCanvas], for the modes' overlays.
///
/// [photoRect] is the whole rotated, UNCROPPED photo in the canvas's local
/// pixels; when the canvas shows the crop, part of it lies outside the
/// visible area. Layer points are fractions of that rect.
@immutable
class EditorViewport {
  const EditorViewport(this.photoRect);

  final Rect photoRect;

  /// The fraction of the photo under [local] (outside 0..1 off the photo).
  Offset toPhoto(Offset local) => Offset(
    (local.dx - photoRect.left) / photoRect.width,
    (local.dy - photoRect.top) / photoRect.height,
  );

  /// The local pixel of the photo fraction [p].
  Offset toLocal(LayerPoint p) => Offset(
    photoRect.left + p.x * photoRect.width,
    photoRect.top + p.y * photoRect.height,
  );

  /// The photo's shorter side in local pixels: layer sizes are fractions of
  /// it.
  double get shortSide => photoRect.shortestSide;

  /// The part of the photo [edit]'s crop shows, in local pixels.
  Rect visibleRect(PhotoEdit edit) => Rect.fromLTRB(
    photoRect.left + edit.left * photoRect.width,
    photoRect.top + edit.top * photoRect.height,
    photoRect.left + edit.right * photoRect.width,
    photoRect.top + edit.bottom * photoRect.height,
  );
}

/// The photo with its layers, fitted (contained) in the space given, black
/// around it. With [cropped] only the crop box of the edit shows; otherwise
/// the whole rotated photo. [hidden] is a layer left out (the one a mode is
/// editing; the instance in `edit.layers`). [overlay] is stacked over the
/// whole canvas with the [EditorViewport] to place its controls. [edit], when
/// given, is shown in place of the session's (a mode's working edit, such as
/// the strokes being drawn); [images], when given, are the embedded images
/// it is drawn with (a mode's images that the session has not decoded yet).
class EditorCanvas extends StatelessWidget {
  const EditorCanvas({
    super.key,
    required this.session,
    this.cropped = true,
    this.hidden,
    this.overlay,
    this.edit,
    this.images,
  });

  final EditorSession session;
  final PhotoEdit? edit;
  final LayerImages? images;
  final bool cropped;
  final EditLayer? hidden;
  final Widget Function(BuildContext, EditorViewport)? overlay;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.photoBackground,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final photo = session.photo;
          if (photo == null) return _placeholder();
          final edit = this.edit ?? session.edit;
          final painter = LayerPainter(
            photo: photo,
            edit: edit,
            images: images ?? session.images,
            mosaic: session.mosaic,
            hidden: hidden,
          );
          final full = painter.size;
          final box = cropped
              ? Rect.fromLTRB(edit.left, edit.top, edit.right, edit.bottom)
              : const Rect.fromLTRB(0, 0, 1, 1);
          return LayoutBuilder(
            builder: (context, constraints) {
              final area = constraints.biggest;
              // The visible part of the photo, contained in the area.
              final shown = Size(
                full.width * box.width,
                full.height * box.height,
              );
              final fitted = applyBoxFit(BoxFit.contain, shown, area);
              final visible = Alignment.center.inscribe(
                fitted.destination,
                Offset.zero & area,
              );
              final scale = visible.width / shown.width;
              final photoRect = Rect.fromLTWH(
                visible.left - box.left * full.width * scale,
                visible.top - box.top * full.height * scale,
                full.width * scale,
                full.height * scale,
              );
              final viewport = EditorViewport(photoRect);
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: visible,
                    child: ClipRect(
                      key: kEditorPhotoKey,
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: 0,
                        minHeight: 0,
                        maxWidth: double.infinity,
                        maxHeight: double.infinity,
                        child: Transform.translate(
                          offset: photoRect.topLeft - visible.topLeft,
                          child: CustomPaint(
                            size: photoRect.size,
                            painter: painter,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (overlay != null)
                    Positioned.fill(child: overlay!(context, viewport)),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _placeholder() {
    if (session.failed) {
      return const Center(
        child: DzIcon(
          DzIcons.image,
          color: AppColors.onPhotoBackground,
          semanticLabel: "Can't show this photo",
        ),
      );
    }
    final preview = session.preview;
    if (preview != null) {
      return Image.memory(preview, fit: BoxFit.contain, gaplessPlayback: true);
    }
    return const SizedBox.expand();
  }
}
