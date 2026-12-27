part of 'post_media.dart';

class _CommunityGallery extends StatefulWidget {
  const _CommunityGallery({
    required this.height,
    required this.count,
    required this.buildPage,
  });

  final double height;
  final int count;
  final Widget Function(int index) buildPage;

  @override
  State<_CommunityGallery> createState() => _CommunityGalleryState();
}

class _CommunityGalleryState extends State<_CommunityGallery> {
  /// Opens on the first page; a kept page would be read from the feed's own
  /// PageStorage slot.
  final PageController _controller = PageController(keepPage: false);
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _show(int index) {
    if (!_controller.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final page = math.min(_page, count - 1);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final visibleDots = math.min(count, 5);
    final firstDot = (page - visibleDots ~/ 2).clamp(0, count - visibleDots);
    final lastDot = firstDot + visibleDots - 1;
    final colors = Theme.of(context).colorScheme;
    final inactiveDot = Theme.of(context).brightness == Brightness.light
        ? AppPalette.mediaDotInactiveLight
        : colors.outline;
    return Column(
      children: [
        SizedBox(
          height: widget.height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _controller,
                itemCount: count,
                onPageChanged: (index) => setState(() => _page = index),
                itemBuilder: (_, index) => widget.buildPage(index),
              ),
              PositionedDirectional(
                top: 10,
                end: 10,
                child: IgnorePointer(
                  child: Semantics(
                    label: 'Photo ${page + 1} of $count',
                    liveRegion: true,
                    excludeSemantics: true,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppPalette.mediaControlScrim,
                        borderRadius: BorderRadius.circular(AppRadius.thumb),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: AppSpacing.xs,
                        ),
                        child: Text(
                          '${page + 1}/$count',
                          style: AppTextStyles.dzFootnote(Theme.of(context))
                              .copyWith(
                                color: AppPalette.white,
                                fontWeight: AppTypeTokens.weightUi,
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: AppSpacing.sm,
                  ),
                  child: _GalleryArrow(
                    label: 'Previous photo',
                    icon: rtl ? DzIcons.chevronRight : DzIcons.back,
                    onPressed: page > 0 ? () => _show(page - 1) : null,
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                  child: _GalleryArrow(
                    label: 'Next photo',
                    icon: rtl ? DzIcons.back : DzIcons.chevronRight,
                    onPressed: page + 1 < count ? () => _show(page + 1) : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: SizedBox(
            height: 8,
            child: Row(
              spacing: 5,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = firstDot; i <= lastDot; i++)
                  SizedBox.square(
                    dimension: i == page
                        ? 8
                        : (i == firstDot && firstDot > 0) ||
                              (i == lastDot && lastDot < count - 1)
                        ? 4
                        : 6,
                    child: DecoratedBox(
                      key: ValueKey(
                        i == page ? 'media-dot-current' : 'media-dot',
                      ),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i == page ? colors.onSurface : inactiveDot,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GalleryArrow extends StatelessWidget {
  const _GalleryArrow({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final DzIconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onPressed,
    icon: DzIcon(icon),
    iconSize: 20,
    style: IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: AppPalette.mediaControlLight,
      disabledBackgroundColor: AppPalette.mediaControlLight,
      foregroundColor: AppPalette.navy,
      disabledForegroundColor: AppPalette.navy,
    ),
  );
}
