import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../core/network/app_exception.dart';
import '../../../beacons/data/beacons_repository.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;

part 'profile_state.freezed.dart';

enum ProfileStatus { loading, ready, notFound, error }

/// A non-blocking problem shown over a ready profile (a banner with Retry),
/// never in place of it.
enum ProfileNotice {
  /// The profile could not be loaded and the saved copy is shown
  /// ([ProfileState.stale]).
  showingSaved,

  /// A refresh failed; the profile on screen is the last one loaded.
  refreshFailed,

  /// The profile loaded but the viewer's relationship did not, so Follow,
  /// Message, Block, Mute and Report cannot be offered yet.
  relationshipUnavailable,
}

/// State for one `/profile/:handle` view.
@freezed
abstract class ProfileState with _$ProfileState {
  const factory ProfileState({
    @Default(ProfileStatus.loading) ProfileStatus status,
    identity.Profile? profile,
    // Null when the viewer's own profile, or the graph flag is off, or the
    // relationship fetch failed with nothing known before (then [notice] is
    // [ProfileNotice.relationshipUnavailable]).
    graph.Relationship? relationship,
    @Default(false) bool isOwnProfile,
    // Whether this user follows the viewer (`GetProfileRelationship`):
    // the "Follows you" chip and "Follow back". False when unknown, on the
    // viewer's own profile, and after the viewer blocks them.
    @Default(false) bool followedBy,
    @Default(false) bool graphEnabled,
    // The public plans they host, read after the profile. Null until then,
    // when that fails, or with plans off.
    HostedPlans? hosted,
    // What the viewer shares with them, read after the profile: the header
    // says which people the viewer follows follow them too.
    graph.CommonGround? commonGround,
    // Why the last read of [hosted] failed; only the Plans tab says so.
    AppException? hostedError,
    // The profile on screen is the saved copy from an earlier visit (the
    // network failed): shown with [ProfileNotice.showingSaved].
    @Default(false) bool stale,
    // A pull-to-refresh is running over a ready profile.
    @Default(false) bool refreshing,
    // The non-blocking banner over a ready profile, and its cause in
    // [error]. Null: no banner.
    ProfileNotice? notice,
    // The blocking failure of an error state, or the cause of [notice].
    AppException? error,
  }) = _ProfileState;
}
