import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Soft entrance for an entire feature page. Page changes remain short and calm.
class PageEntrance extends StatefulWidget {
  const PageEntrance({required this.child, super.key});

  final Widget child;

  @override
  State<PageEntrance> createState() => _PageEntranceState();
}

class _PageEntranceState extends State<PageEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: motion,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .018),
          end: Offset.zero,
        ).animate(motion),
        child: ScaleTransition(
          scale: Tween<double>(begin: .99, end: 1).animate(motion),
          child: widget.child,
        ),
      ),
    );
  }
}

/// A lightly staggered entrance for repeated cards and rows.
class StaggeredEntry extends StatefulWidget {
  const StaggeredEntry({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  State<StaggeredEntry> createState() => _StaggeredEntryState();
}

List<Widget> staggeredWidgets<T>(
  List<T> items,
  Widget Function(T item) builder,
) => [
  for (var index = 0; index < items.length; index++)
    StaggeredEntry(
      key: ValueKey('stagger-$index'),
      index: index,
      child: builder(items[index]),
    ),
];

class _StaggeredEntryState extends State<StaggeredEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(covariant StaggeredEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _controller.reset();
      _start();
    }
  }

  void _start() {
    final delay = Duration(milliseconds: widget.index.clamp(0, 8).toInt() * 48);
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      unawaited(
        Future<void>.delayed(delay, () {
          if (mounted) _controller.forward();
        }),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    return FadeTransition(
      opacity: motion,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, .045),
          end: Offset.zero,
        ).animate(motion),
        child: widget.child,
      ),
    );
  }
}
