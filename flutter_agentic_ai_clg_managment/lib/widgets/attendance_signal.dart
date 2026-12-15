import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:material_ui/material_ui.dart';

/// Reflects the real Bluetooth state passed in by the attendance screens.
class AttendanceSignal extends StatefulWidget {
  const AttendanceSignal({
    required this.active,
    this.confirmed = false,
    this.size = 72,
    super.key,
  });

  final bool active;
  final bool confirmed;
  final double size;

  @override
  State<AttendanceSignal> createState() => _AttendanceSignalState();
}

class _AttendanceSignalState extends State<AttendanceSignal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active && !widget.confirmed) _motion.repeat();
  }

  @override
  void didUpdateWidget(covariant AttendanceSignal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !widget.confirmed) {
      if (!_motion.isAnimating) _motion.repeat();
    } else {
      _motion.stop();
      _motion.value = 0;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final success = widget.confirmed;
    final color = success ? const Color(0xFF20A67A) : colors.primary;
    return Semantics(
      label: success
          ? 'Bluetooth attendance confirmed'
          : widget.active
          ? 'Bluetooth attendance active'
          : 'Bluetooth attendance ready',
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _motion,
          builder: (context, _) {
            final phase = _motion.value;
            final breathing = widget.active && !success
                ? (1 + math.sin(phase * math.pi * 2)) / 2
                : 0.0;
            return Stack(
              alignment: Alignment.center,
              children: [
                if (widget.active && !success)
                  for (var ring = 0; ring < 3; ring++)
                    _SignalRing(
                      size:
                          widget.size * (.48 + ((phase + ring / 3) % 1) * .44),
                      color: color.withValues(
                        alpha: .34 * (1 - ((phase + ring / 3) % 1)),
                      ),
                    ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  width: widget.size * (success ? .66 : .62 + breathing * .035),
                  height:
                      widget.size * (success ? .66 : .62 + breathing * .035),
                  decoration: BoxDecoration(
                    color: success
                        ? color.withValues(alpha: .12)
                        : colors.primaryContainer,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(
                          alpha: widget.active && !success
                              ? .10 + breathing * .10
                              : .07,
                        ),
                        blurRadius: widget.active && !success
                            ? 12 + breathing * 7
                            : 10,
                        spreadRadius: widget.active && !success ? breathing : 0,
                      ),
                    ],
                  ),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      transitionBuilder: (child, animation) => ScaleTransition(
                        scale: CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOutBack,
                        ),
                        child: FadeTransition(opacity: animation, child: child),
                      ),
                      child: Icon(
                        success
                            ? Icons.check_rounded
                            : Icons.bluetooth_searching_rounded,
                        key: ValueKey(success),
                        color: color,
                        size: widget.size * .32,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SignalRing extends StatelessWidget {
  const _SignalRing({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: color, width: 1.4),
    ),
  );
}
