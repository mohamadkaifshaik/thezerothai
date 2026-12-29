# One complete reporting day. Keep workload attribution separate from
# project-wide writes, which include unrelated features and maintenance.
def count: type == "number" and . >= 0 and floor == .;
if (.staged_events | count) and (.confirmed_stats_writes | count)
    and (.database_writes | count) and .confirmed_stats_writes <= .database_writes
    and (.previous_days | type == "array" and length == 7 and all(.[]; count))
    and (.budget_batches | count and . > 0)
then
  (.staged_events * 1000) as $estimate |
  (.budget_batches * 1000) as $budget |
  {
    estimated_attempts: $estimate,
    confirmed_stats_writes,
    estimate_minus_confirmed: ($estimate - .confirmed_stats_writes),
    database_writes,
    database_change_from_mean: (.database_writes - (.previous_days | add / length)),
    budget_writes: $budget,
    confirmed_at_or_above_budget: (.confirmed_stats_writes >= $budget)
  }
else error("Missing or inconsistent counts. Hold rollout and check the reporting window.")
end
