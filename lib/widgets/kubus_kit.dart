/// # Kubus UI Kit — canonical component index
///
/// Import this file when building screens. If a component you need exists
/// here, you MUST use it instead of hand-rolling. Decision table:
///
/// | Need | Use |
/// |---|---|
/// | Screen background | `KubusProductBackground` |
/// | Page identity / hero context (never lists, forms, settings) | `KubusAtmosphere` |
/// | Decorative oversized contextual symbol | `KubusGhostGlyph` |
/// | Destination shortcut tile | `KubusActionTile` |
/// | Spatial/media overlay | `LiquidGlassPanel` / `LiquidGlassCard` (explicit) |
/// | Bottom sheet | `BackdropGlassSheet` (inside `showModalBottomSheet`) |
/// | Dialog | `KubusAlertDialog` via `showKubusDialog` |
/// | Primary/secondary/quiet/destructive action | `KubusButton` |
/// | Icon button on glass/map | `KubusGlassIconButton` |
/// | Status/count/label pill | `KubusBadge` |
/// | Text input | `KubusFormTextField` (creator flows: `CreatorTextField`) |
/// | Search input | `KubusSearchBar` |
/// | Screen/section header | `KubusScreenHeader` |
/// | Empty state | `EmptyStateCard` |
/// | Loading (inline/indeterminate) | `InlineLoading` / `InlineProgress` (never raw `CircularProgressIndicator`) |
/// | Determinate meter (vote share, upload %, usage) | `KubusMeterBar` (never a raw Material progress bar) |
/// | Toast/snackbar | `KubusSnackbar` |
/// | Borders | `KubusBorders.*` (never raw `Border.all`) |
///
/// Colors: `KubusColorRoles.of(context)` for ground, surfaces, rules, active,
/// focus and semantic status; use `ColorScheme` for Material integration.
/// Map/category colors remain in their data token family. Typography:
/// `KubusTextStyles` or `KubusTypography.content/structural/machine`.
/// Spacing/radius: `KubusSpacing`, `KubusRadius`. Enforced by
/// `packages/kubus_lints`.
library;

export '../utils/design_tokens.dart';
export '../utils/kubus_color_roles.dart';
export 'common/kubus_action_tile.dart';
export 'common/kubus_atmosphere.dart';
export 'common/kubus_badge.dart';
export 'common/kubus_meter_bar.dart';
export 'common/kubus_glass_icon_button.dart';
export 'common/kubus_screen_header.dart';
export 'empty_state_card.dart';
export 'glass_components.dart';
export 'inline_loading.dart';
export 'inline_progress.dart';
export 'kubus_button.dart';
export 'kubus_snackbar.dart';
export 'search/kubus_search_bar.dart';
