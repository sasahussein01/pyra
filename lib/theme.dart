import 'package:flutter/material.dart';

/// Spacing scale.
class Space {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x7 = 32;
  static const double x8 = 44;
}

/// Corner radii.
class Radii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 22;
  static const double xl = 28;
  static const double pill = 999;
}

/// One accent, calm neutrals, and status colours that stay AA on their own
/// background. Light and dark are separate palettes, not a filter.
class AppColors {
  const AppColors({
    required this.bg,
    required this.bgAlt,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.primary,
    required this.onPrimary,
    required this.primarySoft,
    required this.danger,
    required this.dangerSoft,
    required this.warn,
    required this.warnSoft,
    required this.success,
    required this.successSoft,
  });

  final Color bg;
  final Color bgAlt;
  final Color surface;
  final Color surfaceAlt;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color line;
  final Color primary;
  final Color onPrimary;
  final Color primarySoft;
  final Color danger;
  final Color dangerSoft;
  final Color warn;
  final Color warnSoft;
  final Color success;
  final Color successSoft;

  static const light = AppColors(
    bg: Color(0xFFEEF1F8),
    bgAlt: Color(0xFFE2E8F6),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF5F7FD),
    ink: Color(0xFF0D1220),
    inkSoft: Color(0xFF4A5468),
    inkFaint: Color(0xFF858FA6),
    line: Color(0xFFDCE2F0),
    primary: Color(0xFF3B54E8),
    onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFE6E9FF),
    danger: Color(0xFFD22B3A),
    dangerSoft: Color(0xFFFDE8EA),
    warn: Color(0xFF9A5B00),
    warnSoft: Color(0xFFFFF2DB),
    success: Color(0xFF0B8A61),
    successSoft: Color(0xFFDFF6EC),
  );

  static const dark = AppColors(
    bg: Color(0xFF07090F),
    bgAlt: Color(0xFF0D1119),
    surface: Color(0xFF131826),
    surfaceAlt: Color(0xFF1A2032),
    ink: Color(0xFFEEF2FB),
    inkSoft: Color(0xFFA3ADC3),
    inkFaint: Color(0xFF6C7690),
    line: Color(0xFF242C3E),
    primary: Color(0xFF8E9EFF),
    onPrimary: Color(0xFF0A0E18),
    primarySoft: Color(0xFF1D2440),
    danger: Color(0xFFFF6B76),
    dangerSoft: Color(0xFF341A20),
    warn: Color(0xFFF3B84E),
    warnSoft: Color(0xFF2E2410),
    success: Color(0xFF3BD9A0),
    successSoft: Color(0xFF10291F),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// A syntax palette. The editor owns its own colours so code never inherits
/// the app accent, exactly like a desktop IDE.
class EditorPalette {
  const EditorPalette({
    required this.id,
    required this.label,
    required this.bg,
    required this.gutterBg,
    required this.text,
    required this.comment,
    required this.keyword,
    required this.string,
    required this.number,
    required this.function,
    required this.klass,
    required this.builtin,
    required this.operator,
    required this.selfName,
    required this.decorator,
    required this.lineHighlight,
    required this.gutterText,
    required this.selection,
  });

  final String id;
  final String label;
  final Color bg;
  final Color gutterBg;
  final Color text;
  final Color comment;
  final Color keyword;
  final Color string;
  final Color number;
  final Color function;
  final Color klass;
  final Color builtin;
  final Color operator;
  final Color selfName;
  final Color decorator;
  final Color lineHighlight;
  final Color gutterText;
  final Color selection;

  static const solarizedDark = EditorPalette(
    id: 'solarized_dark',
    label: 'Solarized Dark',
    bg: Color(0xFF002B36),
    gutterBg: Color(0xFF002730),
    text: Color(0xFF93A1A1),
    comment: Color(0xFF5F7A80),
    keyword: Color(0xFFB58900),
    string: Color(0xFF2AA198),
    number: Color(0xFFD33682),
    function: Color(0xFF268BD2),
    klass: Color(0xFFCB4B16),
    builtin: Color(0xFF6C71C4),
    operator: Color(0xFF839496),
    selfName: Color(0xFFD33682),
    decorator: Color(0xFF859900),
    lineHighlight: Color(0xFF073642),
    gutterText: Color(0xFF4E6B72),
    selection: Color(0xFF0F4A5A),
  );

  static const solarizedLight = EditorPalette(
    id: 'solarized_light',
    label: 'Solarized Light',
    bg: Color(0xFFFDF6E3),
    gutterBg: Color(0xFFF5EEDC),
    text: Color(0xFF586E75),
    comment: Color(0xFF93A1A1),
    keyword: Color(0xFF859900),
    string: Color(0xFF2AA198),
    number: Color(0xFFD33682),
    function: Color(0xFF268BD2),
    klass: Color(0xFFB58900),
    builtin: Color(0xFF6C71C4),
    operator: Color(0xFF657B83),
    selfName: Color(0xFFD33682),
    decorator: Color(0xFFCB4B16),
    lineHighlight: Color(0xFFF0E9D6),
    gutterText: Color(0xFFA6B2B2),
    selection: Color(0xFFD8E4E4),
  );

  static const oneDark = EditorPalette(
    id: 'one_dark',
    label: 'One Dark',
    bg: Color(0xFF282C34),
    gutterBg: Color(0xFF23262E),
    text: Color(0xFFABB2BF),
    comment: Color(0xFF5C6370),
    keyword: Color(0xFFC678DD),
    string: Color(0xFF98C379),
    number: Color(0xFFD19A66),
    function: Color(0xFF61AFEF),
    klass: Color(0xFFE5C07B),
    builtin: Color(0xFF56B6C2),
    operator: Color(0xFF89DDFF),
    selfName: Color(0xFFE06C75),
    decorator: Color(0xFF56B6C2),
    lineHighlight: Color(0xFF2F343F),
    gutterText: Color(0xFF636D83),
    selection: Color(0xFF3E4451),
  );

  static const midnight = EditorPalette(
    id: 'midnight',
    label: 'Midnight',
    bg: Color(0xFF0B0F18),
    gutterBg: Color(0xFF090C14),
    text: Color(0xFFD6E1F5),
    comment: Color(0xFF5A6B85),
    keyword: Color(0xFF8FA6FF),
    string: Color(0xFF6FD3A8),
    number: Color(0xFFE6A96B),
    function: Color(0xFF7FC8FF),
    klass: Color(0xFFF2C97D),
    builtin: Color(0xFFB99CFF),
    operator: Color(0xFF9FB0C9),
    selfName: Color(0xFFF2A0A0),
    decorator: Color(0xFF7FD1C8),
    lineHighlight: Color(0xFF141A27),
    gutterText: Color(0xFF4C5B72),
    selection: Color(0xFF1E2A44),
  );

  static const paper = EditorPalette(
    id: 'paper',
    label: 'Paper',
    bg: Color(0xFFFFFFFF),
    gutterBg: Color(0xFFF7F8FC),
    text: Color(0xFF1D2433),
    comment: Color(0xFF8B95A8),
    keyword: Color(0xFFA626A4),
    string: Color(0xFF0A7D5A),
    number: Color(0xFFB4560B),
    function: Color(0xFF2E5FE8),
    klass: Color(0xFF8A5A00),
    builtin: Color(0xFF6C3BD1),
    operator: Color(0xFF4A5468),
    selfName: Color(0xFFC0392B),
    decorator: Color(0xFF0A7D5A),
    lineHighlight: Color(0xFFF3F5FB),
    gutterText: Color(0xFFAEB6C6),
    selection: Color(0xFFD9E2FB),
  );

  static const all = <EditorPalette>[
    solarizedDark,
    solarizedLight,
    oneDark,
    midnight,
    paper,
  ];

  static EditorPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => solarizedDark);

  /// `auto` follows the app theme: a light code surface in light mode and a
  /// dark one in dark mode, so the switch is not just chrome.
  static EditorPalette resolve(String id, Brightness brightness) {
    if (id == 'auto' || id.isEmpty) {
      return brightness == Brightness.dark ? solarizedDark : solarizedLight;
    }
    return byId(id);
  }
}

