# Contributing

Bug reports, ideas and pull requests are welcome.

- **Bugs:** open a bug report with the smallest chart that shows the problem.
- **Ideas:** open a feature request, or add a 👍 to one that exists.
- **Pull requests:** small fixes can go straight in. For a new chart or a change to the API, open an issue first, so we agree on the shape before you spend time on it.

## Run it

You need Flutter 3.32 or newer.

```bash
flutter pub get
flutter test
dart analyze lib test tool
dart format lib test tool
```

GitHub runs the same checks on the lowest supported and the newest Flutter version, and scores the package like pub.dev does.

## What a change needs

- A test that fails without it.
- Doc comments on everything public.
- A line in `CHANGELOG.md`.
- No new dependencies. Flutter is the only one.
- No imports of `material.dart` or `cupertino.dart` in `lib`, so the charts fit every design system.
- No work per point while hovering, and no widget rebuilds while zooming or panning. The [benchmark](../benchmark/README.md) shows how to measure it.

`tool/record.sh` records the images in the README again. Run it when a change alters how a chart looks.
