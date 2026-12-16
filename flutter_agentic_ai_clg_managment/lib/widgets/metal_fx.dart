import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A lightweight Flutter-native metallic sheen for prominent controls.
///
/// A restrained, interaction-triggered reflection for primary controls.
class MetalFx extends StatefulWidget {
  const MetalFx({
    required this.child,
    this.preset = MetalPreset.chromatic,
    this.variant = MetalVariant.button,
    this.strength = .48,
    this.innerShadow = true,
    this.paused = false,
    super.key,
  }) : assert(strength >= 0 && strength <= 1);

  final Widget child;
  final MetalPreset preset;
  final MetalVariant variant;
  final double strength;
  final bool innerShadow;
  final bool paused;

  @override
  State<MetalFx> createState() => _MetalFxState();
}

enum MetalPreset { chromatic, silver, gold }

enum MetalVariant { button, circle }

class _MetalFxState extends State<MetalFx> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  Offset? _pointer;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didUpdateWidget(covariant MetalFx oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) {
      if (widget.paused) {
        _motion.stop();
      } else {
        _motion.forward(from: 0);
      }
    }
  }

  void _playEffect() {
    if (!widget.paused) _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _trackPointer(Offset position) {
    final render = context.findRenderObject();
    if (render is! RenderBox || !render.hasSize || render.size.isEmpty) return;
    final size = render.size;
    final next = Offset(
      (position.dx / size.width).clamp(0.0, 1.0),
      (position.dy / size.height).clamp(0.0, 1.0),
    );
    if (_pointer != next) setState(() => _pointer = next);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: MouseRegion(
        onEnter: (_) {
          setState(() => _hovered = true);
          _playEffect();
        },
        onHover: (event) => _trackPointer(event.localPosition),
        onExit: (_) => setState(() {
          _hovered = false;
          _pointer = null;
        }),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (event) {
            setState(() => _pressed = true);
            _trackPointer(event.localPosition);
            _playEffect();
          },
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _motion,
                    builder: (context, _) => CustomPaint(
                      painter: _MetalPainter(
                        phase: _motion.value,
                        pointer: _pointer,
                        hovered: _hovered,
                        pressed: _pressed,
                        strength: widget.strength,
                        preset: widget.preset,
                        variant: widget.variant,
                        dark: isDark,
                        innerShadow: widget.innerShadow,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetalPainter extends CustomPainter {
  const _MetalPainter({
    required this.phase,
    required this.pointer,
    required this.hovered,
    required this.pressed,
    required this.strength,
    required this.preset,
    required this.variant,
    required this.dark,
    required this.innerShadow,
  });

  final double phase;
  final Offset? pointer;
  final bool hovered;
  final bool pressed;
  final double strength;
  final MetalPreset preset;
  final MetalVariant variant;
  final bool dark;
  final bool innerShadow;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strength == 0) return;
    final rect = Offset.zero & size;
    final radius = variant == MetalVariant.circle
        ? size.shortestSide / 2
        : math.min(size.height / 2, 18.0);
    final shape = RRect.fromRectAndRadius(
      rect.deflate(.7),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(shape);
    canvas.save();
    canvas.clipPath(path);

    final accent = switch (preset) {
      MetalPreset.chromatic =>
        dark ? const Color(0xFF89E7F2) : const Color(0xFF497EEB),
      MetalPreset.silver =>
        dark ? const Color(0xFFE0E7F1) : const Color(0xFF8693A5),
      MetalPreset.gold =>
        dark ? const Color(0xFFFFD88A) : const Color(0xFFB9802D),
    };
    final highlightAlpha = strength * (hovered ? .18 : .105);
    final center = pointer == null
        ? Offset(size.width * (.12 + phase * .76), size.height * .5)
        : Offset(pointer!.dx * size.width, pointer!.dy * size.height);

    final sweep = Paint()
      ..shader = SweepGradient(
        center: Alignment.center,
        transform: GradientRotation(phase * math.pi * 2),
        colors: [
          Colors.transparent,
          accent.withValues(alpha: strength * .075),
          Colors.white.withValues(alpha: highlightAlpha),
          accent.withValues(alpha: strength * .045),
          Colors.transparent,
        ],
        stops: const [0, .28, .48, .67, 1],
      ).createShader(rect);
    canvas.drawRect(rect, sweep);

    final glowRadius =
        math.max(size.width, size.height) *
        (pressed
            ? .92
            : hovered
            ? .78
            : .62);
    final glow = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: strength * (hovered ? .17 : .09)),
          accent.withValues(alpha: strength * .045),
          Colors.transparent,
        ],
        stops: const [0, .34, 1],
      ).createShader(Rect.fromCircle(center: center, radius: glowRadius));
    canvas.drawRect(rect, glow);

    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = hovered ? 1.25 : .8
      ..shader = SweepGradient(
        transform: GradientRotation(phase * math.pi * 2),
        colors: [
          accent.withValues(alpha: strength * .10),
          Colors.white.withValues(alpha: strength * (hovered ? .48 : .28)),
          accent.withValues(alpha: strength * .24),
          Colors.white.withValues(alpha: strength * .12),
          accent.withValues(alpha: strength * .10),
        ],
        stops: const [0, .24, .5, .75, 1],
      ).createShader(rect);
    canvas.drawRRect(shape, border);

    if (innerShadow) {
      final rim = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: strength * (dark ? .20 : .34));
      canvas.drawRRect(shape.deflate(1.5), rim);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MetalPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.pointer != pointer ||
      oldDelegate.hovered != hovered ||
      oldDelegate.pressed != pressed ||
      oldDelegate.strength != strength ||
      oldDelegate.preset != preset ||
      oldDelegate.variant != variant ||
      oldDelegate.dark != dark ||
      oldDelegate.innerShadow != innerShadow;
}
