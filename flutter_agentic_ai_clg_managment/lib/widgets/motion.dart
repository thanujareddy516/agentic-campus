import 'package:material_ui/material_ui.dart';

/// Keeps list item identity stable without adding decorative entrance motion.
class StaggeredEntry extends StatelessWidget {
  const StaggeredEntry({required this.index, required this.child, super.key});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ValueKey('entry-$index'), child: child);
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
