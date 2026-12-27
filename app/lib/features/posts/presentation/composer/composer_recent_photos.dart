part of 'composer_screen.dart';

const _recentGutter = 16.0;
const _recentTile = 104.0;

/// Why a tool is off, on a phone (no hover for its tooltip).
void _showBlockedReason(BuildContext context, String reason) =>
    showAppSnack(context, reason);

/// The device's recent photos, under the tools of a phone: tap to attach (a
/// numbered badge gives the order), tap again to take it off. Asks for
/// access first; with limited access a last tile changes the shared photos.
class _RecentPhotosPanel extends StatefulWidget {
  const _RecentPhotosPanel({
    required this.source,
    required this.block,
    required this.video,
    required this.gif,
    required this.submitting,
    required this.camera,
  });

  final RecentPhotosSource source;

  /// Why photos are off for a rule, or none.
  final ComposerBlock block;

  /// The same for a video, and for a GIF (null: never one).
  final ComposerBlock video;
  final ComposerBlock? gif;
  final bool submitting;

  /// The camera tile at the start, when the device has one.
  final CameraPhotoService? camera;

  @override
  State<_RecentPhotosPanel> createState() => _RecentPhotosPanelState();
}

class _RecentPhotosPanelState extends State<_RecentPhotosPanel> {
  RecentPhotosAccess? _access;
  List<RecentPhoto> _photos = const [];
  bool _asked = false;
  final Map<String, String> _attachmentOf = {};
  final Map<String, Future<Uint8List?>> _thumbs = {};
  final Set<String> _adding = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool ask = false}) async {
    try {
      final access = ask
          ? await widget.source.requestAccess()
          : await widget.source.access();
      final photos = access == RecentPhotosAccess.denied
          ? const <RecentPhoto>[]
          : await widget.source.recent();
      if (!mounted) return;
      setState(() {
        _access = access;
        _photos = photos;
        if (ask) _asked = true;
      });
    } on Object {
      // A library that cannot be read shows no strip; the Gallery tile and
      // "All photos" (the system picker) still work.
      if (mounted) setState(() => _access = RecentPhotosAccess.denied);
    }
  }

  String? get _blockedReason =>
      widget.block == ComposerBlock.none ? null : widget.block.photoTooltip;

  Future<void> _toggle(RecentPhoto photo) async {
    final cubit = context.read<AttachmentsCubit>();
    final attached = _attachmentOf[photo.id];
    if (attached != null && cubit.state.items.any((a) => a.id == attached)) {
      cubit.remove(attached);
      return;
    }
    if (widget.submitting || _adding.contains(photo.id)) return;
    if (_blockedReason case final reason?) {
      _showBlockedReason(context, reason);
      return;
    }
    if (cubit.state.isFull) {
      _showBlockedReason(context, '$kMaxPostImages photos is the limit');
      return;
    }
    _adding.add(photo.id);
    try {
      final bytes = await photo.loadBytes();
      if (!mounted || cubit.isClosed) return;
      if (bytes == null) {
        _showBlockedReason(context, kPickFailedMessage);
        return;
      }
      final before = {for (final a in cubit.state.items) a.id};
      // addImages adds the tile at once, then prepares it.
      unawaited(cubit.addImages([bytes]));
      for (final a in cubit.state.items) {
        if (!before.contains(a.id)) {
          setState(() => _attachmentOf[photo.id] = a.id);
          break;
        }
      }
    } finally {
      _adding.remove(photo.id);
    }
  }

  Future<void> _takePhoto() async {
    final camera = widget.camera;
    if (camera == null) return;
    if (_blockedReason case final reason?) {
      _showBlockedReason(context, reason);
      return;
    }
    final cubit = context.read<AttachmentsCubit>();
    if (cubit.state.isFull) {
      _showBlockedReason(context, '$kMaxPostImages photos is the limit');
      return;
    }
    final Uint8List? bytes;
    try {
      bytes = await camera.takePhoto();
    } on Object {
      if (mounted) _showBlockedReason(context, kPickFailedMessage);
      return;
    }
    if (bytes == null || !mounted || cubit.isClosed) return;
    unawaited(cubit.addImages([bytes]));
    // The new shot is now the newest photo of the library.
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    if (access == null) return const SizedBox(height: _recentTile + 72);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    if (access == RecentPhotosAccess.denied) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, picked: 0),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              _recentGutter,
              0,
              _recentGutter,
              AppSpacing.md,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.thumb),
                border: Border.all(color: AppPostDetail.rule(context)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, AppSpacing.sm, 10),
                child: Row(
                  children: [
                    DzIcon(DzIcons.image, color: muted),
                    const SizedBox(width: AppSpacing.smd),
                    Expanded(
                      child: Text(
                        'See your recent photos here',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: muted,
                        ),
                      ),
                    ),
                    AppPillButton(
                      label: _asked ? 'Open settings' : 'Allow',
                      variant: AppButtonVariant.text,
                      onPressed: _asked
                          ? widget.source.openSettings
                          : () => _load(ask: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return BlocBuilder<AttachmentsCubit, AttachmentsState>(
      buildWhen: (a, b) => !identical(a.items, b.items),
      builder: (context, attachments) {
        final ids = [for (final a in attachments.items) a.id];
        int? order(RecentPhoto p) {
          final id = _attachmentOf[p.id];
          final i = id == null ? -1 : ids.indexOf(id);
          return i < 0 ? null : i + 1;
        }

        final picked = _photos.where((p) => order(p) != null).length;
        final dimmed = _blockedReason != null || widget.submitting;
        // A small phone with large text has less room than the photos take.
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, picked: picked),
              SizedBox(
                height: _recentTile,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.smd,
                  ),
                  children: [
                    if (widget.camera != null)
                      _RecentCameraTile(enabled: !dimmed, onTap: _takePhoto),
                    for (final (i, photo) in _photos.indexed)
                      _RecentPhotoTile(
                        thumbnail: _thumbs.putIfAbsent(
                          photo.id,
                          photo.loadThumbnail,
                        ),
                        position: i + 1,
                        order: order(photo),
                        dimmed: dimmed && order(photo) == null,
                        onTap: () => _toggle(photo),
                      ),
                    if (access == RecentPhotosAccess.limited)
                      _RecentManageTile(
                        onTap: () async {
                          await widget.source.manageLimited();
                          await _load();
                        },
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.smd),
            ],
          ),
        );
      },
    );
  }

  Widget _headerLink(
    String label,
    VoidCallback? onPressed, {
    String? semanticsLabel,
  }) => Flexible(
    child: AppPillButton(
      label: label,
      semanticsLabel: semanticsLabel,
      variant: AppButtonVariant.text,
      compact: true,
      onPressed: widget.submitting ? null : onPressed,
    ),
  );

  /// "Recent", how many are in, and the ways to the rest: a video, a GIF, the
  /// whole library.
  Widget _header(BuildContext context, {required int picked}) {
    final theme = Theme.of(context);
    final full = context.select((AttachmentsCubit c) => c.state.isFull);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        _recentGutter,
        0,
        AppSpacing.sm,
        AppSpacing.xs,
      ),
      child: Row(
        children: [
          Semantics(
            header: true,
            child: Text(
              'Recent',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: AppTypeTokens.weightLabel,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              picked == 0 ? '' : '$picked selected',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (widget.video == ComposerBlock.none)
            _headerLink(
              'Video',
              () => unawaited(pickComposerVideo(context, fromFiles: false)),
              semanticsLabel: 'Add a video',
            ),
          if (widget.gif == ComposerBlock.none)
            _headerLink(
              'GIF',
              () => context.read<AttachmentsCubit>().pickGif(),
              semanticsLabel: 'Add a GIF',
            ),
          _headerLink(
            'All photos',
            full || _blockedReason != null
                ? null
                : () => context.read<AttachmentsCubit>().pick(),
          ),
        ],
      ),
    );
  }
}

