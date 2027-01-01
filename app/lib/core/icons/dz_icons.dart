import 'dart:ui';

import 'dz_icon_data.dart';

/// The design canvas's icons, copied from the artboards' inline `<svg
/// viewBox="0 0 24 24">` elements (path data, circles and rects unchanged).
/// Stroke width, cap and join are the artboard's own. Draw one with `DzIcon`.
abstract final class DzIcons {
  // ---- Post actions (DzHome, DzPost, DzThread, ZPhotoViewer) ----

  static const reply = DzIconData([
    DzPathShape('M21 12a8 8 0 0 1-11.6 7.1L4 20l1-4.6A8 8 0 1 1 21 12z'),
  ], strokeWidth: 1.9);

  static const repost = DzIconData(
    [
      DzPathShape(
        'M17 2l4 4-4 4M3 11V9a3 3 0 0 1 3-3h15M7 22l-4-4 4-4M21 13v2a3 3 0 0 1-3 3H3',
      ),
    ],
    strokeWidth: 1.9,
    cap: StrokeCap.round,
  );

  static const like = DzIconData([
    DzPathShape(
      'M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z',
    ),
  ], strokeWidth: 1.9);

  /// Bookmark.
  static const save = DzIconData([
    DzPathShape('M6 3h12v18l-6-4-6 4z'),
  ], strokeWidth: 1.9);

  static const share = DzIconData(
    [
      DzPathShape(
        'M12 3v12M7 8l5-5 5 5M5 14v5a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5',
      ),
    ],
    strokeWidth: 1.9,
    cap: StrokeCap.round,
  );

  // ---- Bottom bar ----

  static const home = DzIconData([
    DzPathShape('M3 11l9-8 9 8v9a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z'),
  ], strokeWidth: 1.8);

  static const search = DzIconData([
    DzCircleShape(11, 11, 7),
    DzPathShape('M20 20l-3.5-3.5'),
  ], cap: StrokeCap.round);

  /// The Plans target: two rings and a filled dot.
  static const plans = DzIconData([
    DzCircleShape(12, 12, 9),
    DzCircleShape(12, 12, 4.5),
    DzCircleShape(12, 12, 1, filled: true),
  ]);

  static const bell = DzIconData([
    DzPathShape(
      'M6 8a6 6 0 0 1 12 0c0 7 3 8 3 8H3s3-1 3-8M10 21a2 2 0 0 0 4 0',
    ),
  ], cap: StrokeCap.round);

  static const bellOff = DzIconData([
    DzPathShape(
      'M6 8a6 6 0 0 1 12 0c0 7 3 8 3 8H3s3-1 3-8M10 21a2 2 0 0 0 4 0M3 3l18 18',
    ),
  ], cap: StrokeCap.round);

  static const mail = DzIconData([
    DzRectShape(3, 5, 18, 14, rx: 2),
    DzPathShape('M3 7l9 6 9-6'),
  ]);

  // ---- Navigation and controls ----

  /// Back chevron.
  static const back = DzIconData(
    [DzPathShape('M15 6l-6 6 6 6')],
    cap: StrokeCap.round,
    mirrored: true,
  );

  static const chevronRight = DzIconData(
    [DzPathShape('M9 6l6 6-6 6')],
    cap: StrokeCap.round,
    mirrored: true,
  );

  static const chevronDown = DzIconData([
    DzPathShape('M6 9l6 6 6-6'),
  ], cap: StrokeCap.round);

  static const chevronUp = DzIconData([
    DzPathShape('M6 15l6-6 6 6'),
  ], cap: StrokeCap.round);

  static const arrowRight = DzIconData(
    [DzPathShape('M5 12h14M13 6l6 6-6 6')],
    cap: StrokeCap.round,
    mirrored: true,
  );

  /// Three filled dots (post and row menus).
  static const more = DzIconData([
    DzCircleShape(5, 12, 1.8, filled: true, stroked: false),
    DzCircleShape(12, 12, 1.8, filled: true, stroked: false),
    DzCircleShape(19, 12, 1.8, filled: true, stroked: false),
  ]);

  static const close = DzIconData([
    DzPathShape('M6 6l12 12M18 6L6 18'),
  ], cap: StrokeCap.round);

  static const plus = DzIconData([
    DzPathShape('M12 5v14M5 12h14'),
  ], cap: StrokeCap.round);

