# boltplot example

A page with a line chart that can be zoomed, a ranking and a progress ring. Paste it into `lib/main.dart` and run it.

```dart
import 'package:boltplot/boltplot.dart';
import 'package:flutter/material.dart';

void main() => runApp(const MaterialApp(home: SalesPage()));

class SalesPage extends StatelessWidget {
  const SalesPage({super.key});

  // Create the data once: a chart redraws its series only when it gets a different instance.
  static final _days = [for (var d = 1; d <= 14; d++) DateTime(2026, 9, d)];
  static final _web = PlotData.dates(_days, [120, 132, 101, 134, 90, 230, 210, 182, 191, 234, 290, 330, 310, 342]);
  static final _app = PlotData.dates(_days, [80, 92, 101, 94, 120, 140, 136, 150, 142, 165, 171, 160, 188, 204]);
  static final _regions = PlotData.values([420, 310, 180]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sales')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SizedBox(
          height: 300,
          child: LineChart(
            series: [
              LineSeries(_web, label: 'Web'),
              LineSeries(_app, label: 'App'),
            ],
            variant: LineVariant.area,
            yAxis: YAxisOptions(format: compactFormat(prefix: r'$')),
          ),
        ),
        const SizedBox(height: 32),
        BarChart(
          direction: Axis.horizontal,
          categories: const ['North America', 'Europe', 'Asia'],
          series: [BarSeries(_regions, label: 'Orders')],
          showValues: true,
        ),
        const SizedBox(height: 32),
        const SizedBox(height: 180, child: GaugeChart(value: 0.72, label: 'of target')),
      ],
    ),
  );
}
```
