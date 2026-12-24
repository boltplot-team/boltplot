## 0.2.1

- Fixed: the package did not compile on Flutter 3.32, the lowest version it supports.

## 0.2.0

- Works with every design system. The package no longer uses `package:flutter/material.dart`, which newer Flutter versions deprecate.
- Fixed: charts stayed light in dark apps that use `material_ui` or Cupertino.
- **Breaking:** set chart colors with the new `BoltTheme` widget instead of `ThemeData.extensions`:

  ```dart
  // Before
  ThemeData(extensions: [myChartTheme])
  // After
  BoltTheme(light: myChartTheme, dark: myDarkChartTheme, child: const MyApp())
  ```

- **Breaking:** removed `BoltThemeData.lerp`.

## 0.1.0

- `SCurveChart` with line, area, variance, combo and envelope variants.
- `LineChart` with line, area, stacked and percent variants.
- `BarChart` with stacked, grouped and percent variants, upright or horizontal, days off and merged periods.
- `DonutChart` with donut, pie and half variants, and animated values.
- `GaugeChart` with ring, arc and half variants, targets and zones.
- `Sparkline` with line, area and bar variants.
- `PlotSlider`, a draggable line with a value box for each series.
- `CartesianPlot`, `PlotLayer`, `ColumnLayer` and `StackLayer` for building your own charts.
- Zoom, pan, crosshair, keyboard control and linked charts.
- `SCurveAnalysis` for earned value figures.
