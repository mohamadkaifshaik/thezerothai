/// The day chips of Plans: when a plan starts, in the viewer's own days.
enum PlanDay {
  any('Any day'),
  today('Today'),
  weekend('This weekend'),
  nextWeek('Next week');

  const PlanDay(this.label);

  final String label;

  /// The plans this chip keeps, as `from <= start < before` in local time.
  /// Null [from]: from now on (the server also keeps the ones that just
  /// started); null [before]: no end.
  ///
  /// A weekend is Saturday and Sunday; on either of them, what is left of it.
  /// Next week is the coming Monday to Sunday.
  ({DateTime? from, DateTime? before}) window(DateTime now) {
    final at = now.toLocal();
    // By the calendar, not by hours: a day can be 23 or 25 hours long.
    DateTime day(int ahead) => DateTime(at.year, at.month, at.day + ahead);
    final toMonday = 8 - at.weekday;
    return switch (this) {
      PlanDay.any => (from: null, before: null),
      PlanDay.today => (from: null, before: day(1)),
      PlanDay.weekend => (
        from: at.weekday >= DateTime.saturday ? null : day(toMonday - 2),
        before: day(toMonday),
      ),
      PlanDay.nextWeek => (from: day(toMonday), before: day(toMonday + 7)),
    };
  }

  /// Whether a plan that starts at [start] belongs under this chip at [now].
  bool holds(DateTime start, DateTime now) {
    final (:from, :before) = window(now);
    return (from == null || !start.isBefore(from)) &&
        (before == null || start.isBefore(before));
  }
}
