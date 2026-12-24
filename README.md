# boltplot

**Fast, interactive charts for Flutter that stay smooth at a million points.**

[![pub package](https://img.shields.io/pub/v/boltplot.svg)](https://pub.dev/packages/boltplot)
[![pub points](https://img.shields.io/pub/points/boltplot)](https://pub.dev/packages/boltplot/score)
[![tests](https://github.com/boltplot-team/boltplot/actions/workflows/tests.yml/badge.svg)](https://github.com/boltplot-team/boltplot/actions/workflows/tests.yml)
[![license: MIT](https://img.shields.io/badge/license-MIT-257DE0.svg)](LICENSE)

![A dark dashboard with every boltplot chart type, reacting to the pointer](screenshots/hero.gif)

- **Fast.** Panning through 1,000,000 points takes about 6 ms a frame, in a budget of 16.7 ms. [See the numbers](#performance).
- **Interactive from the first line.** Zoom, pan, tooltips, legend and keyboard control are on by default.
- **Yours to style.** Theme everything once, restyle one line, or draw your own layer on the same engine.
- **Light.** Flutter is the only dependency. Runs on Android, iOS, web (with WASM), macOS, Windows and Linux.
- **Free.** MIT licensed, with every feature included.

| Lines and areas | Bars |
|:---:|:---:|
| ![Line, area, stacked and percent charts](screenshots/line.gif) | ![Stacked, grouped and percent bars](screenshots/bars.gif) |
| **S-curves** | **Rankings** |
| ![An S-curve with a slider, and its variants](screenshots/s_curve.gif) | ![200 horizontal bars being scrolled](screenshots/ranking.gif) |
| **Donuts and pies** | **A million points** |
| ![Donut, half and pie charts](screenshots/donut.gif) | ![Zooming from a million points down to single ones](screenshots/million.gif) |
| **Gauges** | **Sparklines** |
| ![Progress ring, arc and half gauge](screenshots/gauge.gif) | ![A table of live sparklines](screenshots/sparkline.gif) |

## Quick start

```bash
flutter pub add boltplot
```

```dart
import 'package:boltplot/boltplot.dart';

final months = [for (var m = 1; m <= 6; m++) DateTime(2026, m)];
final web = PlotData.dates(months, [120, 132, 101, 134, 190, 230]);
final app = PlotData.dates(months, [80, 92, 101, 94, 120, 140]);

SizedBox(
  height: 320,
  child: LineChart(
    series: [LineSeries(web, label: 'Web'), LineSeries(app, label: 'App')],
  ),
)
```

That is a finished chart, with axes, legend, tooltip, zoom and a dark mode.

Create `PlotData` once and keep it, for example in your state or provider. A chart redraws its series only when it gets a different instance.

## Charts

| Chart | Variants |
|---|---|
| [`LineChart`](#lines-and-areas) | Line, area, stacked area, percent |
| [`BarChart`](#bars) | Stacked, grouped, percent, each upright or horizontal |
| [`SCurveChart`](#s-curves) | Line, area, variance, combo, envelope |
| [`DonutChart`](#donuts-and-pies) | Donut, pie, half |
| [`GaugeChart`](#progress-rings-and-gauges) | Ring, arc, half |
| [`Sparkline`](#sparklines) | Line, area, bar |

### Lines and areas

```dart
LineChart(
  series: [LineSeries(web, label: 'Web'), LineSeries(app, label: 'App')],
  variant: LineVariant.stacked,
)
```

- **Variants:** `LineVariant.line`, `area`, `stacked` or `percent`.
- **Shapes:** `LineShape.smooth`, `straight` or `stepped`. Smooth lines never overshoot your values.
- **Different dates are fine.** A stack fills in missing points from the ones around them.
- **No dates?** Name the points with `categories:`.

### Bars

```dart
final days = [for (var d = 14; d <= 20; d++) DateTime(2026, 12, d)];

BarChart(
  series: [
    BarSeries(PlotData.dates(days, [24, 25, 23, 24, 0, 25, 24]), label: 'Mason'),
    BarSeries(PlotData.dates(days, [18, 19, 18, 18, 0, 17, 18]), label: 'Helper'),
  ],
  emptyLabel: 'Off',
  annotations: [XMarker.date(DateTime(2026, 12, 17), label: 'Today')],
)
```

- **Variants:** `BarVariant.stacked`, `grouped` or `percent`.
- **Days off:** `emptyLabel` is shown where every series is zero.
- **Different dates are fine.** Series are lined up by date, and values on the same date are added together.
- **Large data:** periods too thin to see share a bar. It shows their sum, or their average with `merge: BarMerge.average`, which suits levels such as headcount.
- **Paging:** `controller.showDates(first, last)` shows the bars of both dates in full.

Turn the chart on its side for rankings and long names:

```dart
BarChart(
  direction: Axis.horizontal,
  categories: const ['North Concrete', 'Harbour Timber', 'Oak Paint'],
  series: [BarSeries(PlotData.values([963, 792, 616]), label: 'Spend')],
  showValues: true,
)
```

In a scrolling page the chart is as tall as its bars need. In a fixed height, show part of a long list with `controller.showRange(-0.5, 11.5)`, and the rest scrolls inside the chart.

### S-curves

Planned, actual and forecast totals over time, for cost and progress tracking.

```dart
final planned = PlotData.dates(months, [10, 25, 40, 40, 25, 10]).cumulative();
final actual = PlotData.dates(months.sublist(0, 3), [8, 30, 45]).cumulative();

SCurveChart(
  planned: planned,
  actual: actual,
  dataDate: DateTime(2026, 3),
  slider: const PlotSlider(),
)
```

`cumulative()` turns amounts per period into a running total. Leave it out if your values are already totals.

| `variant:` | Shows |
|---|---|
| `SCurveVariant.line` | Planned, actual, forecast and earned value lines |
| `SCurveVariant.area` | Lines with a soft fill |
| `SCurveVariant.variance` | The gap between planned and actual, colored by good or bad |
| `SCurveVariant.combo` | Cumulative lines, with bars for each period |
| `SCurveVariant.envelope` | A band between the early and late plan (banana curve) |

Set `goal: SCurveGoal.progress` when being above plan is good.

**Slider.** A `PlotSlider` stays on the chart and can be dragged. It starts at `dataDate`, shows a box with the value of each line, and settles on the nearest point when released. Use `onSelectionChanged` to update the rest of the page while it moves.

**Earned value.** The usual figures, from the same data:

```dart
final report = SCurveAnalysis.on(DateTime(2026, 3), planned: planned, actual: actual, earned: earned);
report.costIndex;            // CPI
report.scheduleIndex;        // SPI
report.estimateAtCompletion; // EAC
```

### Donuts and pies

```dart
DonutChart(
  slices: const [
    DonutSlice(98, label: 'Completed'),
    DonutSlice(52, label: 'In progress'),
    DonutSlice(100, label: 'Not started'),
  ],
  totalLabel: 'Activities',
)
```

The middle shows the total, or the slice under the pointer. Replace it with `centerBuilder`. New values glide into place, and hiding a slice from the legend shares out the rest. Use `variant: DonutVariant.pie` or `half` for other shapes, and `onTap` to open details.

### Progress rings and gauges

```dart
GaugeChart(value: 0.72, label: 'Complete')
```

Without a `format` it shows the percentage of the scale. Set the scale, a target and warning levels like this:

```dart
GaugeChart(
  value: 68,
  max: 120,
  target: 80,
  label: 'Load',
  variant: GaugeVariant.arc,
  format: compactFormat(suffix: ' t'),
  zones: const [
    GaugeZone(90, color: Colors.green, label: 'normal'),
    GaugeZone(120, color: Colors.red, label: 'too high'),
  ],
)
```

A new value glides into place. `center:` replaces the text in the middle.

### Sparklines

```dart
Sparkline(const [4, 6, 5, 9, 8, 12])
```

A small chart without axes for cards, table rows and lists. It keeps no state and handles no input. Set `min` and `max` to compare several of them on one scale, and use `Sparkline.data` for dates or thousands of points.

## Interaction

Lines, bars and S-curves:

| Input | Does |
|---|---|
| Hover, tap, or drag along the axis | Shows values |
| Pinch, or Ctrl/Cmd + scroll | Zooms |
| Drag while zoomed | Pans. Long press and drag to read values instead |
| Double tap | Zooms in, or resets |
| Arrow keys, `+`, `-`, `0`, Escape | The same, from the keyboard |
| Tap a legend entry | Hides or shows a series |

Vertical drags and plain scrolling go to the page, so a chart never traps a scrolling list. A horizontal bar chart scrolls only while it is zoomed in, and hands over to the page at its ends.

Use a `PlotController` to zoom from code. Give several charts the same controller to link their zoom and crosshair.

```dart
controller.showDates(DateTime(2026, 2), DateTime(2026, 4));
controller.reset();
```

## Customizing

![Charts in the light theme, the dark theme and custom colors](screenshots/themes.png)

Set your colors once for the whole app with a `BoltTheme`, or pass `theme:` to one chart.

```dart
BoltTheme(
  light: BoltThemeData.light.copyWith(
    surface: const Color(0xFFFBF7F0),
    palette: const [Color(0xFF5B3FD6), Color(0xFFD9480F), Color(0xFF0B8F7A)],
  ),
  child: const MyApp(),
)
```

Charts turn light or dark with the text around them, so they fit Material, Cupertino or your own design system without any setup.

Every line, axis and tooltip can be changed on its own:

```dart
SCurveChart(
  planned: planned,
  actual: actual,
  style: const SCurveStyle(
    planned: LineStyle(color: Colors.indigo, dash: [6, 4]),
    actual: LineStyle(color: Colors.teal, width: 3, pointRadius: 3),
  ),
  yAxis: YAxisOptions(format: compactFormat(prefix: r'$')),
  annotations: [
    const YMarker(150, label: 'Budget'),
    XMarker.date(DateTime(2026, 5), label: 'Handover'),
    XSpan.dates(DateTime(2026, 2), DateTime(2026, 3), label: 'Shutdown'),
  ],
  tooltipBuilder: (context, selection) => Card(child: Text(selection.title)),
)
```

- **Dates on two rows:** `xAxis: const XAxisOptions.twoRows()` writes days with their month below. Bars do this by default.
- **Translation:** use `SCurveLabels` for names, and `dateFormat` and `headerFormat` in `XAxisOptions` for dates.
- **Your own marks:** extend `PlotLayer` and pass it in `extraLayers`, or combine layers in a `CartesianPlot` to make a new chart.

## Performance

Drawing cost depends on the pixels on screen, not on the number of points.

![Time per frame. Line with 100,000 points: 4.3 ms and 122 ms in fl_chart. Five stacked areas of 10,000 points: 6.2 ms and 273 ms. Five stacked bar series of 3,650 periods: 3.1 ms and 75 ms. The same bars horizontal: 3.0 ms and 53 ms.](screenshots/benchmark.png)

Median build + raster time per frame:

| Scene | Points | boltplot | fl_chart 1.3.2 |
|---|---:|---:|---:|
| Line, hover | 1,000 | 2.2 ms | 5.9 ms |
| Line, hover | 100,000 | 4.3 ms | 122.1 ms |
| Line, hover | 1,000,000 | 4.4 ms | not run |
| Five stacked areas, pan | 365 each | 3.7 ms | 10.8 ms |
| Five stacked areas, pan | 10,000 each | 6.2 ms | 273.0 ms |
| Five stacked bar series, hover | 365 each | 3.5 ms | 11.3 ms |
| Five stacked bar series, hover | 3,650 each | 3.1 ms | 74.5 ms |
| 100 sparklines, all changing | 100 charts | 4.2 ms | 4.4 ms |
| Donut, hover | 1 chart | 2.2 ms | 2.6 ms |

Small charts are about as fast in both. The gap opens with the amount of data, partly because fl_chart draws every bar while boltplot merges bars too thin to see.

Measured with a release web build in headless Chrome on an Apple silicon Mac, Flutter 3.47.9, in a 900 x 450 chart. Results vary by 1 to 2 ms between runs, and phones will differ. [All results, and how to run them yourself](benchmark/README.md).

How it works:

- Points live in flat `Float64List`s, not in one object per point.
- An index of low and high points lets a frame skip everything smaller than half a pixel.
- Bars and stacked areas read from running totals that are computed once.
- Crowded areas are drawn as triangles, which a GPU fills directly.
- Hovering repaints a separate layer and never the series.
- Text layout is cached, and nothing rebuilds widgets while you zoom, pan or hover.

## Limits

- Dates are formatted in English unless you pass a `dateFormat`.
- New data in lines, bars and S-curves is not animated. Their first appearance and zooming are, and donuts and gauges animate every change.
- Horizontal bars have no slider and no second value axis.
- Stacked and percent areas are meant for values of zero and above.
- A custom `PlotLayer` in a horizontal chart writes text with `frame.paintLabel`, so it stays upright.
- Missing values (`NaN`) are rejected, not drawn as gaps.

## License

[MIT](LICENSE). The animations on this page were recorded frame by frame from the real widgets, so they show how the charts behave, not how fast they are.
