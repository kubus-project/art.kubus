import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:ui' show PlatformDispatcher;

import '../utils/kubus_slider_track.dart';
import '../services/web_page_theme.dart';
import '../utils/app_animations.dart';
import '../utils/app_color_utils.dart';
import '../utils/kubus_color_roles.dart';
import '../utils/kubus_family_tokens.dart';
import '../utils/design_tokens.dart';

/// Modern theme provider with multiple theme options and persistence
class ThemeProvider with ChangeNotifier, WidgetsBindingObserver {
  static const String _themeKey = 'app_theme_mode';
  static const String _accentColorKey = 'accent_color';

  ThemeMode _themeMode = ThemeMode.system; // Default to system theme
  Color _accentColor = KubusProductPalette.activeLight;
  bool _isInitialized = false;

  ThemeProvider() {
    WidgetsBinding.instance.addObserver(this);
    _loadThemePreferences();
  }

  // Getters
  ThemeMode get themeMode => _themeMode;
  // Store the default once so changing brightness also changes its shade.
  Color _accentFor(Brightness brightness) =>
      _accentColor == KubusProductPalette.activeLight &&
              brightness == Brightness.dark
          ? KubusProductPalette.activeDark
          : _accentColor;

  Color get accentColor => _accentFor(getCurrentBrightness());
  Color get selectedAccentChoice => _accentColor;
  // Returns a contrasting text color suitable for accentColor (onAccent).
  // Uses the same WCAG-optimal resolver as the ColorScheme on* pairs so
  // accent foregrounds agree everywhere.
  Color get onAccentColor => AppColorUtils.onColor(accentColor);

  bool get isInitialized => _isInitialized;

  // Enhanced theme detection that properly handles system mode
  bool get isDarkMode {
    switch (_themeMode) {
      case ThemeMode.dark:
        return true;
      case ThemeMode.light:
        return false;
      case ThemeMode.system:
        return PlatformDispatcher.instance.platformBrightness ==
            Brightness.dark;
    }
  }

  bool get isLightMode {
    switch (_themeMode) {
      case ThemeMode.light:
        return true;
      case ThemeMode.dark:
        return false;
      case ThemeMode.system:
        return PlatformDispatcher.instance.platformBrightness ==
            Brightness.light;
    }
  }

  bool get isSystemMode => _themeMode == ThemeMode.system;

  // Available accent colors: colorful, but still sober enough for the core UI.
  static const List<Color> availableAccentColors = [
    KubusColors.primary,
    Color(0xFF0F4C81), // Deep blue
    Color(0xFF3B6EA5), // Steel blue
    Color(0xFF2F6B4F), // Forest green
    Color(0xFF7A2E2E), // Oxblood
    Color(0xFFB8860B), // Amber gold
    Color(0xFFB85C38), // Terracotta
    Color(0xFF4B5D67), // Slate
    Color(0xFF485A96), // Indigo
  ];

  // Load theme preferences from storage
  Future<void> _loadThemePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Load theme mode
      final themeModeIndex = prefs.getInt(_themeKey) ?? ThemeMode.system.index;
      _themeMode = ThemeMode.values[themeModeIndex];

      // Load accent color
      final accentColorValue = prefs.getInt(_accentColorKey) ??
          KubusProductPalette.activeLight.toARGB32();
      // Preferences also contain the old default after a theme-only change.
      _accentColor = accentColorValue == 0xFF00766A
          ? KubusProductPalette.activeLight
          : Color(accentColorValue);

