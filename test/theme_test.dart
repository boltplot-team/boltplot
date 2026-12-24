import 'package:boltplot/boltplot.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late BoltThemeData seen;
  final chart = Builder(
    builder: (context) {
      seen = BoltThemeData.of(context);
      return const SizedBox();
    },
  );

  for (final brightness in Brightness.values) {
    final expected = brightness == Brightness.dark ? BoltThemeData.dark : BoltThemeData.light;

    testWidgets('follows a ${brightness.name} Material app', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: chart),
        ),
      );
      expect(seen.surface, expected.surface);
    });

    testWidgets('follows a ${brightness.name} Material app outside of a Scaffold', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness, fontFamily: 'Brand'),
          home: chart,
        ),
      );
      expect(seen.surface, expected.surface);
      expect(seen.fontFamily, isNot('monospace'));
    });

    testWidgets('follows a ${brightness.name} Cupertino app', (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          theme: CupertinoThemeData(brightness: brightness),
          home: CupertinoPageScaffold(child: chart),
        ),
      );
      expect(seen.surface, expected.surface);
    });

    testWidgets('follows a ${brightness.name} device without a design system', (tester) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(platformBrightness: brightness),
          child: chart,
        ),
      );
      expect(seen.surface, expected.surface);
    });
  }

  testWidgets('takes the font of the app', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Brand'),
        home: Scaffold(body: chart),
      ),
    );
    expect(seen.fontFamily, 'Brand');
  });

  testWidgets('BoltTheme sets the light and dark look, and updates', (tester) async {
    final light = BoltThemeData.light.copyWith(lineWidth: 5), dark = BoltThemeData.dark.copyWith(lineWidth: 7);
    Future<void> show(Brightness brightness, BoltThemeData light) async {
      await tester.pumpWidget(
        BoltTheme(
          light: light,
          dark: dark,
          child: MaterialApp(
            theme: ThemeData(brightness: brightness),
            themeAnimationDuration: Duration.zero,
            home: Scaffold(body: chart),
          ),
        ),
      );
      // Material fades the text color to the new brightness.
      await tester.pumpAndSettle();
    }

    await show(Brightness.light, light);
    expect(seen.lineWidth, 5);
    await show(Brightness.dark, light);
    expect(seen.lineWidth, 7);
    await show(Brightness.light, light.copyWith(lineWidth: 6));
    expect(seen.lineWidth, 6);
  });
}
