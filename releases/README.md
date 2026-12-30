# Release readiness records

## 1. Decide before tagging

Record the pre-release checks, the reviewer, rollback target and decision in
`releases/vX.Y.Z-readiness.md`. Leave `VERDICT: PENDING` in an unfinished record.
The production reviewer changes it to a single `VERDICT: GO` line only when those checks pass.
Merge the record before tagging. A GO authorizes building the candidate. Promotion also needs the evidence below.

## 2. Check the merged commit

Run the full `CI` workflow manually on the merged commit on `main`. Wait for green, then tag that
exact commit. Both release and promotion verify membership on main and the latest full CI result.
If the commit was already tagged, run CI on that tag and rerun the release job. Keep the tag immutable.

## 3. Verify after the tagged build

Wait for `release-prod.yml` to finish. Save dated evidence in a restricted release record outside the tagged
tree. Include the CI and release run URLs, image digest, Android artifact name and archive digest.
Confirm the following before stage 10:

- Check the Dart and Rust symbol job. Confirm the release test crash is readable in Crashlytics, including Kotlin frames.
- Verify migrations and backfills since the previous production release and record the result.
  Confirm the staged Firestore indexes are ready. Promotion rechecks readiness before shifting traffic.
- Review the [sign-in checks](../docs/runbooks/auth-production-signoff.md) and
  [retention evidence](../docs/runbooks/media-gc-rollout.md). Keep account data and credentials out of the record.

Then, once the candidate is serving canary traffic (before stage 100), confirm real-phone behavior:

- Verify the signed Android bundle from this run on two real phones. Test registration, messages both ways
  with the app closed, a notification reply and a shared link. If selling Plus, make one real
  purchase and check Plus, restore, cancellation and a refund. Production accepts only real receipts, so a license
  tester's purchase never becomes Plus here; those tests belong in dev, following
  [the sandbox checklist](../docs/runbooks/PREMIUM_SANDBOX_CHECKLIST.md).
  (Before stage 10, the candidate has `--no-traffic` while the signed bundle targets the main production URL, so
  `devices_passed` and `device_record` are required at stage 100 rather than stage 10.)

Set the GitHub **prod environment secret** `PROD_RELEASE_EVIDENCE` to a single JSON object like the template below,
replacing all placeholders and setting the booleans only after verification. Use the GitHub Actions artifact API's
`digest` of the signed `android-aab-<tag>-attempt-<N>` archive from that run for `android_digest` (re-running only a
failed symbols job leaves the signed bundle on an earlier attempt of the same run, which is accepted). Use the deployed
candidate image's `sha256:…` for `image_digest`. Restrict secret administration to release owners.

```json
{
  "tag": "vX.Y.Z",
  "sha": "<40 lowercase hex digits>",
  "image_digest": "sha256:<64 lowercase hex digits>",
  "run_id": 0,
  "android_digest": "sha256:<64 lowercase hex digits>",
  "reviewer": "<reviewer>",
  "device_record": "<restricted record reference (required at stage 100)>",
  "crash_record": "<restricted record reference>",
  "migrations_record": "<restricted record reference>",
  "auth_record": "<restricted record reference>",
  "retention_record": "<restricted record reference>",
  "devices_passed": false,
  "crash_readable": false,
  "approved": false
}
```

Run the manual promotion for 10%, observe the canary and complete real-phone verification, update `device_record` and
`devices_passed: true` in `PROD_RELEASE_EVIDENCE`, then repeat for 100%. Both stages validate the protected
attestation, release run, symbol job, signed artifact and candidate digest before traffic changes; stage 100 also
requires `devices_passed` and `device_record`. The reviewer is responsible for the contents of the referenced records.
The workflow checks their presence.