      _isInitialized = true;
      _dressPage();
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading theme preferences: $e');
      _isInitialized = true;
      notifyListeners();
    }
  }

  Future<void> _storeChoice(String key, int value) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      if (!await prefs.setInt(key, value)) {
        throw StateError('Theme choice not stored');
      }
    } catch (_) {
      await prefs.reload();
      rethrow;
    }
  }

  /// Uses [mode] and remembers it. A device that refuses to remember still gets
  /// it for this visit, unless [mustStore]: then the mode stays and the refusal
  /// is thrown.
  Future<void> setThemeMode(ThemeMode mode, {bool mustStore = false}) async {
    if (mode == _themeMode) return;
    try {
      await _storeChoice(_themeKey, mode.index);
    } catch (e) {
      if (mustStore) rethrow;
      debugPrint('Theme mode not stored: $e');
    }
    _themeMode = mode;
    _dressPage();
    notifyListeners();
  }

  void _dressPage() =>
      setWebPageTheme(dark: getCurrentBrightness() == Brightness.dark);

  /// As [setThemeMode], for the accent colour.
  Future<void> setAccentColor(Color color, {bool mustStore = false}) async {
    if (color == _accentColor) return;
    try {
      await _storeChoice(_accentColorKey, color.toARGB32());
    } catch (e) {
      if (mustStore) rethrow;
      debugPrint('Accent colour not stored: $e');
    }
    _accentColor = color;
    notifyListeners();
  }

  // Toggle between light and dark mode
  Future<void> toggleTheme() async {
    final newMode =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(newMode);
  }

  // Get current brightness based on theme mode
  Brightness getCurrentBrightness() {
    switch (_themeMode) {
      case ThemeMode.light:
        return Brightness.light;
      case ThemeMode.dark:
        return Brightness.dark;
      case ThemeMode.system:
        return PlatformDispatcher.instance.platformBrightness;
    }
  }

  @override
  void didChangePlatformBrightness() {
    if (_themeMode == ThemeMode.system) {
      _dressPage();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Focus fill for Material widgets that only paint an overlay on keyboard
  /// focus (list tiles, chips, tabs, icon-less InkWells). Alpha is the lowest
  /// value at which the filled edge reaches 3:1 against the page (WCAG 1.4.11),
  /// checked by test/design/product_v5_focus_contrast_test.dart.
  static const double _focusFillAlphaDark = 0.8;
  static const double _focusFillAlphaLight = 0.8;

  /// Keyboard focus style for Material text buttons, for surfaces that replace
  /// the theme's text button style (for example the auth entry shell) so they
  /// keep the same focus indicator.
  static ButtonStyle keyboardFocusTextButtonStyle(Color focus) => ButtonStyle(
        backgroundColor:
            const WidgetStatePropertyAll<Color>(Colors.transparent),
        side: _keyboardFocusSide(focus),
      );

  static const OutlinedBorder _square = RoundedRectangleBorder();

  /// Every Material button family is square, never the Material stadium or
  /// circle. Call sites that need another shape set their own.
  static const WidgetStateProperty<OutlinedBorder?> _controlShape =
      WidgetStatePropertyAll<OutlinedBorder?>(_square);

  /// Keyboard focus ring for Material text and outlined buttons: a 2 px
  /// family focus side. [WidgetState.focused] is true whenever the button
  /// holds focus, including after a pointer press, so the side also requires
  /// keyboard highlight ([FocusHighlightMode.traditional]). Otherwise the
  /// button keeps its own side.
  static WidgetStateProperty<BorderSide?> _keyboardFocusSide(Color focus) =>
      WidgetStateProperty.resolveWith<BorderSide?>(
        (states) => states.contains(WidgetState.focused) &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional
            ? BorderSide(color: focus, width: 2)
            : null,
      );

  // Dark theme data
  ThemeData get darkTheme => _familyTheme(
        roles: KubusColorRoles.dark,
        family: KubusFamilyColors.dark,
        scheme: const ColorScheme.dark(),
        onSecondary: KubusProductPalette.foregroundLight,
        focusFillAlpha: _focusFillAlphaDark,
      );

  // Light theme data
  ThemeData get lightTheme => _familyTheme(
        roles: KubusColorRoles.light,
        family: KubusFamilyColors.light,
        scheme: const ColorScheme.light(),
        onSecondary: Colors.white,
        focusFillAlpha: _focusFillAlphaLight,
      );

  /// What the base gives every screen: flat and square. No radius, shadow,
  /// elevation, gradient or hairline comes from here. A field and a menu have
  /// the 2 px ink frame of the family; nothing else has a frame.
  ///
  /// Primary, secondary and tertiary use the family blue.
  /// The person's saved accent is provided separately
  /// through [KubusColorRoles] for explicit personal highlights.
  ThemeData _familyTheme({
    required KubusColorRoles roles,
    required KubusFamilyColors family,
    required ColorScheme scheme,
    required Color onSecondary,
    required double focusFillAlpha,
  }) {
    final focusFill = roles.focus.withValues(alpha: focusFillAlpha);
    final frame = OutlineInputBorder(
      borderRadius: BorderRadius.zero,
      borderSide: BorderSide(color: family.ink, width: 2),
    );
    final textTheme = KubusTypography.textTheme.apply(
      bodyColor: family.ink,
      displayColor: family.ink,
    );
    final menuFrame = RoundedRectangleBorder(
      side: BorderSide(color: family.ink, width: 2),
    );
    // KubusFamilyType.control, which needs a page to be read from.
    final menuWords = KubusTypography.content(
      fontSize: 17,
      height: 21 / 17,
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
    );
    Color menuInk(Set<WidgetState> states) =>
        states.contains(WidgetState.disabled) ? family.secondary : family.ink;
    // A filled button that cannot be pressed yet stands on the offset (R63.1),
    // whatever its colour is otherwise.
    WidgetStateProperty<Color?> fill(Color? on) =>
        WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? family.offset : on);
    WidgetStateProperty<Color?> onFill(Color? on) =>
        WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled)
                ? (scheme.brightness == Brightness.dark
                    ? family.ink
                    : family.secondary)
                : on);
    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      textTheme: textTheme,
      pageTransitionsTheme: AppAnimations.pageTransitionsTheme,
      // Material's default focus fill is neutral; the family focus role keeps
      // Material-drawn focus on-brand. The indicator itself is KubusFocusRing,
      // not this fill.
      focusColor: focusFill,
      colorScheme: scheme.copyWith(
        primary: roles.active,
        onPrimary: roles.onActive,
        secondary: roles.secondary,
        onSecondary: onSecondary,
        tertiary: roles.active,
        onTertiary: roles.onActive,
        surface: roles.surface,
        onSurface: roles.foreground,
        surfaceTint: Colors.transparent,
        primaryContainer: roles.surfaceRaised,
        onPrimaryContainer: roles.foreground,
        secondaryContainer: roles.surfaceRaised,
        onSecondaryContainer: roles.foreground,
        tertiaryContainer: roles.surfaceRaised,
        onTertiaryContainer: roles.foreground,
        outline: roles.rule,
        outlineVariant: roles.ruleStrong,
        error: roles.error,
        onError: roles.onError,
      ),
      // One geometry on every device: a control in a desktop browser is as
      // large and stands where it stands on a phone.
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      scaffoldBackgroundColor: family.ground,
      shadowColor: Colors.transparent,
      dividerTheme: const DividerThemeData(color: Colors.transparent),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: KubusHeaderMetrics.actionHitArea +
            (KubusHeaderMetrics.appBarVerticalPadding * 2),
        iconTheme: IconThemeData(color: family.ink),
        titleTextStyle: KubusTextStyles.screenTitle.copyWith(color: family.ink),
      ),
      cardTheme: CardThemeData(
        color: roles.surface,
        elevation: 0,
        shape: _square,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: roles.surfaceRaised,
        elevation: 0,
        shape: _square,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: roles.surfaceRaised,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: false,
        shape: _square,
      ),
      // One menu for the whole app: the page's ground in an ink frame, its
      // words set as a control's. Flutter has two kinds of menu, both follow.
      popupMenuTheme: PopupMenuThemeData(
        color: family.ground,
        elevation: 0,
        shape: menuFrame,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => menuWords.copyWith(color: menuInk(states)),
        ),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(family.ground),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(menuFrame),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
          shape: const WidgetStatePropertyAll(_square),
          textStyle: WidgetStatePropertyAll(menuWords),
          foregroundColor: WidgetStateProperty.resolveWith(menuInk),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: family.ink),
        textStyle: KubusTextStyles.compactBadge.copyWith(
          fontSize: 15,
          height: 21 / 15,
          color: family.ground,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(elevation: 0, shape: _square),
      chipTheme: const ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        shape: _square,
        side: BorderSide.none,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: _square,
      ),
      checkboxTheme: const CheckboxThemeData(shape: _square),
      // The line and knob of the approved cover drawing. The value stands in
      // words beside every slider, so no bubble says it again.
      sliderTheme: SliderThemeData(
        trackHeight: 2,
        trackShape: KubusSliderTrackShape(family.ink),
        activeTrackColor: family.active,
        inactiveTrackColor: family.ground,
        disabledActiveTrackColor: family.offset,
        disabledInactiveTrackColor: family.ground,
        activeTickMarkColor: Colors.transparent,
        inactiveTickMarkColor: Colors.transparent,
        thumbColor: family.active,
        disabledThumbColor: family.offset,
        overlayColor: family.active.withValues(alpha: 0.16),
        showValueIndicator: ShowValueIndicator.never,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          // Inner ring in the on-active colour: it reads on the active fill.
          side: _keyboardFocusSide(roles.onActive),
          foregroundColor: onFill(roles.onActive),
          backgroundColor: fill(roles.active),
        ).merge(
          ElevatedButton.styleFrom(
            backgroundColor: roles.active,
            foregroundColor: roles.onActive,
            elevation: 0,
            shape: _square,
            padding: const EdgeInsets.symmetric(
              horizontal: KubusSpacing.lg,
              vertical: KubusSpacing.sm + 4,
            ),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: roles.surface,
        border: frame,
        enabledBorder: frame,
        disabledBorder: frame.copyWith(
          borderSide: BorderSide(color: family.offset, width: 2),
        ),
        focusedBorder: frame.copyWith(
          borderSide: BorderSide(color: roles.focus, width: 2),
        ),
        labelStyle: TextStyle(color: roles.foregroundMuted),
        hintStyle: TextStyle(color: roles.foregroundSubtle),
        // Nothing is written smaller than 15 px, and a sentence that says what
        // is wrong is never cut. A label that has moved up is drawn at three
        // quarters of its size: 20 reads as 15.
        floatingLabelStyle: const TextStyle(fontSize: 20),
        helperStyle: const TextStyle(fontSize: 15),
        errorStyle: const TextStyle(fontSize: 15),
        helperMaxLines: 3,
        errorMaxLines: 3,
      ),
      // A text that does something is blue and underlined; without the line a
      // short bold word reads as a heading.
      // A transparent (non-null) background keeps the Material surface a
      // button type, so the focus side is painted for text buttons too.
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith<Color>(
            (states) => states.contains(WidgetState.disabled)
                ? family.secondary
                : family.active,
          ),
          textStyle: WidgetStateProperty.resolveWith<TextStyle?>(
            (states) => textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
              decoration: states.contains(WidgetState.disabled)
                  ? TextDecoration.none
                  : TextDecoration.underline,
            ),
          ),
          shape: _controlShape,
          backgroundColor:
              const WidgetStatePropertyAll<Color>(Colors.transparent),
          side: _keyboardFocusSide(roles.focus),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          shape: _controlShape,
          foregroundColor: onFill(null),
          backgroundColor: fill(null),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: _controlShape,
          side: _keyboardFocusSide(roles.focus),
        ),
      ),
      segmentedButtonTheme: const SegmentedButtonThemeData(
        style: ButtonStyle(shape: _controlShape),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        overlayColor: WidgetStateProperty.resolveWith<Color?>(
          (states) => states.contains(WidgetState.focused) ? focusFill : null,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          shape: _controlShape,
          side: _keyboardFocusSide(roles.focus),
        ),
      ),
      extensions: <ThemeExtension<dynamic>>[
        AppAnimationTheme.defaults,
        roles.copyWith(
          userAccent: _accentFor(scheme.brightness),
          onUserAccent: AppColorUtils.onColor(_accentFor(scheme.brightness)),
        ),
      ],
    );
  }
}
