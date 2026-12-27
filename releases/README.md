# Release readiness records

`promote-prod.yml` refuses to shift prod traffic for tag `vX.Y.Z` unless
`releases/vX.Y.Z-readiness.md` exists on that tag and contains a line that is exactly:

```
VERDICT: GO
```

Write the record (what was checked, by whom, the verdict) and merge it before tagging the release.

Then, before the tag:

1. Run the `CI` workflow by hand on `main` (Actions > CI > Run workflow) while the merged record is its newest commit, and
   wait until it is green. CI does not run on `main` by itself.
2. Tag exactly that commit.

`release-prod.yml` and `promote-prod.yml` refuse a commit that is not on `main` or has no such green run. If you tagged first,
run CI on the tag, then re-run the failed release job.

A record that is still being worked on ends with `VERDICT: PENDING`; the tag cannot be promoted until that line changes.