class _RecentCameraTile extends StatelessWidget {
  const _RecentCameraTile({required this.enabled, required this.onTap});

  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final fill = theme.colorScheme.onSurface;
    final ink = light ? AppPalette.white : theme.colorScheme.surface;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Take a photo',
        excludeSemantics: true,
        onTap: enabled ? onTap : null,
        child: Material(
          color: enabled ? fill : fill.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(AppRadius.thumb),
          child: AppInkWell(
            borderRadius: BorderRadius.circular(AppRadius.thumb),
            onTap: onTap,
            child: SizedBox.square(
              dimension: _recentTile,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DzIcon(DzIcons.camera, size: 28, color: ink),
                  const SizedBox(height: 6),
                  Text(
                    'Camera',
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentPhotoTile extends StatelessWidget {
  const _RecentPhotoTile({
    required this.thumbnail,
    required this.position,
    required this.order,
    required this.dimmed,
    required this.onTap,
  });

  final Future<Uint8List?> thumbnail;

  /// 1-based place in the strip, for the spoken label.
  final int position;

  /// 1-based place among the post's media when attached, else null.
  final int? order;
  final bool dimmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = order != null;
    final radius = BorderRadius.circular(AppRadius.thumb);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
      child: Semantics(
        button: true,
        selected: selected,
        label: selected
            ? 'Recent photo $position, attached as photo $order'
            : 'Recent photo $position',
        hint: selected ? 'Remove from the post' : 'Add to the post',
        excludeSemantics: true,
        onTap: onTap,
        child: Opacity(
          opacity: dimmed ? 0.4 : 1,
          child: GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: radius,
              child: SizedBox.square(
                dimension: _recentTile,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: theme.colorScheme.surfaceContainerHigh),
                    FutureBuilder<Uint8List?>(
                      future: thumbnail,
                      builder: (context, snap) {
                        final bytes = snap.data;
                        if (bytes == null) return const SizedBox.shrink();
                        return AnimatedScale(
                          scale: selected ? 1.06 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            cacheWidth: 240,
                          ),
                        );
                      },
                    ),
                    if (selected)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: radius,
                          border: Border.all(color: AppPalette.teal, width: 3),
                        ),
                      ),
                    PositionedDirectional(
                      top: 6,
                      end: 6,
                      child: Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? AppPalette.tealText
                              : AppPalette.attachmentCountScrim.withValues(
                                  alpha: 0.3,
                                ),
                          border: Border.all(color: AppPalette.white, width: 2),
                        ),
                        child: selected
                            ? Text(
                                '$order',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppPalette.white,
                                  fontWeight: AppTypeTokens.weightUi,
                                ),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentManageTile extends StatelessWidget {
  const _RecentManageTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Choose which photos to share',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.thumb),
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.thumb),
          onTap: onTap,
          child: SizedBox.square(
            dimension: _recentTile,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const DzIcon(DzIcons.addPhoto),
                const SizedBox(height: 6),
                Text('Manage', style: theme.textTheme.labelLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The phone page's body, below the safe area.
