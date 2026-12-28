// Drawn by scripts/brand/draw_start_art.py; change it there.
import 'dart:ui';

import '../utils/design_tokens.dart';

/// The member squares on a light ground.
const kubusMarkColoursLight = <Color>[
  KubusProductPalette.foregroundLight,
  KubusProductPalette.artMemberLight,
  KubusProductPalette.kubusMemberLight,
];

/// The member squares on a dark ground.
const kubusMarkColoursDark = <Color>[
  KubusProductPalette.foregroundDark,
  KubusProductPalette.artMemberDark,
  KubusProductPalette.kubusMemberDark,
];

/// The box the outlines below stand in.
const kubusMarkSize = Size(144, 147.802);

/// The ink squares of the a.k mark.
const kubusMarkInk = <List<Offset>>[
  <Offset>[
    Offset(0, 9.238),
    Offset(16, 18.475),
    Offset(16, 0),
    Offset(32, 9.238),
    Offset(48, 18.475),
    Offset(48, 36.95),
    Offset(48, 55.426),
    Offset(48, 73.901),
    Offset(48, 92.376),
    Offset(32, 83.138),
    Offset(16, 73.901),
    Offset(16, 55.426),
    Offset(0, 46.188),
    Offset(0, 27.713),
  ],
  <Offset>[
    Offset(16, 18.475),
    Offset(16, 36.95),
    Offset(16, 55.426),
    Offset(32, 64.663),
    Offset(32, 46.188),
    Offset(32, 27.713),
  ],
  <Offset>[
    Offset(96, 9.238),
    Offset(112, 18.475),
    Offset(112, 36.95),
    Offset(112, 55.426),
    Offset(112, 73.901),
    Offset(128, 83.138),
    Offset(128, 64.663),
    Offset(144, 73.901),
    Offset(144, 92.376),
    Offset(128, 83.138),
    Offset(128, 101.614),
    Offset(112, 92.376),
    Offset(112, 110.851),
    Offset(112, 129.326),
    Offset(96, 120.089),
    Offset(96, 101.614),
    Offset(96, 83.138),
    Offset(96, 64.663),
    Offset(96, 46.188),
    Offset(96, 27.713),
  ],
];

/// The art squares of the a.k mark.
const kubusMarkArt = <List<Offset>>[
  <Offset>[
    Offset(64, 83.138),
    Offset(80, 92.376),
    Offset(80, 110.851),
    Offset(64, 101.614),
  ],
];

/// The kubus squares of the a.k mark.
const kubusMarkKubus = <List<Offset>>[
  <Offset>[
    Offset(128, 120.089),
    Offset(144, 129.326),
    Offset(144, 147.802),
    Offset(128, 138.564),
  ],
];
