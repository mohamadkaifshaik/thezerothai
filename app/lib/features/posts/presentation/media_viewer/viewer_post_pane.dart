import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../thread/post_detail_screen.dart';

/// The post and its replies beside a photo or a video, on the viewers' black
/// whatever the app's theme. It is as wide as a phone, so the conversation is
/// drawn as on one: the reply bar stays at the bottom, and the photo or video
/// itself is not shown a second time.
class ViewerPostPane extends StatelessWidget {
  const ViewerPostPane({
    super.key,
    required this.postId,
    required this.width,
    this.belowPost,
  });

  final String postId;
  final double width;

  /// See [PostDetailScreen.belowPost].
  final Widget? belowPost;

  /// The pane's width in a [window] wide window; null below the width that
  /// has room for one.
  static double? widthFor(double window) {
    if (window < AppBreakpoints.expanded) return null;
    if (window >= AppBreakpoints.desktop) {
      return AppPostsLayout.viewerPaneDesktop;
    }
    final share = window * AppPostsLayout.viewerPaneMaxShare;
    return share < AppPostsLayout.viewerPaneTablet
        ? share
        : AppPostsLayout.viewerPaneTablet;
  }

  /// The viewers' black, without the app's navy bands.
  static final ThemeData _theme = appViewerTheme.copyWith(
    scaffoldBackgroundColor: AppPhotoPanel.menu,
    colorScheme: appViewerTheme.colorScheme.copyWith(
      surfaceContainerHigh: AppPhotoPanel.replyBar,
    ),
    extensions: [AppColors.dark.copyWith(sunkenFill: AppPhotoPanel.menu)],
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(size: Size(width, media.size.height)),
      child: Theme(
        data: _theme,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: AppPhotoPanel.replyBarOutline),
            ),
          ),
          child: SizedBox(
            width: width,
            child: PostDetailScreen(
              postId: postId,
              inViewer: true,
              belowPost: belowPost,
            ),
          ),
        ),
      ),
    );
  }
}
