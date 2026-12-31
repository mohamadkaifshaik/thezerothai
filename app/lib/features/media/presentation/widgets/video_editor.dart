import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/layout/dialog_layout.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/speech/speech_access.dart';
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
import 'photo_editor/editor_controls.dart';
import 'photo_editor/editor_frame.dart';
import 'photo_editor/editor_shell.dart' show confirmDiscardEdits;
import 'photo_editor.dart';
import 'photo_editor/text_mode.dart';
import 'video_editor/captions_panel.dart';
import 'video_editor/cover_panel.dart';
import 'video_editor/speech_captions.dart';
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

/// Opens the `Edit video` screen on the clip at [path]: a full-height sheet
/// on a phone, the whole window on the tablet and desktop layouts
/// ([showEditorWindow]).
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
  Widget editor(BuildContext _) => VideoEditorView(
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
  );
  if (opensAsDialog(context)) {
    return showEditorWindow(
      context,
      semanticLabel: 'Edit video',
      builder: editor,
    );
  }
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
    builder: editor,
  );
}

/// The tools. On a phone Settings is a sheet of its own.
enum _Tool {
  trim('Trim'),
  captions('Captions'),
  text('Text'),
  cover('Cover'),
  settings('Settings');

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

  /// Keeps the picture's own state as the frame around it changes.
  final _stageKey = GlobalKey();

  /// The caption open for correction.
  int? _caption;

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

  /// This device writes captions now ([SpeechCaptions]).
  bool _listening = false;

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

