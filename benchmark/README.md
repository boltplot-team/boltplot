# Benchmark

Compares boltplot with [fl_chart](https://pub.dev/packages/fl_chart) 1.3.2 in the same app, with the same data and size.

## Results

Median build + raster time per frame in milliseconds, in a 900 x 450 chart. A 60 fps frame has 16.7 ms.

One line:

| Points | Pan: boltplot | Pan: fl_chart | Hover: boltplot | Hover: fl_chart |
|---:|---:|---:|---:|---:|
| 1,000 | 2.2 | 6.5 | 2.2 | 5.9 |
| 10,000 | 6.1 | 10.9 | 3.4 | 13.7 |
| 100,000 | 6.8 | 85.9 | 4.3 | 122.1 |
| 1,000,000 | 6.4 | not run | 4.4 | not run |

Five stacked areas of noisy data:

| Points each | Pan: boltplot | Pan: fl_chart | Hover: boltplot | Hover: fl_chart |
|---:|---:|---:|---:|---:|
| 365 | 3.7 | 10.8 | 2.3 | 6.9 |
| 10,000 | 6.2 | 273.0 | 3.9 | 446.3 |
| 100,000 | 7.4 | not run | 4.2 | not run |
| 1,000,000 | 8.1 | not run | 4.3 | not run |

Five stacked bar series, hovering and changing the last value every frame:

| Periods | Hover: boltplot | Hover: fl_chart | Update: boltplot | Update: fl_chart |
|---:|---:|---:|---:|---:|
| 28 | 2.0 | 5.5 | 2.7 | 5.1 |
| 365 | 3.5 | 11.3 | 3.4 | 10.1 |
| 3,650 | 3.1 | 74.5 | 3.5 | 73.2 |
| 36,500 | 3.6 | not run | 5.1 | not run |
| 3,650, horizontal | 3.0 | 52.9 | 3.9 | 53.1 |

fl_chart draws every bar, while boltplot merges bars too thin to see.

Small charts, where both are about as fast:

| Scene | boltplot | fl_chart |
|---|---:|---:|
| 100 sparklines, all changing every frame | 4.2 | 4.4 |
| 100 gauges, all changing every frame | 4.1 | 4.1 |
| Highlighting the slices of a donut | 2.2 | 2.6 |

## Setup

A release web build in headless Chrome on an Apple silicon Mac, with Flutter 3.47.9. Results vary by 1 to 2 ms between
runs. Phones have not been measured and will differ.

## Run it yourself

```bash
cd benchmark
flutter build web --release
```

Serve `build/web` and open it with one of these. The results are printed to the browser console.

| Address | Measures |
|---|---|
| `/` | Lines |
| `/?suite=areas` | Stacked areas |
| `/?suite=bars` | Upright bars |
| `/?suite=rows` | Horizontal bars |
| `/?suite=donut` | Donuts |
| `/?suite=small` | Sparklines and gauges |
