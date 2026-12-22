/// Ways to show the series of a line chart.
enum LineVariant {
  /// Lines only.
  line,

  /// Lines with a soft fill down to zero.
  area,

  /// Filled areas on top of each other. Shows the total and what it is made of.
  stacked,

  /// Filled areas on top of each other, scaled to 100% everywhere.
  percent,
}
