# Location

The record of the Location feature as it is in the code: what it stores, what the user agrees to, how it is erased
and exported, and the limits and alerts around it. It replaces the "ADR pending" that the lifecycle guard cited for
`locationArea` and `locationConsents` (`backend/internal/apiserver/lifecycle_collections_guard_test.go`). It follows
the location design of 2026-11-15, the consent and counsel review packs of 2026-11-16 (`docs/audits/`), and the
location audit of 2026-12-18.

## Decision

Location is place-based. A user chooses a named area (a neighbourhood or a whole city) from a curated catalogue; the
app never reads the device position, and no coordinate exists anywhere in the system. Only the user sees their own
area. Its one use is Explore > Nearby: public plans whose organiser chose an area in or next to the user's area.

Why: a chosen area answers "what is happening near me" without collecting a precise, continuously changing personal
location, keeps the consent simple (one purpose, one choice), and keeps nothing a stalker could use: no user's area is
ever returned to anyone else, and Nearby matches plans, never people.

## Catalogue

- `backend/internal/location/areas/areas.json`, embedded in the binary (`location.DefaultCatalog()`), with a
  `version`. Entries are `CITY` or `AREA` (a neighbourhood inside a city), with aliases for on-device search and up to
  8 curated, symmetric neighbours per `AREA`.
- Ids are permanent: never renamed, reused or deleted. A withdrawn entry is `retired` (it still resolves its label
  and cannot be picked or set). A retired entry may name a `successor`, the live id that replaced it;
  `Catalog.Resolve` follows that chain (`backend/internal/location/api.go`).
- The app downloads the catalogue with `ListAreas` and caches it; search runs on the device.

## What is stored

| Document | Fields | Lifetime |
|---|---|---|
| `users/{uid}/locationArea/current` | `areaId`, `purposes`, `consentCopyVersion`, `adultConfirmedAt`, `consentedAt`, `updatedAt`, and the per-day change counter `changesDay`, `changesToday` | until the user clears it or deletes the account; no TTL, by choice |
| `users/{uid}/locationConsents/{snowflake}` | `purpose`, `action` (granted or withdrawn), `copyVersion`, `adultConfirmed`, `at`; no area id | append-only consent log, until account deletion |
| `idempotency/{hash}` | the request hash of a `SetArea` or `ClearArea` (the key is mixed into the hash so an area id cannot be recovered from it) | 24 h TTL |

Plans (beacons) carry their own organiser-chosen area: `areaId`, `cityId` and `nearAreaIds` (the area plus its
catalogue neighbours) on `beacons/{beaconId}` (`backend/internal/beacons/area.go`). That is the plan's place, not a
person's.

Clients cannot read or write any of this: `firebase/firestore.rules` is deny-all, and
`backend/e2e/client_rules_test.go` checks it for both location collections.

## Consent

- One purpose, `plans_nearby`. Setting an area records a grant with the version of the rationale copy the user saw and
  their confirmation that they are an adult; clearing the area records a withdrawal and deletes the area document.
- A consent below `LOCATION_CONSENT_MIN_COPY_VERSION` no longer counts: the stored area is treated as unset until the
  user agrees to the current copy.
- At most `LOCATION_CONSENT_CHANGES_PER_DAY` (default 10) consent records and `LOCATION_AREA_CHANGES_PER_DAY`
  (default 20) area changes per user per IST day; past either, `FAILED_PRECONDITION` with `LIMIT_REACHED`.

## Nearby

`ListNearbyBeacons` (`backend/internal/beacons/service_nearby.go`) lists public open and full plans in one catalogue
area, soonest first, with the `area` scope (the area and its neighbours, matched on `nearAreaIds`) or the `city` scope
(matched on `cityId`). With no area in the request it reads the caller's stored area through `location.Reader`; a
retired stored area follows its successor. The count on the first page is K-anonymous (`LOCATION_NEARBY_K_MIN`,
default 5: fewer reads "a few"). No area id is logged. `from` and `before` keep one day or a weekend, in the query.
`activity` keeps one activity; the Nearby indexes do not hold it, so the service picks its rows out of at most 4 reads
of 51 plans per call: a page can be short while a next token is set, and the count is sent only when the reads reached
the end.

`ListAreaPlanCounts` (`backend/internal/beacons/service_area_counts.go`) answers the same count for every place of the
catalogue, for the area picker: whole cities first, then the neighbourhoods of the cities that have plans, one count
aggregation each (133 cities and 91 areas today). It is one answer for everyone, kept by each instance for 10 minutes, so a
full refresh costs at most about 220 reads whatever the number of callers. Under `LOCATION_NEARBY_K_MIN` an area reads "a
few", and 20 or more is rounded to tens. It is counted before blocks and hidden plans apply, so "a few" can open on an
empty list; it names a place, never a person or a plan.

A missing composite index makes Nearby fail with "index not ready"; the `beacons_nearby_index_not_ready` alert in
`infra/terraform/modules/monitoring/main.tf` reports it.

When the catalogue retires an area or changes its neighbours, plans keep the old `nearAreaIds` until
`opsctl beacon restamp-areas` rewrites them from the current catalogue (dry run first).

## Erasure and export

Deleting `users/{uid}` removes neither collection. The `location` account-deletion step
(`backend/internal/location/purge.go`, registered in `backend/internal/apiserver/lifecycle/location.go` whether or
not `FEATURE_LOCATION` is on) deletes the area document, then the consent log in pages, and the `location` section of
the account export (`backend/internal/location/export.go`) carries both. This follows the ADR-0011 Q1 pattern and the
owner's DPDP line: location data is erased and exported with the account.

## App

- Flag `location` (`FEATURE_LOCATION`) gates setting an area and Nearby; reading the catalogue is gated only by the flag
  not being globally off.
- The app declares no location permission and no location usage string, and ships no location package:
  `app/test/guards/location_permission_guard_test.dart` fails the build if one appears.
