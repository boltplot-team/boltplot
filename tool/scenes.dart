import 'package:boltplot/boltplot.dart';
import 'package:flutter/material.dart';

/// A titled card on a plain backdrop, the frame of every recording.
class SceneCard extends StatelessWidget {
  const SceneCard({super.key, required this.title, required this.child, this.code, this.subtitle, this.margin = 18});

  final String title;

  /// The property that makes the chart look like this.
  final String? code;
  final String? subtitle;
  final double margin;
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF1F3F6),
    child: Padding(
      padding: EdgeInsets.all(margin),
      child: Panel(title: title, subtitle: subtitle, code: code, child: child),
    ),
  );
}

/// A card with a heading.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, required this.child, this.subtitle, this.code, this.padding = 20});

  final String title;
  final String? subtitle, code;
  final double padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = BoltThemeData.of(context), isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? const Color(0xFF23262D) : const Color(0xFFE4E7EC)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(padding, padding * 0.8, padding, padding * 0.7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  title,
                  style: TextStyle(color: theme.text, fontSize: padding * 0.8, fontWeight: FontWeight.w500),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(subtitle ?? '', style: TextStyle(color: theme.mutedText, fontSize: 12)),
                ),
                if (code case final code?)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFEAF2FD), borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      code,
                      style: const TextStyle(color: Color(0xFF1B5FAE), fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
              ],
            ),
            SizedBox(height: padding * 0.6),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// A figure with a small trend next to it.
class Kpi extends StatelessWidget {
  const Kpi(
    this.name,
    this.value,
    this.change,
    this.trend, {
    super.key,
    this.variant = SparklineVariant.area,
    this.color,
  });

  final String name, value, change;
  final List<num> trend;
  final SparklineVariant variant;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = BoltThemeData.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF23262D)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: TextStyle(color: theme.mutedText, fontSize: 12)),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: TextStyle(color: theme.text, fontSize: 21, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 2),
                  Text(change, style: TextStyle(color: theme.positive, fontSize: 11)),
                ],
              ),
            ),
            SizedBox(
              width: 92,
              height: 40,
              child: Sparkline(trend, variant: variant, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