  static const minus = DzIconData([DzPathShape('M5 12h14')]);

  static const check = DzIconData(
    [DzPathShape('M5 12l5 5 9-10')],
    strokeWidth: 2.2,
    cap: StrokeCap.round,
  );

  /// Compose (pencil), on the FAB.
  static const compose = DzIconData(
    [DzPathShape('M4 20h4L19 9l-4-4L4 16z'), DzPathShape('M13 7l4 4')],
    strokeWidth: 2.2,
    cap: StrokeCap.round,
  );

  /// "For you" four-point mark in the Home bar.
  static const forYou = DzIconData([
    DzPathShape('M12 3v5M12 16v5M3 12h5M16 12h5'),
  ], cap: StrokeCap.round);

  static const gear = DzIconData([
    DzCircleShape(12, 12, 3),
    DzPathShape(
      'M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z',
    ),
  ]);

  // ---- Objects ----

  static const calendar = DzIconData([
    DzRectShape(3, 5, 18, 16, rx: 2),
    DzPathShape('M3 10h18M8 3v4M16 3v4'),
  ]);

  static const calendarCheck = DzIconData([
    DzRectShape(3, 5, 18, 16, rx: 2),
    DzPathShape('M3 10h18M8 3v4M16 3v4M9 15l2 2 4-4'),
  ]);

