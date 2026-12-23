part of 'app_scene.dart';

// The eight drawings, on a 400 x 300 grid, back to front.

const Map<AppSceneKind, List<SceneShape>> _scenes = {
  AppSceneKind.lake: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFFF6C58F),
    SceneShape(
      'M224 136a38 38 0 1 0 76 0a38 38 0 1 0 -76 0z',
      fill: 0xFFFDF0D0,
    ),
    SceneShape(
      'M0 150c60-34 108-30 160-8s120 14 240-26v60H0z',
      fill: 0xFF2C7A78,
    ),
    SceneShape('M0 166c80-20 150-4 220 0s120-8 180-16v40H0z', fill: 0xFF14565C),
    SceneShape('M0 178h400v122h-400z', fill: 0xFFE8A26E),
    SceneShape(
      'M228 190h70M214 206h98M236 222h52M222 240h84',
      stroke: 0xFFFDF0D0,
      width: 5,
      round: true,
    ),
    SceneShape('M0 214c50-8 92 6 120 30s30 40 24 56H0z', fill: 0xFF0D3440),
    SceneShape('M58 214V98', stroke: 0xFF0D2A38, width: 7),
    SceneShape(
      'M58 60c26 8 40 30 36 56s-24 34-36 34-34-8-37-34 11-48 37-56z',
      fill: 0xFF0E4650,
    ),
  ],
  AppSceneKind.court: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFF0F6E67),
    SceneShape('M60 300L132 70h136l72 230z', fill: 0xFF17897F),
    SceneShape(
      'M60 300L132 70h136l72 230M200 70v230M104 160h192M82 230h236',
      stroke: 0xFFE9FBF7,
      width: 4,
    ),
    SceneShape('M40 176h320', stroke: 0xFF0A3F45, width: 5),
    SceneShape('M40 150h320v24H40z', fill: 0x38FFFFFF),
    SceneShape('M40 150h320', stroke: 0xFFFFFFFF, width: 5),
    SceneShape(
      'M-13-34h26L6 0H-6z',
      fill: 0xFFFFFFFF,
      turn: (degrees: 28, x: 262, y: 78, moved: true),
    ),
    SceneShape(
      'M-7-34l3 34M7-34L4 0M0-34V0',
      stroke: 0xFFC9D3DC,
      width: 2,
      turn: (degrees: 28, x: 262, y: 78, moved: true),
    ),
    SceneShape(
      'M-8 5a8 8 0 1 0 16 0a8 8 0 1 0 -16 0z',
      fill: 0xFFF2C14E,
      turn: (degrees: 28, x: 262, y: 78, moved: true),
    ),
  ],
  AppSceneKind.coffee: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFFE9D3B4),
    SceneShape('M0 0h400v300H0z', fill: 0xFFDDBF97),
    SceneShape(
      'M204 70h174a8 8 0 0 1 8 8v204a8 8 0 0 1 -8 8h-174a8 8 0 0 1 -8 -8v-204a8 8 0 0 1 8 -8z',
      fill: 0xFFFBF7EE,
      turn: (degrees: -12, x: 280, y: 170, moved: false),
    ),
    SceneShape(
      'M226 200c20-50 40-60 58-34s34 20 66-30M226 232h110M226 252h74',
      stroke: 0xFF2A3446,
      width: 4,
      round: true,
      turn: (degrees: -12, x: 280, y: 170, moved: false),
    ),
    SceneShape(
      'M38 150a88 88 0 1 0 176 0a88 88 0 1 0 -176 0z',
      fill: 0xFFF7EFE2,
    ),
    SceneShape(
      'M66 150a60 60 0 1 0 120 0a60 60 0 1 0 -120 0z',
      fill: 0xFFFFFFFF,
    ),
    SceneShape('M78 150a48 48 0 1 0 96 0a48 48 0 1 0 -96 0z', fill: 0xFF6B3E26),
    SceneShape(
      'M126 122c16 0 26 12 26 27s-12 27-26 27-26-10-26-24 10-22 22-22 18 8 18 18-7 14-14 14',
      stroke: 0xFFD9A878,
      width: 6,
      round: true,
    ),
    SceneShape(
      'M184 130c22-6 32 8 30 22s-16 22-32 18',
      stroke: 0xFFFFFFFF,
      width: 12,
    ),
  ],
  AppSceneKind.books: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFF1B2A44),
    SceneShape('M250 0l-70 150h200L310 0z', fill: 0x47F5D58A),
    SceneShape('M0 220h400v80H0z', fill: 0xFF0D1528),
    SceneShape(
      'M60 168h162a4 4 0 0 1 4 4v18a4 4 0 0 1 -4 4h-162a4 4 0 0 1 -4 -4v-18a4 4 0 0 1 4 -4z',
      fill: 0xFF19B3A2,
    ),
    SceneShape(
      'M74 194h162a4 4 0 0 1 4 4v18a4 4 0 0 1 -4 4h-162a4 4 0 0 1 -4 -4v-18a4 4 0 0 1 4 -4z',
      fill: 0xFFE9D3B4,
    ),
    SceneShape(
      'M68 142h132a4 4 0 0 1 4 4v18a4 4 0 0 1 -4 4h-132a4 4 0 0 1 -4 -4v-18a4 4 0 0 1 4 -4z',
      fill: 0xFFE0765A,
    ),
    SceneShape(
      'M280 220v-96M250 220h60',
      stroke: 0xFFC9D3DC,
      width: 7,
      round: true,
    ),
    SceneShape('M240 124l24-54h34l24 54z', fill: 0xFFF2C14E),
  ],
  AppSceneKind.hills: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFFCFEAF0),
    SceneShape('M62 80a30 30 0 1 0 60 0a30 30 0 1 0 -60 0z', fill: 0xFFFFF6DC),
    SceneShape('M0 176L96 84l62 60 74-84 168 130v110H0z', fill: 0xFF6FA9A6),
    SceneShape(
      'M0 214c70-40 130-30 190-6s140 10 210-30v122H0z',
      fill: 0xFF2C7A60,
    ),
    SceneShape('M0 262c90-36 190-24 400-10v48H0z', fill: 0xFF16523F),
    SceneShape(
      'M210 300c-6-30 30-40 14-62s-34-22-22-44',
      stroke: 0xFFF1DDB4,
      width: 11,
      round: true,
    ),
  ],
  AppSceneKind.street: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFF27375A),
    SceneShape('M292 66a24 24 0 1 0 48 0a24 24 0 1 0 -48 0z', fill: 0xFFF7E3B0),
    SceneShape(
      'M0 130h60v-40h58v64h46V74h70v80h52v-44h58v36h56v154H0z',
      fill: 0xFF16223B,
    ),
    SceneShape('M16 146h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M36 146h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M76 108h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M96 108h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M76 134h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M180 96h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M204 96h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M180 122h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M204 122h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M302 130h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M322 130h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M360 166h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M380 166h10v13h-10z', fill: 0xFFF5C66B),
    SceneShape('M0 216h400v84h-400z', fill: 0xFF0D1528),
    SceneShape(
      'M54 184h222a14 14 0 0 1 14 14v18a14 14 0 0 1 -14 14h-222a14 14 0 0 1 -14 -14v-18a14 14 0 0 1 14 -14z',
      fill: 0xFF19B3A2,
    ),
    SceneShape(
      'M64 194h26a4 4 0 0 1 4 4v10a4 4 0 0 1 -4 4h-26a4 4 0 0 1 -4 -4v-10a4 4 0 0 1 4 -4z',
      fill: 0xFFDDF7F2,
    ),
    SceneShape(
      'M108 194h26a4 4 0 0 1 4 4v10a4 4 0 0 1 -4 4h-26a4 4 0 0 1 -4 -4v-10a4 4 0 0 1 4 -4z',
      fill: 0xFFDDF7F2,
    ),
    SceneShape(
      'M152 194h26a4 4 0 0 1 4 4v10a4 4 0 0 1 -4 4h-26a4 4 0 0 1 -4 -4v-10a4 4 0 0 1 4 -4z',
      fill: 0xFFDDF7F2,
    ),
    SceneShape(
      'M196 194h26a4 4 0 0 1 4 4v10a4 4 0 0 1 -4 4h-26a4 4 0 0 1 -4 -4v-10a4 4 0 0 1 4 -4z',
      fill: 0xFFDDF7F2,
    ),
    SceneShape('M0 236h400', stroke: 0xFF6E7F9C, width: 6),
  ],
  AppSceneKind.food: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFF0B5B57),
    SceneShape(
      'M50 156a150 112 0 1 0 300 0a150 112 0 1 0 -300 0z',
      fill: 0xFFF4EFE4,
    ),
    SceneShape(
      'M82 156a118 86 0 1 0 236 0a118 86 0 1 0 -236 0z',
      fill: 0xFFFFFFFF,
    ),
    SceneShape(
      'M110 170c30-70 130-90 180-20-40 50-130 60-180 20z',
      fill: 0xFFE3A857,
    ),
    SceneShape('M120 168c40-48 110-60 160-18', stroke: 0xFFC07F35, width: 6),
    SceneShape(
      'M122 206a24 24 0 1 0 48 0a24 24 0 1 0 -48 0z',
      fill: 0xFFD9573C,
    ),
    SceneShape(
      'M182 214a22 22 0 1 0 44 0a22 22 0 1 0 -44 0z',
      fill: 0xFFF7F3E7,
    ),
    SceneShape(
      'M236 200a20 20 0 1 0 40 0a20 20 0 1 0 -40 0z',
      fill: 0xFF6E9B4B,
    ),
  ],
  AppSceneKind.bike: [
    SceneShape('M0 0h400v300h-400z', fill: 0xFFBFE3E6),
    SceneShape('M0 178c90-30 250-34 400-6v128H0z', fill: 0xFF4D9A77),
    SceneShape('M0 232h400v68H0z', fill: 0xFF3A4660),
    SceneShape(
      'M0 262h50M90 262h50M180 262h50M270 262h50M360 262h40',
      stroke: 0xFFE9EDF2,
      width: 5,
    ),
    SceneShape(
      'M102 222a38 38 0 1 0 76 0a38 38 0 1 0 -76 0z',
      stroke: 0xFF0D1528,
      width: 7,
      round: true,
    ),
    SceneShape(
      'M224 222a38 38 0 1 0 76 0a38 38 0 1 0 -76 0z',
      stroke: 0xFF0D1528,
      width: 7,
      round: true,
    ),
    SceneShape(
      'M140 222l34-62h64l24 62M174 160l34 62 30-62M174 160h-14M208 222h-68M238 160l-4-18h22',
      stroke: 0xFF0D1528,
      width: 7,
      round: true,
    ),
  ],
};
