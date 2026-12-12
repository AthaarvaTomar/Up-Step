import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Finite, reduced-motion-safe fade + upward slide entrance animation.
///
/// Uses [TweenAnimationBuilder] with finite duration so widget tests calling
/// `pumpAndSettle()` complete immediately without hanging timers.
class FadeSlideIn extends StatelessWidget {
  const FadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
    this.offsetY = 12.0,
    this.curve = Curves.easeOutCubic,
  });

  final Widget child;
  final Duration duration;
  final double offsetY;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: duration,
      curve: curve,
      child: child,
      builder: (context, t, inner) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1.0 - t) * offsetY),
            child: inner,
          ),
        );
      },
    );
  }
}

/// Smoothly animates color & geometry transitions on hover for desktop panels
/// and interactive rows.
class DesktopHoverRegion extends StatefulWidget {
  const DesktopHoverRegion({
    super.key,
    required this.builder,
    this.onTap,
    this.cursor = SystemMouseCursors.basic,
  });

  final Widget Function(BuildContext context, bool isHovered) builder;
  final VoidCallback? onTap;
  final MouseCursor cursor;

  @override
  State<DesktopHoverRegion> createState() => _DesktopHoverRegionState();
}

class _DesktopHoverRegionState extends State<DesktopHoverRegion> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final effectiveCursor = widget.onTap != null &&
            widget.cursor == SystemMouseCursors.basic
        ? SystemMouseCursors.click
        : widget.cursor;

    Widget content = MouseRegion(
      cursor: effectiveCursor,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );

    if (widget.onTap != null) {
      content = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: content,
      );
    }

    return content;
  }
}

/// Custom-painted animated radial chronometer / quota dial with tick marks,
/// glowing progress arc, and full accessibility semantics.
class AnimatedRadialGauge extends StatelessWidget {
  const AnimatedRadialGauge({
    super.key,
    required this.progress,
    required this.accentColor,
    required this.center,
    this.size = 228,
    this.strokeWidth = 10,
    this.tickCount = 60,
    this.semanticLabel,
    this.semanticValue,
  });

  final double progress;
  final Color accentColor;
  final Widget center;
  final double size;
  final double strokeWidth;
  final int tickCount;
  final String? semanticLabel;
  final String? semanticValue;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    final disableMotion = MediaQuery.disableAnimationsOf(context);
    final trackColor = accentColor.withValues(alpha: 0.14);
    final tickColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.16);

    return Semantics(
      label: semanticLabel,
      value: semanticValue,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: clamped, end: clamped),
        duration: disableMotion
            ? Duration.zero
            : const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
        builder: (context, animatedProgress, child) {
          return AnimatedContainer(
            duration: disableMotion
                ? Duration.zero
                : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  accentColor.withValues(alpha: 0.12),
                  accentColor.withValues(alpha: 0.02),
                ],
              ),
            ),
            child: CustomPaint(
              painter: _RadialGaugePainter(
                progress: animatedProgress,
                accentColor: accentColor,
                trackColor: trackColor,
                tickColor: tickColor,
                strokeWidth: strokeWidth,
                tickCount: tickCount,
              ),
              child: Center(child: child),
            ),
          );
        },
        child: center,
      ),
    );
  }
}

class _RadialGaugePainter extends CustomPainter {
  const _RadialGaugePainter({
    required this.progress,
    required this.accentColor,
    required this.trackColor,
    required this.tickColor,
    required this.strokeWidth,
    required this.tickCount,
  });

  final double progress;
  final Color accentColor;
  final Color trackColor;
  final Color tickColor;
  final double strokeWidth;
  final int tickCount;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - strokeWidth;

    // Subtle outer precision tick ring.
    if (tickCount > 0) {
      final tickPaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.4;
      final activeTicks = (progress * tickCount).round();

      for (var i = 0; i < tickCount; i++) {
        final isMajor = i % 5 == 0;
        final angle = -math.pi / 2 + (2 * math.pi * i / tickCount);
        final outerR = radius + strokeWidth * 0.85;
        final innerR = outerR - (isMajor ? 6.0 : 3.2);
        tickPaint.color = i <= activeTicks
            ? accentColor.withValues(alpha: isMajor ? 0.65 : 0.35)
            : tickColor;
        canvas.drawLine(
          Offset(
            center.dx + innerR * math.cos(angle),
            center.dy + innerR * math.sin(angle),
          ),
          Offset(
            center.dx + outerR * math.cos(angle),
            center.dy + outerR * math.sin(angle),
          ),
          tickPaint,
        );
      }
    }

    final arcRect = Rect.fromCircle(center: center, radius: radius - 6);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius - 6, trackPaint);

    if (progress > 0.001) {
      final sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
      final glowPaint = Paint()
        ..color = accentColor.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 6
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawArc(arcRect, -math.pi / 2, sweep, false, glowPaint);

      final arcPaint = Paint()
        ..color = accentColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(arcRect, -math.pi / 2, sweep, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(_RadialGaugePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

/// Smoothly animates between numeric values (e.g. cache size, streak count,
/// or progress percentage).
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.compact = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 13 : 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.15,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
