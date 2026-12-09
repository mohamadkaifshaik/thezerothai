import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/layout/tablet_modal.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../data/image/image_picker_service.dart';
import '../../data/image/image_processor_factory.dart';
import '../../data/image/photo_gallery.dart';
import '../../data/video/video_source.dart';
import '../../domain/edit_layer.dart';
import '../../domain/image_preflight.dart';
import '../../domain/image_processor.dart';
import '../../domain/photo_edit.dart';
import '../../domain/processing_cancellation.dart';
import '../../domain/video_edit.dart';
import 'photo_editor/editor_chrome.dart';
import 'photo_editor/editor_shell.dart' show confirmDiscardEdits;
import 'photo_editor.dart';
import 'photo_editor/text_mode.dart';
import 'video_editor/video_settings_sheet.dart';
import 'video_editor/video_stage.dart';
import 'video_editor/video_timeline.dart';

/// A cover picture after the photo editor: the flattened [image] and the
/// [edit] that made it.
typedef EditedCover = ({Uint8List image, PhotoEdit edit});

/// Opens the photo editor on a cover picture; null when it was cancelled.
typedef CoverEditor = Future<EditedCover?> Function(
  BuildContext context,
  Uint8List source,
  PhotoEdit edit,
);

/// X's cover edit: the full photo editor on [source], then the edit
/// flattened into the picture that is posted.
Future<EditedCover?> editCoverInPhotoEditor(
  BuildContext context,
  Uint8List source,
  PhotoEdit edit,
) async {
  final result = await showPhotoEditor(
    context,
    source: source,
    initialEdit: edit,
  );
  if (result == null) return null;
  if (result.edit == PhotoEdit.none) {
    return (image: source, edit: PhotoEdit.none);
  }
  final flat = await createPlatformImageProcessor().process(
    source,
    ImagePurpose.post,
    edit: result.edit,
  );
  return (image: flat.fullBytes, edit: result.edit);
}

/// The longest clip that can be posted.
const kMaxPostedVideo = Duration(minutes: 5);

/// Opens X's `Edit video` screen on the clip at [path]: a full-screen sheet
/// on a phone, a dialog on the tablet and desktop layouts.
///
/// [initial] restores an earlier edit (its times refer to the same clip).
/// Next returns the project. When [opening] (the editor opened right after
/// the pick), Next always returns it, and ✕ keeps the clip as picked:
/// [uneditedVideo] (null when it is too long to post unedited). Otherwise
/// Next returns null when nothing changed, and ✕ returns null.
Future<VideoProject?> showVideoEditor(
  BuildContext context,
  String path,
  VideoProject? initial, {
  bool opening = false,
  int savedLabels = 0,
  Future<List<VideoCaption>> Function(Uint8List, String)? transcribe,
  Future<void> Function(VideoProject)? onSaveCopy,
  VideoPlayerController Function(String path)? player,
  Future<List<Uint8List>> Function(String path, Duration length, int count)?
  filmstrip,
  Future<Uint8List?> Function(String path, Duration at)? frameAt,
  CoverEditor? editCover,
}) {
  final inDialog = TabletModalHost.of(context) != null;
  return showAppSheet<VideoProject>(
    context: context,
    semanticLabel: 'Edit video',
    // A drag on the video or the strip must never pull the sheet down.
    enableDrag: false,
    material: const MaterialSheetOptions(
      isScrollControlled: true,
      showDragHandle: false,
      useSafeArea: true,
      useRootNavigator: true,
    ),
    tabletDialogMaxWidth: 720,
    builder: (_) => VideoEditorView(
      path: path,
      initial: initial,
      opening: opening,
      savedLabels: savedLabels,
      transcribe: transcribe,
      onSaveCopy: onSaveCopy,
      player: player ?? pickedVideoController,
      filmstrip: filmstrip ?? videoFilmstrip,
      frameAt: frameAt ?? videoFrameAt,
      editCover: editCover ?? editCoverInPhotoEditor,
      expand: !inDialog,
    ),
  );
}

/// The tools that take over the screen.
enum _Tool {
  trim('Trim'),
  captions('Captions'),
  text('Text'),
  cover('Cover');

  const _Tool(this.title);
  final String title;
}

