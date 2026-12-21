part of 'attachments_cubit.dart';

/// A cancelled keep can still complete. Retain its result until the picker
/// unwinds, even if cancellation happened before the file became available.
class _VideoPickJob {
  _VideoPickJob(this._videos);
  final PostVideoPipeline _videos;
  final cancellation = ProcessingCancellation();
  XFile? _file;

  Future<({ProcessedImage image, VideoProject? project})?> prepare(
    ImageProcessor processor,
    bool fromFiles,
    ChooseVideoProject? chooseProject,
    bool Function() current,
  ) async {
    final picked = await _videos.choose(fromFiles: fromFiles);
    if (!current()) return null;
    if (picked == null) return null;
    await checkPickedSourceSize(picked);
    if (!current()) return null;
    final kept = await _retain(picked);
    if (!current()) return null;
    VideoProject? project;
    if (chooseProject != null) {
      project = await chooseProject(kept.path);
      if (!current()) return null;
      if (project == null) return null;
      if (identical(project, uneditedVideo)) project = null;
    }
    final image = await _videos.render(kept, project, processor, cancellation);
    if (!current()) return null;
    return (image: image, project: project);
  }

  Future<XFile> _retain(XFile picked) async {
    final file = await _videos.keep(picked);
    _file = file;
    return file;
  }

  XFile take() {
    final file = _file!;
    _file = null;
    return file;
  }

  void dispose() {
    final file = _file;
    _file = null;
    if (file != null) unawaited(_videos.release(file));
  }
}
