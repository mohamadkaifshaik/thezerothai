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
