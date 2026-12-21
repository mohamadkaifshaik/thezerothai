import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/composer_attachment_rules.dart';

/// The "Add a GIF" action in the composer's bottom bar. The
/// caller decides whether it exists ([ComposerAttachmentRules.showGif]) and
/// why it is off ([block]); the tooltip then gives the reason. [onPressed]
/// null (no handler wired yet, or the post is sending) also disables it.
class ComposerGifButton extends StatelessWidget {
  const ComposerGifButton({
    super.key,
    required this.block,
    required this.enabled,
    this.onPressed,
    this.icon,
    this.style,
  });

  final ComposerBlock block;

  /// False while the post is being sent.
  final bool enabled;
  final VoidCallback? onPressed;

  /// Replaces the default glyph (the phone reply page's bordered "GIF").
  final Widget? icon;

  /// The button's look where it is not a plain toolbar icon (the phone
  /// composer's tray circle).
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: block.gifTooltip,
      style: style,
      icon: icon ?? const Icon(Icons.gif_box_outlined),
      onPressed: enabled && block == ComposerBlock.none ? onPressed : null,
    );
  }
}

/// The "Add poll" action in the composer's bottom bar; see
/// [ComposerGifButton] for the contract. [selected] shows the poll builder is
/// open: the icon is filled and accent-coloured.
class ComposerPollButton extends StatelessWidget {
  const ComposerPollButton({
    super.key,
    required this.block,
    required this.enabled,
    this.selected = false,
    this.onPressed,
    this.outlineIcon,
    this.style,
  });

  final ComposerBlock block;
  final bool enabled;
  final bool selected;
  final VoidCallback? onPressed;
  final Widget? outlineIcon;

  /// See [ComposerGifButton.style].
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: block.pollTooltip,
      style: style,
      isSelected: selected,
      icon: outlineIcon ?? const Icon(Icons.poll_outlined),
      selectedIcon: outlineIcon == null
          ? Icon(Icons.poll, color: context.appColors.accentText)
          : null,
      onPressed: enabled && block == ComposerBlock.none ? onPressed : null,
    );
  }
}

/// The "Write an article" action in the composer bottom bar: opens the article
/// editor library (/compose/articles) over the composer, so the unsent post
/// (and its saved draft) is still here when the author comes back. The caller
/// decides whether it exists (posts on, not a quote).
class ComposerArticleButton extends StatelessWidget {
  const ComposerArticleButton({
    super.key,
    required this.enabled,
    this.onPressed,
    this.outlineIcon,
    this.style,
  });

  /// False while the post is being sent.
  final bool enabled;
  final VoidCallback? onPressed;
  final Widget? outlineIcon;

  /// See [ComposerGifButton.style].
  final ButtonStyle? style;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Write an article',
      style: style,
      icon: outlineIcon ?? const Icon(Icons.article_outlined),
      onPressed: enabled ? onPressed : null,
    );
  }
}
