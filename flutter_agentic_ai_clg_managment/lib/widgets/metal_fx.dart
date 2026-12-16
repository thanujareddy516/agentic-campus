// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';

/// Adds a quiet hover and press response to a prominent control.
class MetalFx extends StatefulWidget {
  const MetalFx({required this.child, this.paused = false, super.key});

  final Widget child;
  final bool paused;

  @override
  State<MetalFx> createState() => _MetalFxState();
}

class _MetalFxState extends State<MetalFx> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.of(context).disableAnimations;
    final scale = widget.paused || reducedMotion
        ? 1.0
        : _pressed
        ? .985
        : _hovered
        ? 1.008
        : 1.0;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: scale,
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}
