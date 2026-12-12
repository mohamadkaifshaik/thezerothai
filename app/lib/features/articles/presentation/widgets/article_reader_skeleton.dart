import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// The placeholder of an article while it loads, shaped like the reader:
/// the cover (full bleed on a phone, 5:2 in the column from 600 dp), the
/// eyebrow, two title lines, the byline and paragraphs, in the same centred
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
    final line = wide ? 19.0 : 17.0;
    Widget bar(double fraction, double height) => FractionallySizedBox(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: fraction,
      child: AppSkeletonBlock(height: height),
    );
    final column = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        wide ? AppSpacing.lg : AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide) ...[
            const AspectRatio(
              aspectRatio: 5 / 2,
              child: AppSkeletonBlock(radius: AppRadius.card),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
          bar(0.3, 13),
          const SizedBox(height: 12),
          bar(0.9, wide ? 36 : 26),
          const SizedBox(height: 8),
          bar(0.55, wide ? 36 : 26),
          const SizedBox(height: 18),
          Row(
            children: [
              const AppSkeletonBlock(width: 36, height: 36, circle: true),
              const SizedBox(width: 10),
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
          SizedBox(height: wide ? 28 : 22),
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!wide)
              const SizedBox(
                height: AppArticleReader.coverHeight,
                child: AppSkeletonBlock(radius: 0),
              ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.readableMax,
                ),
                child: column,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
