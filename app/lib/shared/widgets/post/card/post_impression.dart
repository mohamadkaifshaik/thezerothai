part of 'post_card.dart';

extension _PostImpression on PostCard {
  Widget _withImpression(Widget child, {bool immediate = false}) {
    final countedId = impressionTargetId(view);
    if (countedId == null) return child;
    return ImpressionDetector(
      postId: countedId,
      immediate: immediate,
      child: child,
    );
  }
}