/// App theme. The font is Inter; code is JetBrains Mono, both bundled so the
/// app looks the same on every phone and needs no network for fonts.
ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;
  final base = ThemeData(brightness: brightness, useMaterial3: true);
  final text = base.textTheme.apply(
    fontFamily: 'Inter',
    bodyColor: c.ink,
    displayColor: c.ink,
  );
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: c.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.primary,
      brightness: brightness,
    ).copyWith(
      primary: c.primary,
      surface: c.surface,
      error: c.danger,
      onPrimary: c.onPrimary,
    ),
    textTheme: text.copyWith(
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    ),
    splashFactory: InkSparkle.splashFactory,
    dividerColor: c.line,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.surface,
      contentTextStyle: TextStyle(color: c.ink, fontFamily: 'Inter'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
    ),
  );
}

/// The soft backdrop the glass refracts. Two slow colour fields behind a
/// vertical wash, so panels read as glass instead of flat translucency.
class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xFF080B12), Color(0xFF0B1020), Color(0xFF06080D)]
                  : const [Color(0xFFF3F6FF), Color(0xFFE8EDFB), Color(0xFFF7F4FF)],
            ),
          ),
        ),
        Positioned(
          top: -120,
          right: -80,
          child: _Blob(
            color: c.primary.withValues(alpha: dark ? 0.30 : 0.22),
            size: 340,
          ),
        ),
        Positioned(
          bottom: -140,
          left: -100,
          child: _Blob(
            color: (dark ? const Color(0xFF1FC8A9) : const Color(0xFF6EE7D0))
                .withValues(alpha: dark ? 0.18 : 0.28),
            size: 380,
          ),
        ),
        child,
      ],
    );
  }
}

class _Blob extends StatelessWidget {
  const _Blob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}
