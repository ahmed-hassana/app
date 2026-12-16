import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class T {
  static const ink = Color(0xFF070B16);
  static const ink2 = Color(0xFF0C1322);
  static const surface = Color(0xFF141C31);
  static const surface2 = Color(0xFF1C2643);
  static const line = Color(0xFF27324F);

  static const azure = Color(0xFF2E7BFF);
  static const cyan = Color(0xFF22D3EE);
  static const mint = Color(0xFF00E0A4);
  static const coral = Color(0xFFFF3B5C);
  static const amber = Color(0xFFFFB020);
  static const violet = Color(0xFF8B5CFF);
  static const rose = Color(0xFFFF6B9D);

  static const text = Color(0xFFEEF1F8);
  static const dim = Color(0xFF94A1BF);
  static const faint = Color(0xFF5F6D8E);

  static const chart = <Color>[azure, mint, amber, violet, cyan, coral, rose];

  static const arabicFallback = <String>[
    'Noto Sans Arabic', 'Geeza Pro', 'Segoe UI', 'Tahoma', 'Arial',
  ];

  static LinearGradient grad(Color a, Color b,
          {Alignment begin = Alignment.topRight,
          Alignment end = Alignment.bottomLeft}) =>
      LinearGradient(colors: [a, b], begin: begin, end: end);

  static const heroGrad = LinearGradient(
    colors: [Color(0xFF1B2C6B), Color(0xFF123A5E), Color(0xFF0B2E45)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  static TextStyle ts(double size,
          {FontWeight w = FontWeight.w600,
          Color c = text,
          double h = 1.35,
          bool tabular = false}) =>
      TextStyle(
        fontSize: size,
        fontWeight: w,
        color: c,
        height: h,
        fontFamilyFallback: arabicFallback,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : const [],
      );

  static ThemeData theme(Color accent) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ).copyWith(
      surface: surface,
      onSurface: text,
      primary: accent,
      secondary: mint,
      error: coral,
      outline: line,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: Colors.transparent,
      fontFamilyFallback: arabicFallback,
      splashFactory: InkSparkle.splashFactory,
      textTheme: TextTheme(
        displaySmall: ts(30, w: FontWeight.w800),
        headlineMedium: ts(24, w: FontWeight.w800),
        headlineSmall: ts(20, w: FontWeight.w700),
        titleLarge: ts(18, w: FontWeight.w700),
        titleMedium: ts(15, w: FontWeight.w700),
        bodyLarge: ts(14.5, w: FontWeight.w500, h: 1.5),
        bodyMedium: ts(13, w: FontWeight.w500, c: dim, h: 1.5),
        bodySmall: ts(11.5, w: FontWeight.w600, c: faint),
        labelLarge: ts(13, w: FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ink.withOpacity(.72),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: ts(17, w: FontWeight.w800),
        iconTheme: const IconThemeData(color: text, size: 21),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: DividerThemeData(color: line.withOpacity(.7), thickness: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surface2,
        side: const BorderSide(color: line),
        labelStyle: ts(12, w: FontWeight.w700),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ink2.withOpacity(.85),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        hintStyle: ts(13, c: faint, w: FontWeight.w500),
        labelStyle: ts(13, c: dim),
        prefixIconColor: dim,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          textStyle: ts(14, w: FontWeight.w800),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: const BorderSide(color: line),
          textStyle: ts(13, w: FontWeight.w700),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: ts(13, w: FontWeight.w700),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ink.withOpacity(.86),
        surfaceTintColor: Colors.transparent,
        indicatorColor: accent.withOpacity(.20),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => ts(10.5,
              w: FontWeight.w700,
              c: s.contains(WidgetState.selected) ? accent : faint),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 22,
            color: s.contains(WidgetState.selected) ? accent : faint,
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: ts(17, w: FontWeight.w800),
        contentTextStyle: ts(13.5, c: dim, w: FontWeight.w500),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surface2,
        contentTextStyle: ts(12.5, w: FontWeight.w700),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(accent.withOpacity(.55)),
        trackColor: WidgetStatePropertyAll(line.withOpacity(.30)),
        trackBorderColor: const WidgetStatePropertyAll(Colors.transparent),
        thickness: const WidgetStatePropertyAll(5),
        radius: const Radius.circular(8),
        trackVisibility: const WidgetStatePropertyAll(true),
        interactive: true,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: line,
        thumbColor: accent,
        overlayColor: accent.withOpacity(.16),
        trackHeight: 4,
        valueIndicatorColor: accent,
        valueIndicatorTextStyle: ts(12, w: FontWeight.w800),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? accent : faint),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? accent.withOpacity(.32)
                : surface2),
        trackOutlineColor: const WidgetStatePropertyAll(line),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: dim,
        titleTextStyle: ts(14, w: FontWeight.w700),
        subtitleTextStyle: ts(12, c: dim, w: FontWeight.w500),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: line,
        circularTrackColor: line.withOpacity(.4),
      ),
    );
  }
}