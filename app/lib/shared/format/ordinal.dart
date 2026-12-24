/// `1st`, `2nd`, `3rd`, `4th`, `11th`, `21st`.
String formatOrdinal(int n) => switch ((n % 100, n % 10)) {
  (11 || 12 || 13, _) => '${n}th',
  (_, 1) => '${n}st',
  (_, 2) => '${n}nd',
  (_, 3) => '${n}rd',
  _ => '${n}th',
};
