//
//  Generated code. Do not modify.
//  source: dzeroth/rankings/v1/rankings.proto
//

import "package:connectrpc/connect.dart" as connect;
import "rankings.pb.dart" as dzerothrankingsv1rankings;

abstract final class RankingService {
  /// Fully-qualified name of the RankingService service.
  static const name = 'dzeroth.rankings.v1.RankingService';

  /// Top 10 regional leaderboard for a geographic scope, rolling time window, and content category,
  /// plus the caller's own rank summary and opt-in status.
  static const getLeaderboard = connect.Spec(
    '/$name/GetLeaderboard',
    connect.StreamType.unary,
    dzerothrankingsv1rankings.GetLeaderboardRequest.new,
    dzerothrankingsv1rankings.GetLeaderboardResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// Detailed multi-modal score breakdown for a creator in a given rolling window, including an active
  /// public local plan preview if they are hosting one.
  static const getCreatorBreakdown = connect.Spec(
    '/$name/GetCreatorBreakdown',
    connect.StreamType.unary,
    dzerothrankingsv1rankings.GetCreatorBreakdownRequest.new,
    dzerothrankingsv1rankings.GetCreatorBreakdownResponse.new,
    idempotency: connect.Idempotency.noSideEffects,
  );

  /// Explicit opt-in to regional leaderboards (or region update subject to the 30-day cooldown).
  static const setRankingRegion = connect.Spec(
    '/$name/SetRankingRegion',
    connect.StreamType.unary,
    dzerothrankingsv1rankings.SetRankingRegionRequest.new,
    dzerothrankingsv1rankings.SetRankingRegionResponse.new,
  );

  /// Withdraw from public regional leaderboards (DPDP withdrawal; always allowed).
  static const clearRankingRegion = connect.Spec(
    '/$name/ClearRankingRegion',
    connect.StreamType.unary,
    dzerothrankingsv1rankings.ClearRankingRegionRequest.new,
    dzerothrankingsv1rankings.ClearRankingRegionResponse.new,
  );

  /// Record a deduplicated client-observed engagement signal (video watch completion or article read dwell).
  static const recordContentSignal = connect.Spec(
    '/$name/RecordContentSignal',
    connect.StreamType.unary,
    dzerothrankingsv1rankings.RecordContentSignalRequest.new,
    dzerothrankingsv1rankings.RecordContentSignalResponse.new,
  );
}
