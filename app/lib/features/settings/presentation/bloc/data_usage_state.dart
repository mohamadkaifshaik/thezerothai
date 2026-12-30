import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../media/domain/image_size_plan.dart';
import '../../domain/data_usage.dart';

part 'data_usage_state.freezed.dart';

/// The Data usage choices of this device plus the connection type.
@freezed
abstract class DataUsageState with _$DataUsageState {
  const factory DataUsageState({
    @Default(false) bool dataSaver,
    @Default(DataUse.always) DataUse images,
    @Default(DataUse.always) DataUse uploads,
    @Default(DataUse.always) DataUse autoplay,

    /// The connection is metered (mobile data).
    @Default(false) bool metered,

    /// Wi-Fi and mobile data can be told apart (not on the web).
    @Default(true) bool networkKnown,

    /// The saved choices have been read.
    @Default(false) bool loaded,
  }) = _DataUsageState;

  const DataUsageState._();

  /// Whether a download now may cost the person money: mobile data, or a
  /// connection that is not known while Data saver is on.
  bool get onMobileData => metered || (dataSaver && !networkKnown);

  /// [choice] as it holds now: Data saver turns Always into On Wi-Fi. Where the
  /// connection is not known, Data saver counts it as mobile data.
  bool _allowed(DataUse choice) =>
      choice.saving(on: dataSaver).allows(metered: onMobileData);

  /// Whether the feed may load a photo's full `url` when its thumbnail is too
  /// small for the frame. False means the thumbnail only (the detail view and
  /// the photo viewer still load the full image on open).
  bool get feedMayLoadFull => _allowed(images);

  /// Whether videos and GIFs in feeds may start by themselves while on screen:
  /// videos muted, one at a time.
  bool get mayAutoplay => _allowed(autoplay);

  /// The size a post photo is processed at on the current connection.
  ImageQuality get uploadQuality =>
      _allowed(uploads) ? ImageQuality.high : ImageQuality.standard;
}
