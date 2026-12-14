import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'theme.dart';

/// The app's glass surface.
///
/// Built on [AdaptiveGlass]: the full shader on Impeller, a calibrated
/// lightweight one on Skia, so the material never silently disappears on a
/// device that cannot run the premium path. The tint stays fairly solid so
/// code and body text keep their contrast; the glass reads as glass through
/// the blurred edge and the specular rim, not through transparency.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = Radii.lg,
    this.padding = const EdgeInsets.all(Space.x4),
    this.blur = 26,
    this.thickness = 16,
    this.tint,
    this.opacity,
    this.fill = false,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double blur;
  final double thickness;
  final Color? tint;
  final double? opacity;

  /// Stretch to the space offered instead of hugging the child. Needed for
  /// full-page surfaces such as the console.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = AppColors.of(context);
    final base = tint ?? (dark ? const Color(0xFF141A27) : const Color(0xFFFFFFFF));
    final alpha = opacity ?? (dark ? 0.58 : 0.62);
    return AdaptiveGlass(
      shape: LiquidRoundedSuperellipse(
        borderRadius: radius,
        side: BorderSide(
          color: dark
              ? Colors.white.withValues(alpha: 0.10)
              : Colors.white.withValues(alpha: 0.85),
          width: 1,
        ),
      ),
      settings: LiquidGlassSettings(
        blur: blur,
        thickness: thickness,
        glassColor: base.withValues(alpha: alpha),
        lightIntensity: dark ? 0.30 : 0.55,
        lightAngle: 2.6,
        saturation: 1.18,
        refractiveIndex: 1.12,
        fresnelStrength: 0.7,
        shadowElevation: dark ? 0.4 : 1.0,
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.08),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      quality: GlassQuality.standard,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: dark ? 0.06 : 0.30),
                      Colors.white.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 0.6],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: padding,
            child: fill ? SizedBox.expand(child: child) : child,
          ),
        ],
      ),
    ).withHairline(c, radius);
  }
}

extension on Widget {
  Widget withHairline(AppColors c, double radius) {
    return Stack(
      children: [
        this,
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: c.line.withValues(alpha: 0.55), width: 1),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A true black bar that also covers the system status bar, used by every
/// page so the chrome stays one colour.
class BlackBar extends StatelessWidget {
  const BlackBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: child,
    );
  }
}

/// A compact status pill: errors, warnings, python version.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.onTap,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.pill),
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round action button that starts a run.
class RunFab extends StatelessWidget {
  const RunFab({super.key, required this.onPressed, this.busy = false});

  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c.line),
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.primary,
          ),
          child: InkWell(
            onTap: busy ? null : onPressed,
            child: Center(
              child: busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Icon(Icons.play_arrow_rounded, size: 34, color: c.onPrimary),
            ),
          ),
        ),
      ),
    );
  }
}