  static const clock = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M12 7v5l3 2'),
  ], cap: StrokeCap.round);

  /// Map pin (place).
  static const mapPin = DzIconData([
    DzPathShape('M12 21s-7-6.2-7-12a7 7 0 0 1 14 0c0 5.8-7 12-7 12z'),
    DzCircleShape(12, 9, 2.5),
  ]);

  /// Push pin (pinned post).
  static const pin = DzIconData([
    DzPathShape('M9 3h6l-1 6 4 3v2H6v-2l4-3zM12 14v7'),
  ], cap: StrokeCap.round);

  static const link = DzIconData([
    DzPathShape(
      'M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1',
    ),
  ], cap: StrokeCap.round);

  static const lock = DzIconData([
    DzPathShape('M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4'),
  ], cap: StrokeCap.round);

  static const camera = DzIconData([
    DzPathShape('M4 8h3l2-3h6l2 3h3v11H4z'),
    DzCircleShape(12, 13, 3.5),
  ]);

  static const image = DzIconData([
    DzRectShape(3, 4, 18, 16, rx: 3),
    DzCircleShape(9, 10, 1.8),
    DzPathShape('M21 16l-5-5-9 9'),
  ], cap: StrokeCap.round);

  static const person = DzIconData([
    DzCircleShape(12, 8, 4),
    DzPathShape('M4 21a8 8 0 0 1 16 0'),
  ]);

  static const personAdd = DzIconData([
    DzCircleShape(9, 8, 3.5),
    DzPathShape('M2 20a7 7 0 0 1 14 0M18 8v6M15 11h6'),
  ], cap: StrokeCap.round);

  static const people = DzIconData([
    DzCircleShape(9, 8, 3.5),
    DzPathShape(
      'M2.5 20a6.5 6.5 0 0 1 13 0M16 4.8a3.5 3.5 0 0 1 0 6.4M18 14.2a6.5 6.5 0 0 1 3.5 5.8',
    ),
  ], cap: StrokeCap.round);

  static const trophy = DzIconData([
    DzPathShape(
      'M7 4h10v5a5 5 0 0 1-10 0zM7 5H4v2a3 3 0 0 0 3 3M17 5h3v2a3 3 0 0 1-3 3M12 14v4M8 21h8M10 18h4',
    ),
  ], cap: StrokeCap.round);

  static const trash = DzIconData([
    DzPathShape('M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3'),
  ], cap: StrokeCap.round);

  static const sliders = DzIconData([
    DzPathShape('M4 7h10M18 7h2M4 17h4M12 17h8'),
    DzCircleShape(16, 7, 2),
    DzCircleShape(10, 17, 2),
  ], cap: StrokeCap.round);

  static const download = DzIconData([
    DzPathShape('M12 3v12M7 10l5 5 5-5M5 21h14'),
  ], cap: StrokeCap.round);

  static const eye = DzIconData([
    DzPathShape('M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z'),
    DzCircleShape(12, 12, 3),
  ]);

  static const shield = DzIconData([
    DzPathShape('M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z'),
  ]);

  static const warning = DzIconData([
    DzPathShape(
      'M12 9v4M12 17h.01M10.3 3.9L2 18a2 2 0 0 0 1.7 3h16.6a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z',
    ),
  ], cap: StrokeCap.round);

  static const info = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M12 11v5M12 8h.01'),
  ], cap: StrokeCap.round);

  static const mute = DzIconData([
    DzPathShape('M11 5L6 9H3v6h3l5 4zM22 9l-6 6M16 9l6 6'),
  ], cap: StrokeCap.round);

  static const at = DzIconData([
    DzCircleShape(12, 12, 4),
    DzPathShape('M16 12v1.5a2.5 2.5 0 0 0 5 0V12a9 9 0 1 0-3.5 7.1'),
  ], cap: StrokeCap.round);

  static const hash = DzIconData([
    DzPathShape('M5 9h15M4 15h15M10 3L8 21M16 3l-2 18'),
  ], cap: StrokeCap.round);

  static const list = DzIconData([
    DzPathShape('M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01'),
  ], cap: StrokeCap.round);

  /// Three lines (the account menu's mark).
  static const menu = DzIconData([
    DzPathShape('M4 6h16M4 12h16M4 18h16'),
  ], cap: StrokeCap.round);

  static const poll = DzIconData([DzPathShape('M5 20V10M12 20V4M19 20v-7')]);

  static const gif = DzIconData([
    DzRectShape(3, 5, 18, 14, rx: 3),
    DzPathShape(
      'M10 10.3a2.2 2.2 0 1 0 0 3.4V12H8.8M13 9.8v4.4M16 14.2V9.8h2.4M16 12h2',
    ),
  ]);

  static const mic = DzIconData([
    DzRectShape(9, 3, 6, 11, rx: 3),
    DzPathShape('M5 11a7 7 0 0 0 14 0M12 18v3'),
  ]);

  static const help = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape(
      'M9.5 9.5a2.5 2.5 0 1 1 3.6 2.2c-.8.4-1.1.9-1.1 1.8M12 16.5h.01',
    ),
  ]);

  static const key = DzIconData([
    DzCircleShape(8, 15, 4),
    DzPathShape('M11 12l9-9M16 7l3 3'),
  ]);

  static const card = DzIconData([
    DzRectShape(3, 5, 18, 14, rx: 2),
    DzPathShape('M3 10h18M7 15h3'),
  ]);

  static const sun = DzIconData([
    DzCircleShape(12, 12, 4),
    DzPathShape(
      'M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4',
    ),
  ]);

  static const undo = DzIconData([
    DzPathShape('M3 12a9 9 0 1 0 3-6.7M3 4v5h5'),
  ], mirrored: true);

  static const ban = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M5.6 18.4L18.4 5.6'),
  ]);

  static const out = DzIconData([
    DzPathShape('M10 4H5v16h5M14 8l4 4-4 4M18 12H9'),
  ], mirrored: true);

  static const laptop = DzIconData([DzPathShape('M4 5h16v10H4zM2 19h20')]);

  static const phoneDev = DzIconData([DzPathShape('M7 2h10v20H7zM11 18h2')]);

  static const flag = DzIconData([DzPathShape('M5 21V4h11l-1.5 4L16 12H5')]);

  static const text = DzIconData([DzPathShape('M5 6V4h14v2M12 4v16M9 20h6')]);

  static const studio = DzIconData([
    DzPathShape('M4 20V4M4 20h16M8 16l4-5 3 3 5-7'),
  ]);

  static const quote = DzIconData([
    DzPathShape('M9 7H5v5h4v1a3 3 0 0 1-3 3M19 7h-4v5h4v1a3 3 0 0 1-3 3'),
  ]);

  static const send = DzIconData([
    DzPathShape('M4 12l16-8-6 16-3-7z'),
  ], mirrored: true);

  static const sound = DzIconData([
    DzPathShape(
      'M4 9v6h4l5 4V5L8 9zM16.500 9a4 4 0 0 1 0 6M19 6.500a8 8 0 0 1 0 11',
    ),
  ]);

  static const archive = DzIconData([
    DzPathShape('M3 5h18v4H3zM5 9v11h14V9M10 13h4'),
  ]);

  static const crop = DzIconData([DzPathShape('M7 2v15h15M2 7h15v15')]);

  static const draw = DzIconData([
    DzPathShape('M4 20l1-5L16 4l4 4L9 19zM13 7l4 4'),
  ]);

  static const drops = DzIconData([
    DzCircleShape(6, 6, 1.6),
    DzCircleShape(12, 6, 1.6),
    DzCircleShape(18, 6, 1.6),
    DzCircleShape(6, 12, 1.6),
    DzCircleShape(12, 12, 1.6),
    DzCircleShape(18, 12, 1.6),
    DzCircleShape(6, 18, 1.6),
    DzCircleShape(12, 18, 1.6),
    DzCircleShape(18, 18, 1.6),
  ]);

  static const eyeOff = DzIconData([
    DzPathShape(
      'M4 4l16 16M9.900 5.300A9.700 9.700 0 0 1 12 5c6 0 9.500 7 9.500 7a16 16 0 0 1-2.700 3.500M6.300 7A16 16 0 0 0 2.500 12S6 19 12 19a9 9 0 0 0 4.500-1.200M10 10a3 3 0 0 0 4.200 4.200',
    ),
  ]);

  static const sparkle = DzIconData([
    DzPathShape(
      'M11 4l1.800 5.200L18 11l-5.200 1.800L11 18l-1.800-5.200L4 11l5.200-1.800zM19 3v4M17 5h4M19 17v4M17 19h4',
    ),
  ]);

  static const alt = DzIconData([
    DzRectShape(3, 5, 18, 14, rx: 3),
    DzPathShape(
      'M10.500 10.300a2.300 2.300 0 1 0 0 3.400M17 10.300a2.300 2.300 0 1 0 0 3.400',
    ),
  ]);

  static const collage = DzIconData([
    DzRectShape(3, 4, 8, 16, rx: 2),
    DzRectShape(14, 4, 7, 7, rx: 2),
    DzRectShape(14, 14, 7, 6, rx: 2),
  ]);

  static const addPhoto = DzIconData([
    DzPathShape(
      'M20 12v6a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h7M4 16l4-4 4 4 2-2 6 5M18 2v7M14.500 5.500h7',
    ),
  ]);

  static const rotate = DzIconData([
    DzPathShape('M4 11a8 8 0 1 1 2.300 6.500M4 4v7h7'),
  ]);

  static const eraser = DzIconData([
    DzPathShape('M8 20l-5-5L14 4l6 6-10 10zM8 20h13M8.500 9.500l6 6'),
  ]);

  static const cut = DzIconData([
    DzCircleShape(6, 6, 3),
    DzCircleShape(6, 18, 3),
    DzPathShape('M8.500 7.700L20 17M8.500 16.300L20 7'),
  ]);

  static const upload = DzIconData([
    DzPathShape('M12 16V4M7 9l5-5 5 5M4 15v5h16v-5'),
  ]);

  static const playNext = DzIconData([
    DzPathShape('M4 6h10M4 11h10M4 16h6M16 13l5 3.500-5 3.500z'),
  ]);

  static const open = DzIconData([
    DzPathShape('M14 4h6v6M20 4l-9 9M18 14v6H4V6h6'),
  ], mirrored: true);

  static const shirt = DzIconData([
    DzPathShape('M8 4l-5 4 3 3 1-1v10h10V10l1 1 3-3-5-4c-1 3-7 3-8 0z'),
  ]);

  static const frown = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M8.500 16a4.500 4.500 0 0 1 7 0M9 9.500h.01M15 9.500h.01'),
  ]);

  static const globe = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M3 12h18M12 3c3 3 4 6 4 9s-1 6-4 9c-3-3-4-6-4-9s1-6 4-9z'),
  ]);

  static const book = DzIconData([
    DzPathShape(
      'M12 6c-2-1.500-5-2-9-2v14c4 0 7 .5 9 2 2-1.500 5-2 9-2V4c-4 0-7 .5-9 2zM12 6v14',
    ),
  ]);

  static const cup = DzIconData([
    DzPathShape(
      'M5 8h11v6a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5zM16 9h2a2.5 2.5 0 0 1 0 5h-2M8 3v2M12 3v2',
    ),
  ]);

  static const fork = DzIconData([
    DzPathShape('M7 3v7a2 2 0 0 0 4 0V3M9 12v9M17 3c-2 1-3 4-3 7v3h3M17 3v18'),
  ]);

  static const ball = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape(
      'M3 12h18M12 3v18M5.600 5.600c3.500 3.500 3.500 9.300 0 12.800M18.400 5.600c-3.500 3.500-3.500 9.300 0 12.800',
    ),
  ]);

  static const walk = DzIconData([
    DzCircleShape(13, 4, 1.6),
    DzPathShape('M13 8l-3 5 3 3v5M10 13l-2 8M13 8l3 3h3M10 9l-3 2v3'),
  ]);

  static const left = DzIconData([
    DzPathShape('M19 12H5M11 6l-6 6 6 6'),
  ], mirrored: true);

  static const shrink = DzIconData([
    DzPathShape('M20 10h-6V4M14 10l7-7M4 14h6v6M10 14l-7 7'),
  ]);

  /// The same dots, one above the other (the viewers).
  static const moreVertical = DzIconData([
    DzCircleShape(12, 5, 1.6, filled: true, stroked: false),
    DzCircleShape(12, 12, 1.6, filled: true, stroked: false),
    DzCircleShape(12, 19, 1.6, filled: true, stroked: false),
  ]);

  static const pictureInPicture = DzIconData([
    DzRectShape(3, 5, 18, 14, rx: 2),
    DzRectShape(12, 11.5, 6.5, 5, rx: 1, filled: true),
  ]);

  // ---- Not on the artboards; drawn on the same grid ----

  static const unlock = DzIconData([
    DzPathShape('M5 11h14v10H5zM8 11V7a4 4 0 0 1 7.5-2'),
  ], cap: StrokeCap.round);

  static const personRemove = DzIconData([
    DzCircleShape(9, 8, 3.5),
    DzPathShape('M2.5 20a6.5 6.5 0 0 1 13 0M16 9h6'),
  ], cap: StrokeCap.round);

  static const copy = DzIconData([
    DzRectShape(8, 8, 12, 12, rx: 2),
    DzPathShape('M4 16V6a2 2 0 0 1 2-2h10'),
  ], cap: StrokeCap.round);

  static const checkCircle = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M8 12.5l3 3 5.5-6.5'),
  ], cap: StrokeCap.round);

  static const circle = DzIconData([DzCircleShape(12, 12, 9)]);

  /// Something is being recorded.
  static const dot = DzIconData([
    DzCircleShape(12, 12, 6, filled: true, stroked: false),
  ]);

  static const checkTwice = DzIconData([
    DzPathShape('M2 12.5l4.5 4.5L16 7.5M11 16l1.2 1L21.5 7.5'),
  ], cap: StrokeCap.round);

  static const code = DzIconData([
    DzPathShape('M8 7l-5 5 5 5M16 7l5 5-5 5'),
  ], cap: StrokeCap.round);

  static const italic = DzIconData([
    DzPathShape('M10 5h7M7 19h7M14 5l-4 14'),
  ], strokeWidth: 1.6);

  static const strikethrough = DzIconData([
    DzPathShape(
      'M4 12h16M16 7.5a4 3 0 0 0-4-2.5c-2.4 0-4 1.2-4 3 0 1.7 1.5 2.9 4 4s4 2.3 4 4c0 1.8-1.6 3-4 3a4.3 3 0 0 1-4.2-2.5',
    ),
  ], cap: StrokeCap.round);

  static const thumbUp = DzIconData([
    DzPathShape(
      'M7 10v10H4V10zM7 10l4-7a2.5 2.5 0 0 1 2.5 2.5V9h5a2 2 0 0 1 2 2.4l-1.3 7a2 2 0 0 1-2 1.6H7',
    ),
  ]);

  static const thumbDown = DzIconData([
    DzPathShape(
      'M7 14V4H4v10zM7 14l4 7a2.5 2.5 0 0 0 2.5-2.5V15h5a2 2 0 0 0 2-2.4l-1.3-7a2 2 0 0 0-2-1.6H7',
    ),
  ]);

  static const bag = DzIconData([
    DzPathShape('M5 8h14l1 13H4zM9 8V6a3 3 0 0 1 6 0v2'),
  ], cap: StrokeCap.round);

  static const smile = DzIconData([
    DzCircleShape(12, 12, 9),
    DzPathShape('M8.5 14.5a4.5 4.5 0 0 0 7 0M9 9.5h.01M15 9.5h.01'),
  ]);

  static const keyboard = DzIconData([
    DzRectShape(3, 6, 18, 12, rx: 2),
    DzPathShape('M7 10h.01M11 10h.01M15 10h.01M8 14h8'),
  ]);

  static const expand = DzIconData([
    DzPathShape('M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7'),
  ]);

  static const tag = DzIconData([DzPathShape('M4 4h8l8 8-8 8-8-8zM8 8h.01')]);

  static const document = DzIconData([
    DzPathShape('M5 3h10l4 4v14H5zM15 3v4h4'),
  ]);

  static const video = DzIconData([
    DzRectShape(3, 6, 13, 12, rx: 2),
    DzPathShape('M16 10l5-3v10l-5-3z'),
  ]);

  /// Solid, as [pause].
  static const play = DzIconData([
    DzPathShape('M8 5l11 7-11 7z', filled: true),
    DzPathShape('M8 5l11 7-11 7z'),
  ]);

  static const pause = DzIconData([
    DzRectShape(6, 5, 4, 14, rx: 1, filled: true),
    DzRectShape(14, 5, 4, 14, rx: 1, filled: true),
  ]);

  /// Six dots (drag handle).
  static const grip = DzIconData([
    DzCircleShape(9, 6, 1.6),
    DzCircleShape(15, 6, 1.6),
    DzCircleShape(9, 12, 1.6),
    DzCircleShape(15, 12, 1.6),
    DzCircleShape(9, 18, 1.6),
    DzCircleShape(15, 18, 1.6),
  ]);

  /// Every icon, by name (used by the catalogue test).
  static const Map<String, DzIconData> all = {
    'reply': reply,
    'repost': repost,
    'like': like,
    'save': save,
    'share': share,
    'home': home,
    'search': search,
    'plans': plans,
    'bell': bell,
    'bellOff': bellOff,
    'mail': mail,
    'back': back,
    'chevronRight': chevronRight,
    'chevronDown': chevronDown,
    'chevronUp': chevronUp,
    'arrowRight': arrowRight,
    'more': more,
    'close': close,
    'plus': plus,
    'minus': minus,
    'check': check,
    'compose': compose,
    'forYou': forYou,
    'gear': gear,
    'calendar': calendar,
    'calendarCheck': calendarCheck,
    'clock': clock,
    'mapPin': mapPin,
    'pin': pin,
    'link': link,
    'lock': lock,
    'camera': camera,
    'image': image,
    'person': person,
    'personAdd': personAdd,
    'people': people,
    'trophy': trophy,
    'trash': trash,
    'sliders': sliders,
    'download': download,
    'eye': eye,
    'shield': shield,
    'warning': warning,
    'info': info,
    'mute': mute,
    'at': at,
    'hash': hash,
    'list': list,
    'menu': menu,
    'poll': poll,
    'gif': gif,
    'mic': mic,
    'help': help,
    'key': key,
    'card': card,
    'sun': sun,
    'undo': undo,
    'ban': ban,
    'out': out,
    'laptop': laptop,
    'phoneDev': phoneDev,
    'flag': flag,
    'text': text,
    'studio': studio,
    'quote': quote,
    'send': send,
    'sound': sound,
    'archive': archive,
    'crop': crop,
    'draw': draw,
    'drops': drops,
    'eyeOff': eyeOff,
    'sparkle': sparkle,
    'alt': alt,
    'collage': collage,
    'addPhoto': addPhoto,
    'rotate': rotate,
    'eraser': eraser,
    'cut': cut,
    'upload': upload,
    'playNext': playNext,
    'open': open,
    'shirt': shirt,
    'frown': frown,
    'globe': globe,
    'book': book,
    'cup': cup,
    'fork': fork,
    'ball': ball,
    'walk': walk,
    'left': left,
    'shrink': shrink,
    'moreVertical': moreVertical,
    'pictureInPicture': pictureInPicture,
    'unlock': unlock,
    'personRemove': personRemove,
    'copy': copy,
    'checkCircle': checkCircle,
    'circle': circle,
    'dot': dot,
    'checkTwice': checkTwice,
    'code': code,
    'italic': italic,
    'strikethrough': strikethrough,
    'thumbUp': thumbUp,
    'thumbDown': thumbDown,
    'bag': bag,
    'smile': smile,
    'keyboard': keyboard,
    'expand': expand,
    'tag': tag,
    'document': document,
    'video': video,
    'play': play,
    'pause': pause,
    'grip': grip,
  };
}
