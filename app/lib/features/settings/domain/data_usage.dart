/// When something that costs data may happen: the one set of choices of
/// Settings > Data usage.
enum DataUse {
  always('mobile_and_wifi', 'Always'),
  // A hyphen that does not break: "Wi-Fi" stays on one line.
  onWifi('wifi_only', 'On Wi\u2011Fi'),
  never('never', 'Never');

  const DataUse(this.id, this.label);

  /// The stored value.
  final String id;
  final String label;

  /// Uploads once stored "never" as `smaller`. Nothing, or a value this
  /// version does not know, is [always].
  static DataUse fromId(String? id) => switch (id) {
    'smaller' => never,
    _ => values.firstWhere((v) => v.id == id, orElse: () => always),
  };

  /// What holds while Data saver is on: [always] becomes [onWifi].
  DataUse saving({required bool on}) => on && this == always ? onWifi : this;

  /// Whether it may happen now; [metered] is mobile data.
  bool allows({required bool metered}) => switch (this) {
    always => true,
    onWifi => !metered,
    never => false,
  };
}
