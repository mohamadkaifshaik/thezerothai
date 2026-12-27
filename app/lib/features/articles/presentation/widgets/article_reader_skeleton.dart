import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// The placeholder of an article while it loads, shaped like the reader:
/// two title lines, the byline, the cover and paragraphs, in the same centred
/// column. Built on [AppSkeletonScope]: a slow pulse, static under reduced
/// motion, announced once as [semanticsLabel].
class ArticleReaderSkeleton extends StatelessWidget {
  const ArticleReaderSkeleton({
    super.key,
    this.semanticsLabel = 'Loading article',
  });

  final String semanticsLabel;

  /// Fractions of the column for the lines of each placeholder paragraph.
  static const _paragraphs = [
    [1.0, 1.0, 0.95, 0.6],
    [1.0, 0.92, 1.0, 0.8, 0.4],
    [1.0, 0.97, 0.7],
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;
    final line = wide ? 19.0 : 18.0;
    final gap = wide ? AppArticleReader.gapWide : AppArticleReader.gapPhone;
    Widget bar(double fraction, double height) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: fraction,
      child: AppSkeletonBlock(height: height),
    );
    final column = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: wide ? AppSpacing.lg : AppArticleReader.phoneGutter,
        vertical: wide ? AppSpacing.xl : gap,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          bar(0.9, wide ? 40 : 28),
          const SizedBox(height: AppSpacing.sm),
          bar(0.55, wide ? 40 : 28),
          SizedBox(height: gap),
          Row(
            children: [
              const AppSkeletonBlock(
                width: AppArticleReader.avatarSize,
                height: AppArticleReader.avatarSize,
                circle: true,
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(0.35, 14),
                    const SizedBox(height: 6),
                    bar(0.2, 12),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: gap),
          AppSkeletonBlock(
            height: AppArticleReader.coverHeight(MediaQuery.sizeOf(context)),
            radius: AppRadius.card,
          ),
          SizedBox(height: gap),
          for (final paragraph in _paragraphs) ...[
            for (final fraction in paragraph) ...[
              bar(fraction, line * 0.8),
              SizedBox(height: line * 0.8),
            ],
            const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
    return AppSkeletonScope(
      semanticsLabel: semanticsLabel,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  AppArticleReader.column + (wide ? 2 * AppSpacing.lg : 0),
            ),
            child: column,
          ),
        ),
      ),
    );
  }
}
