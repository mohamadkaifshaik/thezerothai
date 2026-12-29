# Media garbage collection rollout

Two settings clean up media nobody can see any more. Before the media audit of 2026-12-13 both defaulted to `off`, so
images that were finalized but never attached, and every replaced avatar, stayed in the media bucket forever.

| Terraform variable | Env var | Default now | What it does |
|---|---|---|---|
| `media_orphan_sweep` | `MEDIA_ORPHAN_SWEEP` | `mark` | The daily sweep marks unattached READY images and restores held ones. It never deletes. |
| `profile_media_retire` | `PROFILE_MEDIA_RETIRE` | `all` | A replaced or removed avatar gets `customTime`, and the media bucket's lifecycle rule deletes it 24 to 48 h later. |

A `terraform.tfvars` in a project overrides these defaults. Check the project's tfvars before applying.

## 1. Before the apply

- The media bucket's `days_since_custom_time = 1` Delete rule (`infra/terraform/modules/media-buckets`) must already be
  applied in the project. `TestMediaGCDefaultsAreOn` pins that the rule is in the module, not that it is applied.
- Back-fill documents that predate the sweep, once per project, so the sweep can see them:
  `opsctl backfill-media-orphans --project P --dry-run`, then run it again without `--dry-run`. A capped run prints a
  checkpoint; pass it back with `--after`.

## 2. Apply and soak (mark)

Apply in dev, then in prod. Leave `mark` on for at least a week. During the soak, read the daily
`media-orphan-sweep: due=… marked=… deleted=0` log line and run a read-only check with
`opsctl media-orphan-sweep --project P --profile-retire all --dry-run`.

Signs that something is wrong: an image that is still attached somewhere gets marked, or `marked` keeps growing day after
day instead of settling to a steady rate. If either happens, set `media_orphan_sweep = "off"` and apply again.

## 3. Delete

Once the soak is clean, set `media_orphan_sweep = "delete"` in the project's tfvars and apply. Marked images are deleted
by a run at least 12 h after they were marked.

## Rollback

- Sweep: set `media_orphan_sweep` to `"mark"` or `"off"`.
- Avatars: set `profile_media_retire` to `"off"`. An avatar that is already tagged still goes when the lifecycle rule
  runs. Clearing its `customTime` is the only way to save it.

## 4. Collect release evidence

Use a read-only operator session in each target project. Keep unredacted JSON outside the repository.
The checker expects Firestore Admin field resources for the default database and raw Storage JSON metadata.
The default serving bucket is `<project>-media`.

```bash
umask 077
evidence=$(mktemp -d)
gcloud firestore fields ttls list --project="$PROJECT" --database='(default)' --format=json > "$evidence/ttl.json"
gcloud storage buckets describe "gs://$PROJECT-media" --raw --format=json > "$evidence/bucket.json"
python3 scripts/promotion/checks/check-retention.py "$PROJECT" "$evidence/ttl.json" "$evidence/bucket.json"
```

Record the environment, UTC observation time and checker result. Review any override or extra policy before
continuing. The checker compares all module defaults with ACTIVE fields and checks uniform bucket access,
public access prevention, soft delete and the one-day custom-time deletion rule. Also verify the upload bucket
is private, the storage rules are closed and neither bucket has public grants. Check the actual deployed
`MEDIA_ORPHAN_SWEEP` and `PROFILE_MEDIA_RETIRE` values, including the scheduled job configuration.

Keep seven daily rows of due, marked, restored and deleted counts with the backlog trend. Document deviations,
including retries, before advancing. With synthetic data, observe expiry of a disposable document and retirement
of both avatar sizes. Verify that a pending photo survives GC across a reschedule and becomes eligible for the
normal orphan process after cancellation or failure. A clean configuration check alone cannot prove deletion.
Record mark-only operation as a pending deletion check. Follow the soak above before enabling deletion.

## 5. Private scheduled photos

The app requests `X-Dz-Scheduled: 1` on CreateUpload and waits for the same response header before sending
photo bytes. The server records a distinct purpose, screens photos as usual and keeps the two processed objects
in the private serving bucket. Finalization, draft responses and exports of unpublished media omit read links.
Schedule creation reserves each photo in the draft transaction. Only the matching publish transaction can
attach it to the post. Ordinary post, article and avatar paths reject the dedicated purpose. The usual post
audience checks then govern signed reads. Pending rows display the photo count.

**Cutover.** Keep `FEATURE_SCHEDULED_POSTS=off` during mixed-version operation; `scripts/promotion/flag-ceiling.json`
enforces `prod.flags.SCHEDULED_POSTS = off` for this cutover release so neither the 10% canary nor a rollback can mix
old and new scheduled-photo formats. Drain old API, scheduler and export workers before re-enabling. Confirm proxies
forward the header. Legacy uploads have no private reservation and cannot be promoted by the new publisher. Inventory
existing pending photo schedules before cutover. Let them finish under their original terms or coordinate cancellation
and fresh uploads with their authors. Never relabel an old upload as private. Previously issued links can remain
readable until expiry, and copies already downloaded cannot be recalled. Older clients must update to schedule photos.
Once 100% of prod traffic is on the new revision (and it is `last-good`), open a follow-up PR that adds
`SCHEDULED_POSTS` to `rollback_floors` in `scripts/promotion/flag-ceiling.json` with the merged cutover commit SHA and
raises the prod ceiling back before turning `FEATURE_SCHEDULED_POSTS` back on.

Rehearse in dev with synthetic photos. Verify no full or thumbnail read URL on finalize or replay, listing,
editing, rescheduling or export. Include adding a photo after picking a time, editing the time and switching
back to immediate post. Verify cancel and failed publish clear the hold and leave no post or reusable image.
Check normal publication and Post now as an allowed viewer and a viewer outside the audience.
Verify that rollback does not route staged media to an older URL signer.