/// The editor's route content (see [showVideoEditor]).
class VideoEditorView extends StatefulWidget {
  const VideoEditorView({
    super.key,
    required this.path,
    this.initial,
    this.opening = false,
    this.savedLabels = 0,
    this.transcribe,
    this.onSaveCopy,
    required this.player,
    required this.filmstrip,
    required this.frameAt,
    required this.editCover,
    this.expand = false,
  });

  final String path;
  final VideoProject? initial;
  final bool opening;
  final int savedLabels;
  final Future<List<VideoCaption>> Function(Uint8List, String)? transcribe;
  final Future<void> Function(VideoProject)? onSaveCopy;
  final VideoPlayerController Function(String path) player;
  final Future<List<Uint8List>> Function(String, Duration, int) filmstrip;

  /// The clip's frame at a time, as an image (the cover the photo editor
  /// opens on); null when it cannot be read.
  final Future<Uint8List?> Function(String path, Duration at) frameAt;
  final CoverEditor editCover;

  /// Fill the height the host gives (the phone sheet); else a fixed height.
  final bool expand;

  @override
  State<VideoEditorView> createState() => _VideoEditorViewState();
}

class _VideoEditorViewState extends State<VideoEditorView> {
  late final VideoPlayerController _player = widget.player(widget.path)
    ..addListener(_onPlayback);
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// The edit so far; null until the clip has loaded.
  VideoProject? _project;

  /// The edit as the editor opened it: Next or ✕ compare against it.
  VideoProject? _opened;

  /// The open tool, and the edit as it was when the tool opened (Cancel).
  _Tool? _tool;
  VideoProject? _toolStart;

  List<Uint8List> _frames = const [];
  bool _failed = false;
  bool _canSave = false;

  /// Captions or Save is running: the rest waits.
  bool _busy = false;
  String? _progress;
  String _language = 'en-US';
  ProcessingCancellation? _captionWork;

  static const _languages = [
    ('en-US', 'English (US)'),
    ('en-IN', 'English (India)'),
    ('hi-IN', 'Hindi'),
    ('te-IN', 'Telugu'),
    ('ta-IN', 'Tamil'),
    ('es-ES', 'Spanish'),
    ('fr-FR', 'French'),
  ];

  Duration get _duration => _player.value.duration;

  bool get _tooLong {
    final range = _project?.range;
    return range != null && range.end - range.start > kMaxPostedVideo;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    if (widget.onSaveCopy != null) {
      unawaited(
        canSavePhotoToGallery().then((ok) {
          if (mounted && ok) setState(() => _canSave = true);
        }, onError: (Object _) {}),
      );
    }
  }

