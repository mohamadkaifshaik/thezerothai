import 'dart:typed_data';

import 'package:blurhash_dart/blurhash_dart.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_images.dart';

/// The chat images service when this build has it and the `chat_media` flag
/// is on for the caller (watched: the attach button follows the flag).
ChatImages? watchChatImages(BuildContext context) {
  // No service in this build (no vault support): no photos, and the flag
  // is not asked.
  final images = maybeChatImages(context);
  if (images == null) return null;
  final on = context.select(
    (OnboardingBloc? b) =>
        b?.state.enabledFeatures.contains(kFeatureChatMedia) ?? false,
  );
  return on ? images : null;
}

/// The chat images service above [context], or null when there is none.
ChatImages? maybeChatImages(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatImages>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// Copy of the image flow.
abstract final class ChatImageCopy {
  static const attach = 'Send photos';
  static const sending = 'Sending photo…';
  static const failed = "Couldn't send the photo. Try again.";
  static const unsupported = "Can't use this photo.";
  static const encryptedOnly = kPhotosEncryptedOnly;
  static const expired = 'Photo no longer available';
  static const damaged = "Couldn't load photo";
  static const label = 'Photo';
  static const close = 'Close photo';
  static const tapToView = 'Tap to view';
}

/// The edge box an image takes in a bubble: its own aspect ratio inside
/// [maxWidth] x [maxHeight]; a square when its size is unknown.
Size chatImageBox(int width, int height, double maxWidth, double maxHeight) {
  if (width <= 0 || height <= 0) return Size.square(maxWidth * 0.75);
  final ratio = width / height;
  var w = maxWidth;
  var h = w / ratio;
  if (h > maxHeight) {
    h = maxHeight;
    w = h * ratio;
  }
  // Very thin images keep a usable tap target.
  return Size(w.clamp(96.0, maxWidth), h.clamp(96.0, maxHeight));
}

final _blurCache = <String, Uint8List?>{};

/// A small PNG of [hash] (null when it does not decode); remembered.
Uint8List? blurhashPng(String hash) {
  if (hash.isEmpty) return null;
  return _blurCache.putIfAbsent(hash, () {
    try {
      final image = BlurHash.decode(hash).toImage(24, 24);
      return Uint8List.fromList(img.encodePng(image));
    } on Object {
      return null;
    }
  });
}

/// An encrypted image inside a message bubble: its BlurHash at once, the
/// opened photo when it arrives, a tap opens it full screen.
class ChatImageView extends StatefulWidget {
  const ChatImageView({
    super.key,
    required this.scope,
    required this.media,
    this.maxWidth = 260,
    this.maxHeight = 320,
    this.autoLoad = true,
    this.messageId = '',
    this.uploading = false,
    this.progress,
  });

  final ChatScope scope;
  final pb.MessageMedia media;
  final double maxWidth;
  final double maxHeight;

  /// False: the photo loads only when tapped (a message request's).
  final bool autoLoad;

  /// The message the photo belongs to: a download is kept on this device for
  /// it. '' when it has none (yet).
  final String messageId;

  /// An own photo on its way up; [progress] from 0 to 1 where it is known.
  final bool uploading;
  final double? progress;

  static const imageKey = ValueKey('chat-image');

  @override
  State<ChatImageView> createState() => _ChatImageViewState();
}

class _ChatImageViewState extends State<ChatImageView> {
  Uint8List? _bytes;
  String? _error;
  ChatImages? _images;
  bool _loading = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_images != null) return;
    _images = maybeChatImages(context);
    final hit = _images?.cached(widget.media);
    if (hit != null) {
      _bytes = hit;
    } else if (widget.autoLoad) {
      _load();
    }
  }

  @override
  void didUpdateWidget(ChatImageView old) {
    super.didUpdateWidget(old);
    if (old.media.objectId != widget.media.objectId) {
      _bytes = _images?.cached(widget.media);
      _error = null;
      _loading = false;
      if (_bytes == null && widget.autoLoad) _load();
    }
  }

  Future<void> _load() async {
    final images = _images;
    if (images == null) {
      _error = ChatImageCopy.damaged;
      return;
    }
    if (_loading) return;
    _loading = true;
    if (mounted && _error != null) setState(() => _error = null);
    final media = widget.media;
    Uint8List? bytes;
    String? error;
    try {
      bytes = await images.open(
        widget.scope,
        media,
        messageId: widget.messageId,
      );
    } on ChatImageException catch (e) {
      error = e.message == kChatFileExpired
          ? ChatImageCopy.expired
          : ChatImageCopy.damaged;
    } on Object {
      error = ChatImageCopy.damaged;
    }
    // The view may show another photo by now (didUpdateWidget): its own load
    // owns the state.
    if (!mounted || widget.media.objectId != media.objectId) return;
    setState(() {
      _loading = false; // a tap can load again after a failure
      _bytes = bytes;
      _error = error;
    });
  }

  /// Whether a tap loads the photo again (an expired one is gone for good).
  bool get _canRetry => _error != null && _error != ChatImageCopy.expired;

  void _openFull() {
    final bytes = _bytes;
    if (bytes == null) return;
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: AppColors.photoBackground,
        pageBuilder: (_, _, _) => ChatImageViewer(bytes: bytes),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final box = chatImageBox(
      m.width,
      m.height,
      widget.maxWidth,
      widget.maxHeight,
    );
    final colors = Theme.of(context).colorScheme;
    final blur = blurhashPng(m.blurhash);
    final bytes = _bytes;
    Widget child;
    if (bytes != null) {
      child = Image.memory(
        bytes,
        key: ChatImageView.imageKey,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        width: box.width,
        height: box.height,
      );
      if (widget.uploading) {
        child = Stack(
          fit: StackFit.expand,
          children: [
            child,
            _Uploading(progress: widget.progress),
          ],
        );
      }
    } else {
      child = Stack(
        fit: StackFit.expand,
        children: [
          if (blur != null)
            Image.memory(blur, fit: BoxFit.cover, gaplessPlayback: true)
          else
            ColoredBox(color: colors.surfaceContainerHighest),
          Center(
            child: !_loading && _error == null
                ? _TapToView(onTap: _load)
                : _error == null
                ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurface),
                    ),
                  ),
          ),
        ],
      );
    }
    return Semantics(
      image: true,
      label: ChatImageCopy.label,
      button: bytes != null || _canRetry,
      child: MouseRegion(
        // A pointer shows it can be tapped (web and desktop).
        cursor: bytes != null || _canRetry
            ? SystemMouseCursors.click
            : MouseCursor.defer,
        child: GestureDetector(
          onTap: bytes != null ? _openFull : (_canRetry ? _load : null),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.tile),
            child: SizedBox(width: box.width, height: box.height, child: child),
          ),
        ),
      ),
    );
  }
}

/// A full-screen photo: pinch to zoom, tap Close or swipe back to leave.
class ChatImageViewer extends StatelessWidget {
  const ChatImageViewer({super.key, required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.photoBackground,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
              ),
            ),
            PositionedDirectional(
              top: AppSpacing.sm,
              start: AppSpacing.sm,
              child: IconButton(
                tooltip: ChatImageCopy.close,
                color: AppColors.onPhotoBackground,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tap to view" over a photo that waits for a tap.
class _TapToView extends StatelessWidget {
  const _TapToView({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPillButton(
      label: ChatImageCopy.tapToView,
      icon: Icons.photo_outlined,
      variant: AppButtonVariant.white,
      compact: true,
      onPressed: onTap,
    );
  }
}

/// How far an own photo is, over it.
class _Uploading extends StatelessWidget {
  const _Uploading({required this.progress});

  final double? progress;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.photoBackground.withValues(alpha: 0.5),
          shape: BoxShape.circle,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              // All of it left, the answer has not come: it turns again.
              value: progress == null || progress! >= 1 ? null : progress,
              color: AppColors.onPhotoBackground,
              semanticsLabel: ChatImageCopy.sending,
            ),
          ),
        ),
      ),
    );
  }
}