  bool _enabled = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    if (!_enabled && _player.value.isPlaying) unawaited(_player.pause());
  }

  void _onPlayback() {
    if (!_enabled && _player.value.isPlaying) {
      unawaited(_player.pause());
      return;
    }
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
    if (mounted && _enabled) await _player.play();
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
    _closeCaption();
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
      _caption = null;
      _listening = false;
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

  void _say(String message) => _messenger.currentState?.showAppSnack(message);

  // ---- Captions ----------------------------------------------------------

  Future<void> _generateCaptions() async {
    _closeCaption();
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
    _closeCaption();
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

  void _setCaptions(List<VideoCaption> captions) {
    final current = _project;
    if (current == null) return;
    setState(
      () => _project = current.copyWith(captions: List.unmodifiable(captions)),
    );
  }

  /// Opens a caption for correction and shows its moment.
  void _openCaption(int index) {
    final captions = _project?.captions;
    if (captions == null || _busy || index >= captions.length) return;
    final cue = captions[index];
    if (_tool != _Tool.captions) _open(_Tool.captions);
    _closeCaption();
    unawaited(_player.pause());
    final at = _project!.captions.indexOf(cue);
    setState(() => _caption = at < 0 ? null : at);
    unawaited(_player.seekTo(cue.start));
  }

  void _typeCaption(String text) {
    final index = _caption;
    final captions = _project?.captions;
    if (index == null || captions == null) return;
    final cue = captions[index];
    _setCaptions(
      [...captions]..[index] = (start: cue.start, end: cue.end, text: text),
    );
  }

  /// Ends a correction; a caption left empty goes.
  void _closeCaption({bool remove = false}) {
    final index = _caption;
    final captions = _project?.captions;
    if (index == null || captions == null) return;
    final cue = captions[index];
    final text = cue.text.trim();
    final corrected = [...captions];
    if (remove || text.isEmpty) {
      corrected.removeAt(index);
    } else {
      corrected[index] = (start: cue.start, end: cue.end, text: text);
    }
    _caption = null;
    _setCaptions(corrected);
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
  Widget build(BuildContext context) => EditorSurface(
    child: PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ScaffoldMessenger(
        key: _messenger,
        child: Scaffold(
          backgroundColor: EditorColors.background,
          resizeToAvoidBottomInset: false,
          body: EditorHost(
            title: 'Edit video',
            onClose: (finish) {
              finish?.call();
              unawaited(_close());
            },
            toolsWith: _rail,
            onSave: !_canSave
                ? null
                : (finish) {
                    finish();
                    unawaited(_save());
                  },
            timeline: _project == null ? null : _timeline,
            child: switch (_tool) {
              null => _main(),
              _Tool.text => _textMode(),
              final tool => _toolFrame(tool),
            },
          ),
        ),
      ),
    ),
  );

  Widget _main() {
    final project = _project;
    final canNext =
        !_busy &&
        ((project != null && !_tooLong) || (_failed && widget.opening));
    return EditorLayout(
      bar: (wide) => EditorTopBar(
        leading: [
          EditorRoundButton(
            icon: DzIcons.close,
            label: 'Cancel',
            onPressed: _close,
          ),
        ],
        title: 'Edit video',
        saveAction: wide && _canSave ? _save : null,
        saveEnabled: !_busy && project != null,
        actionLabel: 'Next',
        onAction: canNext ? _next : null,
      ),
      tools: _rail(() {}),
      timeline: project == null ? null : _timeline,
      stage: _stage(project),
      panelTitle: 'This video',
      panel: (context, wide) => project == null
          ? const SizedBox.shrink()
          : wide
          ? _about(project)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._news(wide: false),
                _phonePlayback(project),
                EditorToolGrid(tools: _phoneTools()),
              ],
            ),
    );
  }

  /// The device writes the captions where it can and the flag
  /// `local_video_captions` is on; else the server does.
  Widget _captionsTool(BuildContext context, VideoProject project, bool wide) {
    CaptionsPanel panel({
      required VoidCallback? onGenerate,
      String? deviceLanguage,
      VoidCallback? onPickLanguage,
      Widget? progress,
    }) => CaptionsPanel(
      wide: wide,
      captions: project.captions,
      open: _caption,
      languageCode: _language,
      busy: _busy || _listening,
      onLanguage: (code) => setState(() => _language = code),
      onGenerate: onGenerate,
      deviceLanguage: deviceLanguage,
      onPickLanguage: onPickLanguage,
      progress: progress,
      onImport: _importCaptions,
      onRemoveAll: () {
        _caption = null;
        _setCaptions(const []);
      },
      onOpen: _openCaption,
      onText: _typeCaption,
      onClose: _closeCaption,
      onRemove: () => _closeCaption(remove: true),
    );
    Widget server() =>
        panel(onGenerate: widget.transcribe == null ? null : _generateCaptions);
    final speech = watchSpeech(context, kFeatureLocalVideoCaptions);
    if (speech == null) return server();
    return ValueListenableBuilder(
      valueListenable: speech.available,
      builder: (context, available, _) => switch (available) {
        // Not the server: the person was not told that it would be.
        null => SpeechCaptionsCheck(
          speech: speech,
          panel: (progress) => panel(onGenerate: null, progress: progress),
        ),
        false => server(),
        true => SpeechCaptions(
          speech: speech,
          path: widget.path,
          range: project.range,
          onBusy: (busy) => setState(() => _listening = busy),
          onCaptions: (captions) {
            _setCaptions(captions);
            _say('Captions generated');
          },
          panel:
              ({
                required language,
                required onPickLanguage,
                required onGenerate,
                required progress,
              }) => panel(
                deviceLanguage: language,
                onPickLanguage: onPickLanguage,
                onGenerate: () {
                  _closeCaption();
                  onGenerate();
                },
                progress: progress,
              ),
        ),
      },
    );
  }

  Widget _toolFrame(_Tool tool) {
    final project = _project!;
    return EditorFrame(
      title: tool.title,
      onCancel: _cancelTool,
      onDone: _busy || _listening ? null : _doneTool,
      timelineAcross: tool == _Tool.trim,
      stage: _stage(project),
      panel: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._news(wide: wide),
          if (!wide && tool != _Tool.cover) _phonePlayback(project),
          switch (tool) {
            _Tool.trim => _trim(project, wide),
            _Tool.captions => Builder(
              builder: (context) => _captionsTool(context, project, wide),
            ),
            _Tool.cover => _cover(project, wide),
            _Tool.settings => EditorSection(
              wide: wide,
              child: VideoContentSettings(
                bits: project.labels,
                onToggle: (bit) => setState(
                  () => _project = _project!.copyWith(
                    labels: _project!.labels ^ bit,
                  ),
                ),
              ),
            ),
            _Tool.text => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }

  Widget _textMode() {
    final project = _project!;
    return TextMode.over(
      initial: project.overlay,
      canvas: (context, field) => VideoStage(
        key: _stageKey,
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

  Widget _stage(VideoProject? project) {
    if (_failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'This video could not be opened for editing.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: EditorColors.onButton,
              fontSize: AppFontSize.row,
            ),
          ),
        ),
      );
    }
    if (project == null) {
      return const Center(
        child: AppSpinner(size: AppIconSize.xl, color: EditorColors.onButton),
      );
    }
    final onMain = _tool == null;
    return VideoStage(
      key: _stageKey,
      player: _player,
      overlay: project.overlay,
      captions: project.captions,
      cover: _tool == _Tool.cover ? project.coverImage : null,
      onOverlayChanged: onMain && !_busy ? _setOverlay : null,
      onEditOverlay: onMain && !_busy ? () => _open(_Tool.text) : null,
    );
  }

  // ---- Tool buttons ------------------------------------------------------

  static const _icons = {
    _Tool.trim: DzIcons.cut,
    _Tool.captions: DzIcons.alt,
    _Tool.text: DzIcons.text,
    _Tool.cover: DzIcons.image,
    _Tool.settings: DzIcons.tag,
  };

  /// The tools beside the picture; choosing one keeps the open one's changes
  /// ([finish]; null when they cannot be kept yet).
  List<EditorTool> _rail(VoidCallback? finish) => [
    for (final tool in _Tool.values)
      EditorTool(
        icon: _icons[tool]!,
        label: tool.title,
        selected: tool == _tool,
        onPressed: _project == null || _busy || finish == null || tool == _tool
            ? null
            : () {
                finish();
                _open(tool);
              },
      ),
  ];

  List<EditorTool> _phoneTools() => [
    for (final tool in _Tool.values)
      EditorTool(
        icon: _icons[tool]!,
        label: tool.title,
        onPressed: _busy
            ? null
            : tool == _Tool.settings
            ? _settings
            : () => _open(tool),
      ),
    if (_canSave)
      EditorTool(
        icon: DzIcons.download,
        label: 'Save',
        onPressed: _busy ? null : _save,
      ),
  ];

  // ---- Panels ------------------------------------------------------------

  /// What must be known whatever is open: a clip too long to post, and work
  /// that is running.
  List<Widget> _news({required bool wide}) => [
    if (_tooLong)
      EditorSection(
        wide: wide,
        child: Semantics(
          liveRegion: true,
          child: Text(
            'Trim the video to 5 minutes or less to post it.',
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: const TextStyle(
              color: EditorColors.label,
              fontSize: AppFontSize.label,
            ),
          ),
        ),
      ),
    if (_progress case final progress?)
      EditorSection(
        wide: wide,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                progress,
                textAlign: wide ? TextAlign.start : TextAlign.center,
                style: const TextStyle(
                  color: EditorColors.label,
                  fontSize: AppFontSize.label,
                ),
              ),
            ),
            const LinearProgressIndicator(
              color: EditorColors.accent,
              backgroundColor: EditorColors.button,
            ),
          ],
        ),
      ),
  ];

  String _kept(VideoEdit range) => range.end - range.start == _duration
      ? 'The whole video, ${videoLength(_duration)}.'
      : '${videoLength(range.end - range.start)}, from '
            '${videoMinutes(range.start)} to ${videoMinutes(range.end)}.';

  /// Beside the video between tools: what will be posted.
  Widget _about(VideoProject project) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ..._news(wide: true),
      EditorNote(
        title: 'Kept',
        text: '${_kept(project.range)} A video can be up to 5 minutes.',
      ),
      const SizedBox(height: AppSpacing.md),
      Row(
        spacing: 14,
        children: [
          SizedBox(
            width: 116,
            height: 66,
            child: CoverPreview(
              image: project.coverImage,
              at: project.coverFrame ?? project.range.start,
              duration: _duration,
              frames: _frames,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Cover',
                  style: TextStyle(
                    color: EditorColors.onButton,
                    fontSize: AppFontSize.label,
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
                Text(
                  project.coverImage != null && project.coverFrame == null
                      ? 'Your picture'
                      : 'Frame at ${videoMinutes(project.coverFrame ?? project.range.start)}',
                  style: const TextStyle(
                    color: EditorColors.hint,
                    fontSize: AppFontSize.label,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      if (project.overlay != null) ...[
        const SizedBox(height: AppSpacing.md),
        const EditorNote(
          title: 'Text on the video',
          text:
              'Drag it to move it, pinch or scroll to resize it. Drop it on '
              'the bin to remove it.',
        ),
      ],
    ],
  );

  Widget _trim(VideoProject project, bool wide) {
    final range = project.range;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditorSection(
          wide: wide,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              for (final (name, value) in [
                ('Starts', videoClock(range.start)),
                ('Ends', videoClock(range.end)),
                ('Length', videoLength(range.end - range.start)),
              ])
                Expanded(
                  child: _Reading(name: name, value: value),
                ),
            ],
          ),
        ),
        EditorHint(
          'Drag either end to choose what to keep. A video can be up to 5 '
          'minutes.',
          wide: wide,
        ),
      ],
    );
  }

  Widget _cover(VideoProject project, bool wide) {
    final at = project.coverFrame ?? project.range.start;
    final edit = EditorPill(
      label: 'Edit cover',
      icon: DzIcons.compose,
      light: true,
      onPressed: _busy ? null : _editCover,
    );
    final upload = EditorPill(
      label: 'Upload new',
      icon: DzIcons.upload,
      onPressed: _busy ? null : _uploadCover,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          EditorSection(
            wide: wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.sm,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CoverPreview(
                        image: project.coverImage,
                        at: at,
                        duration: _duration,
                        frames: _frames,
                        frameAt: (at) => widget.frameAt(widget.path, at),
                      ),
                      const Center(child: _PlayMark()),
                    ],
                  ),
                ),
                const Text(
                  'How it looks before the video plays',
                  style: TextStyle(
                    color: EditorColors.hint,
                    fontSize: AppFontSize.caption,
                  ),
                ),
              ],
            ),
          )
        else
          EditorSection(
            wide: wide,
            child: Padding(
              padding: const EdgeInsets.only(top: CoverStrip.labelRoom),
              child: _coverStrip(project),
            ),
          ),
        EditorSection(
          wide: wide,
          child: wide
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [edit, upload, ?_backToFrame(project)],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.sm,
                  children: [
                    Row(
                      spacing: AppSpacing.sm,
                      children: [
                        Expanded(child: edit),
                        Expanded(child: upload),
                      ],
                    ),
                    ?_backToFrame(project),
                  ],
                ),
        ),
        EditorHint(
          'Drag along the ${wide ? 'timeline' : 'strip'} to choose a frame.',
          wide: wide,
        ),
      ],
    );
  }

  Widget? _backToFrame(VideoProject project) => project.coverImage == null
      ? null
      : EditorPill(
          label: 'Use a video frame',
          icon: DzIcons.video,
          onPressed: _busy
              ? null
              : () => _chooseCoverFrame(
                  project.coverFrame ?? project.range.start,
                ),
        );

  // ---- Strips ------------------------------------------------------------

  VideoPlaybackRow _playback(VideoProject project, {TextSpan? keeping}) =>
      VideoPlaybackRow(
        player: _player,
        duration: _duration,
        muted: project.range.muted,
        onPlay: _busy ? null : _togglePlayback,
        onMute: _busy ? null : _toggleMute,
        keeping: keeping,
      );

  void _seek(Duration at) => unawaited(_player.seekTo(at));

  Widget _coverStrip(VideoProject project) => CoverStrip(
    frames: _frames,
    frame: project.coverFrame ?? project.range.start,
    range: project.range,
    duration: _duration,
    onChanged: _busy ? null : _chooseCoverFrame,
  );

  Widget _trimStrip(VideoProject project, Duration position) => TrimStrip(
    frames: _frames,
    position: position,
    range: project.range,
    duration: _duration,
    onSeek: _busy ? null : _seek,
    onChanged: _busy ? null : _setRange,
    onChangeStart: () => unawaited(_player.pause()),
    onChangeEnd: () => _seek(_project!.range.start),
  );

  /// The clip under the picture on a phone: playback, and the strip (with
  /// Trim's handles).
  Widget _phonePlayback(VideoProject project) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      AppSpacing.md,
    ),
    child: Column(
      spacing: AppSpacing.sm,
      children: [
        _playback(project),
        ValueListenableBuilder(
          valueListenable: _player,
          builder: (context, value, _) => _tool == _Tool.trim
              ? _trimStrip(project, value.position)
              : PlaybackStrip(
                  frames: _frames,
                  position: value.position,
                  duration: _duration,
                  onSeek: _busy ? null : _seek,
                ),
        ),
      ],
    ),
  );

  Widget _timeline(BuildContext context, {required bool short}) {
    final project = _project!;
    final range = project.range;
    final kept = range.end - range.start;
    final onMain = _tool == null;
    return VideoTimeline(
      player: _player,
      playback: _playback(
        project,
        keeping: kept == _duration
            ? const TextSpan(text: 'Keeping the whole video')
            : TextSpan(
                text: 'Keeping ',
                children: [
                  TextSpan(
                    text: videoLength(kept),
                    style: const TextStyle(
                      color: EditorColors.onButton,
                      fontWeight: AppTypeTokens.weightUi,
                    ),
                  ),
                  TextSpan(text: ' of ${videoLength(_duration)}'),
                ],
              ),
      ),
      strip: (position) => _tool == _Tool.cover
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: TrimStrip.handle),
              child: _coverStrip(project),
            )
          : _trimStrip(project, position),
      project: project,
      duration: _duration,
      short: short,
      selectedCaption: _caption,
      textOpen: _tool == _Tool.text,
      // An open tool stays open: its own bars open, the others wait.
      onCaption: !_busy && (onMain || _tool == _Tool.captions)
          ? _openCaption
          : null,
      onText: !_busy && onMain ? () => _open(_Tool.text) : null,
    );
  }
}

/// One of Trim's times.
class _Reading extends StatelessWidget {
  const _Reading({required this.name, required this.value});

  final String name;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.smd,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: EditorColors.card,
        borderRadius: BorderRadius.circular(AppRadius.thumb),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: const TextStyle(
              color: EditorColors.hint,
              fontSize: AppFontSize.caption,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                color: EditorColors.onButton,
                fontSize: AppFontSize.title,
                fontWeight: AppTypeTokens.weightUi,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The play button a post shows over its cover.
class _PlayMark extends StatelessWidget {
  const _PlayMark();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: EditorColors.background.withValues(alpha: 0.66),
      ),
      child: const DzIcon(DzIcons.play, size: 28, color: EditorColors.onButton),
    ),
  );
}