  Future<void> _load() async {
    try {
      await _player.initialize();
      if (!mounted) return;
      final duration = _duration;
      if (duration.inMilliseconds < 1) {
        setState(() => _failed = true);
        return;
      }
      final initial = widget.initial;
      final full = (start: Duration.zero, end: duration, muted: false);
      final range = initial != null && initial.range.end <= duration
          ? initial.range
          : full;
      final project =
          initial?.copyWith(range: range) ??
          VideoProject(range: range, labels: widget.savedLabels);
      await _player.setVolume(range.muted ? 0 : 1);
      await _player.seekTo(range.start);
      if (!mounted) return;
      setState(() {
        _project = project;
        _opened = project;
      });
      try {
        final frames = await widget.filmstrip(widget.path, duration, 10);
        if (mounted) setState(() => _frames = frames);
      } catch (_) {
        // Filmstrip is decorative; the editor remains usable without it.
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onPlayback() {
    final range = _project?.range;
    final value = _player.value;
    if (range != null && value.isPlaying && value.position >= range.end) {
      unawaited(_player.pause());
      unawaited(_player.seekTo(range.start));
    }
  }

  Future<void> _togglePlayback() async {
    final range = _project?.range;
    if (range == null) return;
    if (_player.value.isPlaying) {
      await _player.pause();
      return;
    }
    final position = _player.value.position;
    if (position < range.start || position >= range.end) {
      await _player.seekTo(range.start);
    }
    if (mounted) await _player.play();
  }

  void _toggleMute() {
    final project = _project;
    if (project == null) return;
    final r = project.range;
    setState(
      () => _project = project.copyWith(
        range: (start: r.start, end: r.end, muted: !r.muted),
      ),
    );
    unawaited(_player.setVolume(r.muted ? 1 : 0));
  }

  @override
  void dispose() {
    _captionWork?.cancel();
    _player.removeListener(_onPlayback);
    unawaited(_player.dispose());
    super.dispose();
  }

  // ---- Leaving -----------------------------------------------------------

  void _next() {
    final project = _project;
    if (project == null) {
      if (_failed && widget.opening) Navigator.of(context).pop(uneditedVideo);
      return;
    }
    if (widget.opening || project != _opened) {
      Navigator.of(context).pop(project);
    } else {
      Navigator.of(context).pop();
    }
  }

  /// ✕ and system back on the main screen: closes at once when nothing
  /// changed, else asks `Discard edits?`. A just-picked clip stays attached
  /// as picked, unless it is too long to post unedited.
  Future<void> _close() async {
    final project = _project;
    if (project != null &&
        project != _opened &&
        !await confirmDiscardEdits(context)) {
      return;
    }
    if (!mounted) return;
    _captionWork?.cancel();
    final navigator = Navigator.of(context);
    if (!widget.opening) {
      navigator.pop();
    } else if (project != null && _duration > kMaxPostedVideo) {
      navigator.pop();
    } else {
      navigator.pop(uneditedVideo);
    }
  }

  void _back() => _tool == null ? unawaited(_close()) : _cancelTool();

  // ---- Tools -------------------------------------------------------------

  void _open(_Tool tool) {
    final project = _project;
    if (project == null || _busy) return;
    unawaited(_player.pause());
    setState(() {
      _tool = tool;
      _toolStart = project;
    });
    if (tool == _Tool.cover) {
      unawaited(_player.seekTo(project.coverFrame ?? project.range.start));
    }
  }

  void _doneTool() {
    setState(() {
      _tool = null;
      _toolStart = null;
    });
    final range = _project?.range;
    if (range != null) unawaited(_player.seekTo(range.start));
  }

  void _cancelTool() {
    _captionWork?.cancel();
    final start = _toolStart;
    setState(() {
      if (start != null) _project = start;
      _tool = null;
      _toolStart = null;
    });
    if (start != null) {
      unawaited(_player.setVolume(start.range.muted ? 0 : 1));
      unawaited(_player.seekTo(start.range.start));
    }
  }

  void _setRange(VideoEdit range) {
    final project = _project;
    if (project == null) return;
    final previous = project.range;
    setState(() => _project = project.copyWith(range: range));
    // Show the frame at the handle being moved.
    unawaited(
      _player.seekTo(range.start != previous.start ? range.start : range.end),
    );
  }

  Future<void> _settings() async {
    final project = _project;
    if (project == null || _busy) return;
    await _player.pause();
    if (!mounted) return;
    final labels = ValueNotifier(project.labels);
    try {
      await showVideoSettingsSheet(context, labels);
    } finally {
      final current = _project;
      if (mounted && current != null) {
        setState(() => _project = current.copyWith(labels: labels.value));
      }
      labels.dispose();
    }
  }

  Future<void> _save() async {
    final project = _project;
    final save = widget.onSaveCopy;
    if (project == null || save == null || _busy) return;
    await _player.pause();
    await _run(
      () => save(project),
      progress: 'Saving video…',
      success: 'Video saved to gallery',
      failure: 'Could not save the video to your gallery.',
    );
  }

  /// Runs [action] with the editor busy, then shows how it went.
  Future<void> _run(
    Future<void> Function() action, {
    required String failure,
    String? progress,
    String? success,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = progress;
    });
    String? message = success;
    try {
      await action();
    } on ImageProcessingCancelled {
      message = null;
    } catch (error) {
      message = switch (error) {
        FormatException(:final message) => message,
        AppException(:final message) => message,
        _ => failure,
      };
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
    if (mounted && message != null) _say(message);
  }

  void _say(String message) => _messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  // ---- Captions ----------------------------------------------------------

  Future<void> _generateCaptions() async {
    final project = _project;
    final transcribe = widget.transcribe;
    if (project == null || transcribe == null || _busy) return;
    final range = project.range;
    final language = _language;
    final cancellation = ProcessingCancellation();
    _captionWork = cancellation;
    await _run(
      () async {
        final windows = captionWindows(range);
        final chunks = await extractCaptionSegments(
          widget.path,
          windows,
          cancellation,
        );
        final captions = <VideoCaption>[];
        for (final (i, window) in windows.indexed) {
          cancellation.throwIfCancelled();
          if (mounted) {
            setState(
              () => _progress =
                  'Transcribing audio ${i + 1} of ${windows.length}…',
            );
          }
          final result = await cancellation.guard(
            transcribe(chunks[i], language),
          );
          final limit = window.start + window.length;
          for (final cue in result) {
            final start = window.start + cue.start;
            final end = window.start + cue.end;
            if (start < limit && end > start) {
              captions.add((
                start: start,
                end: end > limit ? limit : end,
                text: cue.text,
              ));
            }
          }
        }
        if (captions.isEmpty) {
          throw const FormatException('No speech was detected.');
        }
        final current = _project;
        if (mounted &&
            current != null &&
            identical(_captionWork, cancellation)) {
          setState(
            () => _project = current.copyWith(
              captions: List.unmodifiable(captions),
            ),
          );
        }
      },
      progress: 'Preparing audio…',
      failure: 'Caption generation failed. Try again.',
      success: 'Captions generated',
    );
    if (identical(_captionWork, cancellation)) _captionWork = null;
  }

  Future<void> _importCaptions() async {
    await _run(() async {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'Captions',
            extensions: ['srt', 'vtt'],
            mimeTypes: ['application/x-subrip', 'text/vtt', 'text/plain'],
            uniformTypeIdentifiers: ['public.text'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 64 * 1024) {
        throw const FormatException('Choose a caption file under 64 KiB.');
      }
      final cues = parseVideoCaptions(utf8.decode(await file.readAsBytes()));
      final duration = _duration;
      if (!cues.any((cue) => cue.start < duration)) {
        throw const FormatException('The captions start after the video ends.');
      }
      final current = _project;
      if (mounted && current != null) {
        setState(
          () => _project = current.copyWith(
            captions: List.unmodifiable(
              cues.where((cue) => cue.start < duration),
            ),
          ),
        );
      }
    }, failure: 'Could not import the captions.');
  }

  static String _time(Duration value) =>
      '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}.'
      '${value.inMilliseconds % 1000 ~/ 100}';

  Future<void> _reviewCaptions() async {
    await _player.pause();
    final captions = _project?.captions ?? const [];
    if (!mounted || captions.isEmpty) return;
    final index = await showAppMaterialDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Review captions'),
        content: SizedBox(
          width: 440,
          height: MediaQuery.sizeOf(context).height * .45,
          child: ListView.builder(
            itemCount: captions.length,
            itemBuilder: (context, index) {
              final cue = captions[index];
              return ListTile(
                title: Text(cue.text),
                subtitle: Text('${_time(cue.start)} – ${_time(cue.end)}'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => Navigator.pop(context, index),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || index == null) return;
    final cue = captions[index];
    var edited = cue.text;
    final text = await showAppMaterialDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit caption'),
        content: TextFormField(
          initialValue: edited,
          autofocus: true,
          maxLength: 240,
          maxLines: 4,
          onChanged: (value) => edited = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, edited.trim()),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    final current = _project;
    if (!mounted || text == null || current == null) return;
    final updated = [...current.captions];
    if (text.isEmpty) {
      updated.removeAt(index);
    } else {
      updated[index] = (start: cue.start, end: cue.end, text: text);
    }
    setState(
      () => _project = current.copyWith(captions: List.unmodifiable(updated)),
    );
  }

  // ---- Cover -------------------------------------------------------------

  Future<void> _uploadCover() async {
    await _run(() async {
      final images = await PlatformImagePickerService().pickImages(limit: 1);
      if (images.isEmpty || !mounted) return;
      preflightImage(images.single);
      // Upright and at most the photo size, as the photo editor expects its
      // source (the same preparation as an attached photo's preview).
      final upright = (await createPlatformImageProcessor().process(
        images.single,
        ImagePurpose.post,
      )).fullBytes;
      final current = _project;
      if (current == null || !mounted) return;
      setState(
        () => _project = current.copyWith(
          coverImage: () => upright,
          coverSource: () => upright,
          coverEdit: () => null,
          coverFrame: () => null,
        ),
      );
    }, failure: 'Could not open that cover image.');
  }

  void _chooseCoverFrame(Duration at) {
    final current = _project;
    if (current == null) return;
    setState(
      () => _project = current.copyWith(
        coverFrame: () => at,
        coverImage: () => null,
        coverSource: () => null,
        coverEdit: () => null,
      ),
    );
    unawaited(_player.seekTo(at));
  }

  /// Opens the cover (the uploaded image, or the chosen frame) in the photo
  /// editor; its result becomes the posted cover, and stays editable.
  Future<void> _editCover() async {
    final start = _project;
    if (start == null) return;
    Uint8List? source = start.coverSource;
    if (source == null) {
      await _run(() async {
        source = await widget.frameAt(
          widget.path,
          start.coverFrame ?? start.range.start,
        );
        if (source == null) {
          throw const FormatException("Couldn't open this frame. Try another.");
        }
      }, failure: "Couldn't open this frame. Try another.");
    }
    final picture = source;
    if (picture == null || !mounted || _project != start) return;
    final uploaded = start.coverSource != null && start.coverFrame == null;
    await _run(() async {
      final edited = await widget.editCover(
        context,
        picture,
        start.coverEdit ?? PhotoEdit.none,
      );
      if (edited == null || !mounted || _project != start) return;
      final plain = edited.edit == PhotoEdit.none;
      setState(
        () => _project = plain && !uploaded
            // A frame with every edit undone is the frame again.
            ? start.copyWith(
                coverImage: () => null,
                coverSource: () => null,
                coverEdit: () => null,
              )
            : start.copyWith(
                coverImage: () => edited.image,
                coverSource: () => picture,
                coverEdit: () => plain ? null : edited.edit,
                // An edited frame keeps which frame it was.
                coverFrame: () =>
                    uploaded ? null : start.coverFrame ?? start.range.start,
              ),
      );
    }, failure: "Couldn't apply the cover edits. Try again.");
  }

  // ---- Text --------------------------------------------------------------

  void _setOverlay(TextLayer? overlay) {
    final current = _project;
    if (current == null) return;
    setState(() => _project = current.copyWith(overlay: () => overlay));
  }

  // ---- Layout ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final body = PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
          backgroundColor: EditorColors.background,
          resizeToAvoidBottomInset: false,
          body: _tool == _Tool.text ? _textMode() : _screen(context),
        ),
      ),
    );
    final themed = Theme(
      data: buildAppTheme(brightness: Brightness.dark),
      child: Material(type: MaterialType.transparency, child: body),
    );
    final media = MediaQuery.sizeOf(context);
    return ColoredBox(
      color: EditorColors.background,
      child: widget.expand
          ? Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: SizedBox(height: media.height, child: themed),
              ),
            )
          : SizedBox(height: math.min(760, media.height * 0.9), child: themed),
    );
  }

  Widget _textMode() {
    final project = _project!;
    return TextMode.over(
      initial: project.overlay,
      canvas: (context, field) => VideoStage(
        player: _player,
        captions: project.captions,
        controls: field,
      ),
      onText: (text) {
        _setOverlay(text);
        _doneTool();
      },
      onCancel: _cancelTool,
    );
  }

  Widget _screen(BuildContext context) {
    final project = _project;
    final tool = _tool;
    final changedInTool = tool != null && project != _toolStart;
    final canNext =
        !_busy &&
        ((project != null && !_tooLong) || (_failed && widget.opening));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorTopBar(
          leading: [
            if (tool == null)
              EditorRoundButton(
                icon: Icons.close,
                label: 'Cancel',
                onPressed: _close,
              )
            else if (changedInTool)
              _DarkPill(label: 'Cancel', onPressed: _cancelTool),
          ],
          title: tool?.title ?? 'Edit video',
          actionLabel: tool == null ? 'Next' : 'Done',
          onAction: tool == null
              ? (canNext ? _next : null)
              : (_busy ? null : _doneTool),
        ),
        Expanded(child: _stage(project)),
        if (project != null && _tooLong)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Trim the video to 5 minutes or less to post it.',
                textAlign: TextAlign.center,
                style: TextStyle(color: EditorColors.label, fontSize: 14),
              ),
            ),
          ),
        if (project != null) ..._controls(project, tool),
      ],
    );
  }

  Widget _stage(VideoProject? project) {
    if (_failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'This video could not be opened for editing.',
            textAlign: TextAlign.center,
            style: TextStyle(color: EditorColors.onButton, fontSize: 16),
          ),
        ),
      );
    }
    if (project == null) {
      return const Center(
        child: CircularProgressIndicator(color: EditorColors.onButton),
      );
    }
    final onMain = _tool == null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: VideoStage(
        player: _player,
        overlay: project.overlay,
        captions: project.captions,
        cover: _tool == _Tool.cover ? project.coverImage : null,
        onOverlayChanged: onMain && !_busy ? _setOverlay : null,
        onEditOverlay: onMain && !_busy ? () => _open(_Tool.text) : null,
      ),
    );
  }

  List<Widget> _controls(VideoProject project, _Tool? tool) {
    final duration = _duration;
    return [
      if (tool != _Tool.cover) _playbackRow(project),
      Padding(
        padding: EdgeInsets.fromLTRB(
          tool == _Tool.trim ? 16 : 36,
          4,
          tool == _Tool.trim || tool == _Tool.cover ? 16 : 36,
          8,
        ),
        child: switch (tool) {
          _Tool.trim => TrimStrip(
            frames: _frames,
            range: project.range,
            duration: duration,
            onChanged: _setRange,
            onChangeStart: () => unawaited(_player.pause()),
            onChangeEnd: (_) =>
                unawaited(_player.seekTo(_project!.range.start)),
          ),
          _Tool.cover => Row(
            children: [
              Expanded(
                child: CoverStrip(
                  frames: _frames,
                  frame: project.coverFrame ?? project.range.start,
                  range: project.range,
                  duration: duration,
                  onChanged: _busy ? null : _chooseCoverFrame,
                ),
              ),
              const SizedBox(width: 12),
              _UploadCoverButton(onPressed: _busy ? null : _uploadCover),
            ],
          ),
          _ => ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: _player,
            builder: (context, value, _) => PlaybackStrip(
              frames: _frames,
              position: value.position,
              duration: duration,
              onSeek: _busy ? null : (at) => unawaited(_player.seekTo(at)),
            ),
          ),
        },
      ),
      if (tool == _Tool.cover)
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            _DarkPill(
              label: 'Edit cover',
              onPressed: _busy ? null : _editCover,
            ),
            if (project.coverImage != null)
              _DarkPill(
                label: 'Use a video frame',
                onPressed: _busy
                    ? null
                    : () => _chooseCoverFrame(
                        project.coverFrame ?? project.range.start,
                      ),
              ),
          ],
        ),
      if (tool == _Tool.captions)
        _captionsPanel(project)
      else if (tool != _Tool.cover)
        _toolRow(tool),
      if (_progress case final progress? when tool != _Tool.captions)
        _progressLine(progress),
      const SizedBox(height: 8),
    ];
  }

  Widget _playbackRow(VideoProject project) =>
      ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: _player,
        builder: (context, value, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: value.isPlaying ? 'Pause' : 'Play',
              iconSize: 32,
              color: EditorColors.onButton,
              icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: _busy ? null : _togglePlayback,
            ),
            const SizedBox(width: 24),
            IconButton(
              tooltip: project.range.muted ? 'Unmute' : 'Mute',
              iconSize: 28,
              color: EditorColors.onButton,
              icon: Icon(
                project.range.muted
                    ? Icons.volume_off_outlined
                    : Icons.volume_up_outlined,
              ),
              onPressed: _busy ? null : _toggleMute,
            ),
          ],
        ),
      );

  Widget _toolRow(_Tool? open) {
    final enabled = !_busy;
    Widget button(
      IconData icon,
      String label,
      VoidCallback onPressed, {
      bool selected = false,
    }) => Expanded(
      child: Center(
        child: EditorToolButton(
          icon: icon,
          label: label,
          selected: selected,
          onPressed: enabled && (open == null || selected) ? onPressed : null,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Row(
        children: [
          button(
            Icons.content_cut,
            'Trim',
            open == _Tool.trim ? _doneTool : () => _open(_Tool.trim),
            selected: open == _Tool.trim,
          ),
          button(
            Icons.closed_caption_outlined,
            'Captions',
            () => _open(_Tool.captions),
          ),
          button(Icons.text_fields, 'Text', () => _open(_Tool.text)),
          button(
            Icons.add_photo_alternate_outlined,
            'Cover',
            () => _open(_Tool.cover),
          ),
          button(Icons.sell_outlined, 'Settings', _settings),
          if (_canSave) button(Icons.download_outlined, 'Save', _save),
        ],
      ),
    );
  }

  Widget _progressLine(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
    child: Column(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            text,
            style: const TextStyle(color: EditorColors.label, fontSize: 14),
          ),
        ),
        const SizedBox(height: 6),
        const LinearProgressIndicator(
          color: EditorColors.onButton,
          backgroundColor: EditorColors.button,
        ),
      ],
    ),
  );

  Widget _captionsPanel(VideoProject project) {
    final transcribe = widget.transcribe;
    final count = project.captions.length;
    final language = _languages.firstWhere((l) => l.$1 == _language).$2;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_progress case final progress?)
            _progressLine(progress)
          else
            Semantics(
              liveRegion: true,
              child: Text(
                count == 0
                    ? (transcribe != null
                          ? 'Generate captions from what is said, or import a caption file.'
                          : 'Import a caption file (SRT or WebVTT).')
                    : count == 1
                    ? '1 caption'
                    : '$count captions',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: EditorColors.onButton,
                  fontSize: 16,
                ),
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (transcribe != null)
                PopupMenuButton<String>(
                  tooltip: 'Spoken language',
                  enabled: !_busy,
                  initialValue: _language,
                  onSelected: (code) => setState(() => _language = code),
                  itemBuilder: (_) => [
                    for (final (code, name) in _languages)
                      PopupMenuItem(value: code, child: Text(name)),
                  ],
                  child: _DarkPill(
                    label: language,
                    icon: Icons.arrow_drop_down,
                    trailingIcon: true,
                  ),
                ),
              _DarkPill(
                label: count == 0 ? 'Import file' : 'Replace',
                icon: Icons.upload_file_outlined,
                onPressed: _busy ? null : _importCaptions,
              ),
              if (count > 0) ...[
                _DarkPill(
                  label: 'Review',
                  icon: Icons.edit_outlined,
                  onPressed: _busy ? null : _reviewCaptions,
                ),
                _DarkPill(
                  label: 'Remove',
                  icon: Icons.delete_outline,
                  onPressed: _busy
                      ? null
                      : () => setState(
                          () => _project = project.copyWith(captions: const []),
                        ),
                ),
              ],
            ],
          ),
          if (transcribe != null) ...[
            const SizedBox(height: 12),
            _WhitePill(
              label: 'Generate captions',
              icon: Icons.closed_caption_outlined,
              onPressed: _busy ? null : _generateCaptions,
            ),
          ],
        ],
      ),
    );
  }
}

