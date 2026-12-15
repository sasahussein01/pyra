import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    bg: Color(0xFFF1F2F4),
    bgAlt: Color(0xFFE9EAED),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF6F7F8),
    ink: Color(0xFF111214),
    inkSoft: Color(0xFF565B62),
    inkFaint: Color(0xFF8A9098),
    line: Color(0xFFE1E3E7),
    primary: Color(0xFF16181C),
    onPrimary: Color(0xFFFFFFFF),
    primarySoft: Color(0xFFECEDEF),
    danger: Color(0xFFB3352C),
    dangerSoft: Color(0xFFF7EBEA),
    warn: Color(0xFF7A6234),
    warnSoft: Color(0xFFF5F1E8),
    success: Color(0xFF3F6B57),
    successSoft: Color(0xFFEDF2EF),
  );

  static const dark = AppColors(
    bg: Color(0xFF0A0B0C),
    bgAlt: Color(0xFF0F1012),
    surface: Color(0xFF141518),
    surfaceAlt: Color(0xFF191B1E),
    ink: Color(0xFFECEDEF),
    inkSoft: Color(0xFF9CA1A8),
    inkFaint: Color(0xFF6C7178),
    line: Color(0xFF232528),
    primary: Color(0xFFE8E9EB),
    onPrimary: Color(0xFF0A0B0C),
    primarySoft: Color(0xFF1C1E21),
    danger: Color(0xFFD4736B),
    dangerSoft: Color(0xFF241A19),
    warn: Color(0xFFB9A071),
    warnSoft: Color(0xFF1F1C15),
    success: Color(0xFF7FA294),
    successSoft: Color(0xFF171E1B),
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

  /// Graphite: one near-black surface with real, restrained syntax colour.
  /// The hues are desaturated versions of a desktop IDE palette, so code is
  /// readable at a glance without turning into neon.
  static const graphite = EditorPalette(
    id: 'graphite',
    label: 'Graphite',
    bg: Color(0xFF101113),
    gutterBg: Color(0xFF0D0E10),
    text: Color(0xFFC9CDD3),
    comment: Color(0xFF6E747C),
    keyword: Color(0xFFE08A8A),
    string: Color(0xFF8FCE86),
    number: Color(0xFFD9B36A),
    function: Color(0xFF7FB6E8),
    klass: Color(0xFFE3C36E),
    builtin: Color(0xFF9FC6DA),
    operator: Color(0xFF9AA0A7),
    selfName: Color(0xFFE08A8A),
    decorator: Color(0xFFC79BD6),
    lineHighlight: Color(0xFF17191C),
    gutterText: Color(0xFF4E535A),
    selection: Color(0xFF262A30),
  );

  /// Paper: white surface with the same restrained syntax colour in a light
  /// key, checked for AA on white.
  static const paper = EditorPalette(
    id: 'paper',
    label: 'Paper',
    bg: Color(0xFFFFFFFF),
    gutterBg: Color(0xFFF7F7F8),
    text: Color(0xFF23262A),
    comment: Color(0xFF8A9099),
    keyword: Color(0xFFB33540),
    string: Color(0xFF2C7A46),
    number: Color(0xFF95560F),
    function: Color(0xFF1F5FA8),
    klass: Color(0xFF7E6212),
    builtin: Color(0xFF3E5A72),
    operator: Color(0xFF5C636B),
    selfName: Color(0xFFB33540),
    decorator: Color(0xFF6B3E86),
    lineHighlight: Color(0xFFF4F5F6),
    gutterText: Color(0xFFA9AEB4),
    selection: Color(0xFFE6E9ED),
  );

  static const all = <EditorPalette>[
    graphite,
    paper,
    solarizedDark,
    solarizedLight,
    oneDark,
    midnight,
  ];

  static EditorPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => graphite);

  /// `auto` follows the app theme: a light code surface in light mode and a
  /// dark one in dark mode, so the switch is not just chrome.
  static EditorPalette resolve(String id, Brightness brightness) {
    if (id == 'auto' || id.isEmpty) {
      return brightness == Brightness.dark ? graphite : paper;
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
      // Material's defaults are tinted; every container colour in this app is
      // neutral so nothing picks up a stray blue.
      secondaryContainer: c.primarySoft,
      onSecondaryContainer: c.ink,
      primaryContainer: c.primarySoft,
      onPrimaryContainer: c.ink,
      tertiaryContainer: c.primarySoft,
      onTertiaryContainer: c.ink,
      surfaceContainerHighest: c.surfaceAlt,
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

/// A flat, quiet backdrop. No blobs, no glow: the surface is a single very
/// slight vertical wash so glass still has something to sit on.
class AuroraBackdrop extends StatelessWidget {
  const AuroraBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0xFF0C0D0F), Color(0xFF08090A)]
              : const [Color(0xFFF4F5F7), Color(0xFFEDEFF1)],
        ),
      ),
      child: ColoredBox(color: c.bg.withValues(alpha: 0.0), child: child),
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

/// One black app bar for tool screens; content keeps its own light/dark surface.
class PyraAppBar extends AppBar {
  PyraAppBar({required String label, String? subtitle, List<Widget>? actions}) : super(
    toolbarHeight: 56,
    backgroundColor: Colors.black,
    foregroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    scrolledUnderElevation: 0,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    titleTextStyle: const TextStyle(color: Colors.white, fontFamily: 'Inter', fontSize: 17, fontWeight: FontWeight.w700),
    title: subtitle == null ? Text(label) : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFB1B4B8), fontSize: 11.5, fontWeight: FontWeight.w400)),
    ]),
    actions: actions,
    bottom: const PreferredSize(
      preferredSize: Size.fromHeight(1),
      child: DecoratedBox(
        decoration: BoxDecoration(color: Color(0x14FFFFFF)),
        child: SizedBox(height: 1, width: double.infinity),
      ),
    ),
  );
}
