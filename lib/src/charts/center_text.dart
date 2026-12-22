import 'package:flutter/widgets.dart';

import '../plot/bolt_theme.dart';

/// A figure with a name below it, for the middle of a ring.
class CenterText extends StatelessWidget {
  /// Creates the text. An empty [label] takes no space.
  const CenterText({super.key, required this.value, required this.label, required this.theme});

  /// The figure.
  final String value;

  /// Its name.
  final String label;

  /// Colors and text.
  final BoltThemeData theme;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        value,
        style: TextStyle(
          color: theme.text,
          fontSize: theme.labelSize * 2.2,
          fontWeight: FontWeight.w600,
          fontFamily: theme.fontFamily,
          height: 1.15,
        ),
      ),
      if (label.isNotEmpty)
        Text(
          label,
          style: TextStyle(color: theme.mutedText, fontSize: theme.labelSize + 1, fontFamily: theme.fontFamily),
        ),
    ],
  );
}
