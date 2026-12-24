import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// App theming: the MS Engineering Labs design system over Material 3
/// (DESIGN.md §12.11).
///
/// **Every colour is written, none is derived.** The scheme used to come from
/// `ColorScheme.fromSeed` and one blue, which tinted every surface towards it.
/// The brand is neutral, so the only hues left on a screen are the ones that
/// mean something: a state, a series, or an error.
///
/// **Layers are told apart by a step in the surface and a hairline**, never by a
/// shadow. Material's own elevation is switched off below, component by
/// component, because each one brings its own default back.
class FlowMapTheme {
  const FlowMapTheme._();

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static const _control = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(Radii.sm)),
  );

  /// The design system's palette in Material's roles.
  ///
  /// Two pairs are not the palette's: `tertiary` is what the app writes a
  /// caution in and `errorContainer` is the band behind a problem, so both come
  /// from [FlowStatus], which already has a colour for each.
  static ColorScheme _scheme(Brightness brightness) {
    final palette = Palette.of(brightness);
    final status = FlowStatus.forBrightness(brightness);
    return ColorScheme(
      brightness: brightness,
      primary: palette.ink,
      onPrimary: palette.ground,
      primaryContainer: palette.surface2,
      onPrimaryContainer: palette.ink,
      secondary: palette.ink,
      onSecondary: palette.ground,
      secondaryContainer: palette.surface2,
      onSecondaryContainer: palette.ink,
      tertiary: status.warning.ink,
      onTertiary: status.warning.fill,
      tertiaryContainer: status.warning.fill,
      onTertiaryContainer: status.warning.ink,
      error: palette.danger,
      onError: palette.onDanger,
      errorContainer: status.critical.fill,
      onErrorContainer: status.critical.ink,
      surface: palette.ground,
      onSurface: palette.ink,
      surfaceDim: palette.ground,
      surfaceBright: palette.surface1,
      surfaceContainerLowest: palette.surface1,
      surfaceContainerLow: palette.surface1,
      surfaceContainer: palette.surface1,
      surfaceContainerHigh: palette.surface1,
      surfaceContainerHighest: palette.surface2,
      onSurfaceVariant: palette.inkMuted,
      // Written in as often as it is drawn with, so it has to be the grey that
      // is legible rather than the hairline.
      outline: palette.inkMuted,
      outlineVariant: palette.line,
      inverseSurface: palette.ink,
      onInverseSurface: palette.ground,
      inversePrimary: palette.ground,
      shadow: Colors.transparent,
      surfaceTint: Colors.transparent,
    );
  }

  /// The design system's type scale in Material's roles (DESIGN.md §12.11 has
  /// the table).
  static final TextTheme _text = () {
    TextStyle step(
      double size,
      double line,
      FontWeight weight, {
      double tracking = 0,
      bool figures = false,
    }) => TextStyle(
      fontFamily: appFontFamily,
      fontSize: size,
      height: line / size,
      fontWeight: weight,
      letterSpacing: tracking * size,
      fontFeatures: figures ? const [FontFeature.tabularFigures()] : null,
    );

    final h1 = step(40, 44, FontWeight.w600, tracking: -0.015);
    final h2 = step(28, 34, FontWeight.w600, tracking: -0.01);
    final h3 = step(20, 28, FontWeight.w500);
    // Everything a table, a form or a chart is set in. Its figures are tabular,
    // so a column of them lines up without each table asking.
    final caption = step(12, 16, FontWeight.w400, figures: true);
    final label = step(12, 16, FontWeight.w500, figures: true);
    final control = step(14, 20, FontWeight.w500, figures: true);
    return TextTheme(
      displayLarge: step(64, 60, FontWeight.w600, tracking: -0.02),
      displayMedium: h1,
      displaySmall: h1,
      headlineLarge: h2,
      headlineMedium: h2,
      headlineSmall: h3,
      titleLarge: h3,
      titleMedium: step(16, 24, FontWeight.w500, figures: true),
      titleSmall: control,
      bodyLarge: step(16, 24, FontWeight.w400, figures: true),
      bodyMedium: step(14, 20, FontWeight.w400, figures: true),
      bodySmall: caption,
      labelLarge: control,
      labelMedium: label,
      labelSmall: label,
    );
  }();

  static ThemeData _build(Brightness brightness) {
    final scheme = _scheme(brightness);
    final palette = Palette.of(brightness);
    final hairline = BorderSide(color: palette.line);
    final card = RoundedRectangleBorder(
      borderRadius: const BorderRadius.all(Radius.circular(Radii.md)),
      side: hairline,
    );
    final floating = _control.copyWith(side: hairline);

    // The focus ring is 2 px wide and stands 2 px clear of the control:
    // `strokeAlign` 1 is a stroke that touches the edge from outside, and each
    // further 2 moves it out by its own width.
    WidgetStateProperty<BorderSide?> ring([BorderSide? rest]) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: palette.focus, width: 2, strokeAlign: 3)
              : rest,
        );

    return ThemeData(
      colorScheme: scheme,
      fontFamily: appFontFamily,
      textTheme: _text,
      scaffoldBackgroundColor: palette.ground,
      // What a `DropdownButton`'s list is filled with. It can have no border, so
      // it is the raised step: on the first one it would vanish into the dialog
      // under it.
      canvasColor: palette.surface2,
      // Desktop, and the screens are dense tables: comfortable rather than
      // standard, which on Windows is otherwise laid out for touch.
      visualDensity: VisualDensity.comfortable,
      // Material's ripple spreads for over half a second. A press still darkens
      // what is pressed.
      splashFactory: NoSplash.splashFactory,
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: const _FadePageTransitionsBuilder(),
        },
      ),

      appBarTheme: AppBarThemeData(
        backgroundColor: palette.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: card,
      ),
      // `material_ui` dims the page behind a dialog to 32 % where Flutter's own
      // Material used 54 %. Kept at 54 %, so moving to it changed nothing here.
      dialogTheme: DialogThemeData(
        backgroundColor: palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: card,
        barrierColor: Colors.black54,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: card,
        dayShape: const WidgetStatePropertyAll(_control),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: floating,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(palette.surface1),
          shadowColor: const WidgetStatePropertyAll(Colors.transparent),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          elevation: const WidgetStatePropertyAll(0),
          shape: const WidgetStatePropertyAll(_control),
          side: WidgetStatePropertyAll(hairline),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(elevation: 0),
      bannerTheme: const MaterialBannerThemeData(elevation: 0),
      tooltipTheme: TooltipThemeData(
        decoration: ShapeDecoration(color: palette.ink, shape: _control),
        textStyle: _text.bodySmall?.copyWith(color: palette.ground),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring()),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surface1,
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring(hairline)),
      ),
      // Quieter than the outlined one beside it: text alone, in the second grey.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.inkMuted,
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring()),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(_control),
          side: ring(),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: palette.surface1,
          foregroundColor: palette.inkMuted,
          selectedBackgroundColor: palette.surface2,
          selectedForegroundColor: palette.ink,
          side: hairline,
          elevation: 0,
          shape: _control,
        ),
      ),
      chipTheme: ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        selectedColor: palette.surface2,
        side: hairline,
        shape: _control,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        // A cell nobody can type into is not an input, so it is not filled like
        // one.
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? Colors.transparent
              : palette.surface2,
        ),
        // One border for every state, so that a field asking for no border at
        // all still gets none: a theme's `enabledBorder` would win over it.
        border: WidgetStateInputBorder.resolveWith(
          (states) => OutlineInputBorder(
            borderRadius: const BorderRadius.all(Radius.circular(Radii.sm)),
            borderSide: BorderSide(
              color: states.contains(WidgetState.error)
                  ? palette.danger
                  : states.contains(WidgetState.focused)
                  ? palette.focus
                  : palette.line,
              width: states.contains(WidgetState.focused) ? 2 : 1,
            ),
          ),
        ),
      ),

      // The rules an open `ExpansionTile` draws read the first, a `Divider` the
      // second.
      dividerColor: palette.line,
      dividerTheme: DividerThemeData(color: palette.line),
      // What is chosen used to be told by the accent's blue. There is no accent,
      // so a chosen row is filled.
      listTileTheme: ListTileThemeData(
        selectedColor: palette.ink,
        selectedTileColor: palette.surface2,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: palette.ground,
        indicatorColor: palette.surface2,
        indicatorShape: _control,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: palette.ink,
        unselectedLabelColor: palette.inkMuted,
        dividerColor: palette.line,
        // Material's underline is rounded and stretches as it travels.
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: palette.ink, width: 2),
        ),
        indicatorAnimation: TabIndicatorAnimation.linear,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearTrackColor: palette.surface2,
      ),
      scrollbarTheme: const ScrollbarThemeData(radius: Radius.zero),
    );
  }
}

/// One page fades in over the other. Material's own zoom runs for 300 ms.
class _FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadePageTransitionsBuilder();

  @override
  Duration get transitionDuration => Motion.base;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: animation.drive(CurveTween(curve: Motion.curve)),
    child: child,
  );
}
