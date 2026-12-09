/// The band a count is reported in, so analytics never sees an exact number.
enum CountRange {
  /// Nothing happened.
  none('0'),

  /// It happened once.
  one('1'),

  /// It happened two to five times.
  fewTimes('2-5'),

  /// It happened six to twenty times.
  manyTimes('6-20'),

  /// It happened more than twenty times.
  veryManyTimes('21+');

  /// The text analytics receives for this range.
  final String label;

  const CountRange(this.label);

  /// The range that holds [count]. A count below zero, which no delete writes,
  /// is [none].
  static CountRange of(int count) {
    if (count <= 0) return none;
    if (count == 1) return one;
    if (count <= 5) return fewTimes;
    if (count <= 20) return manyTimes;
    return veryManyTimes;
  }
}