/// A dark grey pill (X's Cancel and the secondary actions).
class _DarkPill extends StatelessWidget {
  const _DarkPill({
    required this.label,
    this.onPressed,
    this.icon,
    this.trailingIcon = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// The icon after the label (a menu's arrow); a pill with an icon after
  /// it and no [onPressed] is a menu's face, drawn enabled.
  final bool trailingIcon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null || trailingIcon;
    final colour = EditorColors.onButton.withValues(alpha: enabled ? 1 : 0.4);
    final iconWidget = icon == null
        ? null
        : Icon(icon, size: 20, color: colour);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconWidget != null && !trailingIcon) ...[
          iconWidget,
          const SizedBox(width: 6),
        ],
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: colour,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (iconWidget != null && trailingIcon) ...[
          const SizedBox(width: 2),
          iconWidget,
        ],
      ],
    );
    final pill = Material(
      color: EditorColors.button,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(widthFactor: 1, child: content),
          ),
        ),
      ),
    );
    // A menu's face takes its semantics from the menu button around it.
    if (trailingIcon && onPressed == null) return pill;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: pill,
    );
  }
}

/// X's wide white action (`Generate captions`).
class _WhitePill extends StatelessWidget {
  const _WhitePill({required this.label, required this.icon, this.onPressed});

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: enabled ? EditorColors.onButton : EditorColors.disabledPill,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: SizedBox(
            height: 56,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: EditorColors.background),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: const TextStyle(
                    color: EditorColors.background,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cover's `Upload new` square beside the strip.
class _UploadCoverButton extends StatelessWidget {
  const _UploadCoverButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Upload new',
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        label: 'Upload new cover',
        excludeSemantics: true,
        child: Material(
          color: EditorColors.onButton,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onPressed,
            child: const SizedBox(
              width: kFilmstripHeight,
              height: kFilmstripHeight,
              child: Icon(
                Icons.add_photo_alternate_outlined,
                color: EditorColors.background,
                size: 28,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
