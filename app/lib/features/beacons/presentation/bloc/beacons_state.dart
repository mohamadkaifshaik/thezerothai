import 'package:flutter/foundation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;

/// [loading] nothing to show yet (skeleton), [ready] rows or the empty state,
/// [error] the call failed and there is nothing to show.
enum BeaconsLoad { loading, ready, error }

/// One audience chip of `/plans`: the public audience (`id` empty) or one of
/// the caller's joined communities. Equal by [id].
@immutable
class BeaconsAudience {
  const BeaconsAudience.public() : id = '', name = 'Public';
  const BeaconsAudience.community(this.id, this.name);

  /// Public plans in and around the caller's saved area (ListNearbyBeacons
  /// at Area scope), named after it: "Near Whitefield".
  const BeaconsAudience.nearby(String areaName)
    : id = nearbyId,
      name = 'Near $areaName';

  /// The [id] of [BeaconsAudience.nearby]: never a community id (19 digits).
  static const nearbyId = '@nearby';

  final String id;
  final String name;
  bool get isPublic => id.isEmpty;
  bool get isNearby => id == nearbyId;

  @override
  bool operator ==(Object other) => other is BeaconsAudience && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'BeaconsAudience($id, $name)';
}

/// The `/plans` screen: the selected audience's upcoming plans, one page at a
/// time (R30).
@immutable
class BeaconsState {
  const BeaconsState({
    this.status = BeaconsLoad.loading,
    this.views = const [],
    this.nextPageToken = '',
    this.loadingMore = false,
    this.error,
    this.audiences = const [BeaconsAudience.public()],
    this.selected = const BeaconsAudience.public(),
    this.activity = pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED,
    this.areaPrompt = false,
  });

  final BeaconsLoad status;
  final List<pb.BeaconView> views;
  final String nextPageToken;
  bool get hasMore => nextPageToken.isNotEmpty;

  /// A further page is in flight ("Load more" shows a spinner).
  final bool loadingMore;

  /// The failure of the last load (first page or a further one).
  final AppException? error;

  /// Location is on for the caller but no usable area is saved: the screen
  /// offers "Choose an area to see plans near you" over the Public list.
  final bool areaPrompt;

  /// "Near <area>" first when the caller has a saved area, then Public, then
  /// the caller's joined communities.
  final List<BeaconsAudience> audiences;
  final BeaconsAudience selected;

  /// The activity chip (F29): UNSPECIFIED is "All".
  final pb.BeaconActivity activity;

  /// A chip other than "All" is selected.
  bool get filtered =>
      activity != pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED;

  BeaconsState copyWith({
    BeaconsLoad? status,
    List<pb.BeaconView>? views,
    String? nextPageToken,
    bool? loadingMore,
    AppException? error,
    bool clearError = false,
    List<BeaconsAudience>? audiences,
    BeaconsAudience? selected,
    pb.BeaconActivity? activity,
    bool? areaPrompt,
  }) => BeaconsState(
    status: status ?? this.status,
    views: views ?? this.views,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
    audiences: audiences ?? this.audiences,
    selected: selected ?? this.selected,
    activity: activity ?? this.activity,
    areaPrompt: areaPrompt ?? this.areaPrompt,
  );
}
