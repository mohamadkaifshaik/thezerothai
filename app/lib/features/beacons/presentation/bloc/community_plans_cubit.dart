import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../data/beacons_repository.dart';
import '../../domain/page_merge.dart';

/// The plans to come of one community, for its page.
@immutable
class CommunityPlansState {
  const CommunityPlansState({
    this.loading = true,
    this.views = const [],
    this.nextPageToken = '',
    this.loadingMore = false,
    this.error,
  });

  /// Nothing has been answered yet.
  final bool loading;

  /// Soonest first.
  final List<pb.BeaconView> views;
  final String nextPageToken;
  final bool loadingMore;

  /// The failure of the last read; the rows of an earlier one stay.
  final AppException? error;

  bool get hasMore => nextPageToken.isNotEmpty;

  /// "2", "20+", or nothing while there is none.
  String? get count => views.isEmpty
      ? null
      : hasMore
      ? '${views.length}+'
      : '${views.length}';
}

/// Reads them once when asked and again on [load]. Only a member may read
/// them, so the page asks once it knows the viewer is one.
class CommunityPlansCubit extends Cubit<CommunityPlansState> {
  CommunityPlansCubit(this._repository, this.communityId)
    : super(const CommunityPlansState());

  final BeaconsRepository _repository;
  final String communityId;
  int _generation = 0;

  void ensureLoaded() {
    if (_generation == 0) load();
  }

  Future<void> load() => _read('', ++_generation);

  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore) return;
    emit(
      CommunityPlansState(
        loading: false,
        views: state.views,
        nextPageToken: state.nextPageToken,
        loadingMore: true,
      ),
    );
    await _read(state.nextPageToken, _generation);
  }

  Future<void> _read(String token, int generation) async {
    try {
      final page = await followEmptyPages(
        token,
        (t) => _repository.listBeacons(communityId: communityId, pageToken: t),
        isEmpty: (page) => page.views.isEmpty,
        nextToken: (page) => page.nextPageToken,
      );
      if (isClosed || generation != _generation) return;
      emit(
        CommunityPlansState(
          loading: false,
          views: token.isEmpty
              ? page.views
              : appendUnique(state.views, page.views, (v) => v.beacon.beaconId),
          nextPageToken: page.nextPageToken,
        ),
      );
    } on AppException catch (error) {
      if (isClosed || generation != _generation) return;
      emit(
        CommunityPlansState(
          loading: false,
          views: state.views,
          nextPageToken: state.nextPageToken,
          error: error,
        ),
      );
    }
  }
}
