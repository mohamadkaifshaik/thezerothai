//
//  Generated code. Do not modify.
//  source: dzeroth/rankings/v1/rankings.proto
//

import "package:connectrpc/connect.dart" as connect;
import "rankings.pb.dart" as dzerothrankingsv1rankings;
import "rankings.connect.spec.dart" as specs;

extension type RankingServiceClient (connect.Transport _transport) {
  /// Top 10 regional leaderboard for a geographic scope, rolling time window, and content category,
  /// plus the caller's own rank summary and opt-in status.
  Future<dzerothrankingsv1rankings.GetLeaderboardResponse> getLeaderboard(
    dzerothrankingsv1rankings.GetLeaderboardRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.RankingService.getLeaderboard,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Detailed multi-modal score breakdown for a creator in a given rolling window, including an active
  /// public local plan preview if they are hosting one.
  Future<dzerothrankingsv1rankings.GetCreatorBreakdownResponse> getCreatorBreakdown(
    dzerothrankingsv1rankings.GetCreatorBreakdownRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.RankingService.getCreatorBreakdown,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Explicit opt-in to regional leaderboards (or region update subject to the 30-day cooldown).
  Future<dzerothrankingsv1rankings.SetRankingRegionResponse> setRankingRegion(
    dzerothrankingsv1rankings.SetRankingRegionRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.RankingService.setRankingRegion,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Withdraw from public regional leaderboards (DPDP withdrawal; always allowed).
  Future<dzerothrankingsv1rankings.ClearRankingRegionResponse> clearRankingRegion(
    dzerothrankingsv1rankings.ClearRankingRegionRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.RankingService.clearRankingRegion,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Record a deduplicated client-observed engagement signal (video watch completion or article read dwell).
  Future<dzerothrankingsv1rankings.RecordContentSignalResponse> recordContentSignal(
    dzerothrankingsv1rankings.RecordContentSignalRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.RankingService.recordContentSignal,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
