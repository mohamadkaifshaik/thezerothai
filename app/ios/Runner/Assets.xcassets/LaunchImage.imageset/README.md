# Launch Screen Assets

The DZEROTH mark (white `d`-shaped speech bubble with its -44° slash) on a
transparent background, 112 pt at 1x/2x/3x. `LaunchScreen.storyboard` centres
it on Deep Navy (#0D1528), at the size and position the Flutter splash
(`lib/core/widgets/states/splash_screen.dart`) first draws it, so the
hand-off from the launch screen to Flutter does not move or blink.

The geometry is the brand symbol in `web/landing.html` (`#dz-mark`) and
`lib/shared/widgets/primitives/display/dz_mark.dart`. Re-render from that SVG
if the mark changes.
