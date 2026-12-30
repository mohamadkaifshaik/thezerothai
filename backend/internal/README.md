# Backend modules

One folder per capability. Each has a README with its files, dependencies and extension points.

## Content

| Module | What it does |
|---|---|
| [posts](posts/README.md) | Posts, threads, quotes, polls, scheduled posts, and who may see a post |
| [engagement](engagement/README.md) | Likes, reposts, bookmarks, votes, shares, views |
| [timeline](timeline/README.md) | The Home, profile, list and community feeds (stores nothing) |
| [articles](articles/README.md) | Long-form articles |
| [stories](stories/README.md) | Context that people add to a post (off everywhere) |
| [media](media/README.md) | Photos, GIFs and videos: upload, screening, clean-up |

## People and messages

| Module | What it does |
|---|---|
| [identity](identity/README.md) | Accounts, profiles, handles, sessions, deletion and export |
| [graph](graph/README.md) | Follows, requests, blocks, mutes |
| [keys](keys/README.md) | The directory of encryption devices |
| [messaging](messaging/README.md) | Direct messages and groups, end-to-end encrypted |
| [realtime](realtime/README.md) | WebSocket hub (built, off) |
| [notifications](notifications/README.md) | The notification list and push |

## Places and discovery

| Module | What it does |
|---|---|
| [communities](communities/README.md) | Communities, their members and moderators |
| [lists](lists/README.md) | Curated lists of accounts |
| [beacons](beacons/README.md) | Plans: doing something together |
| [location](location/README.md) | The area a person chose |
| [search](search/README.md) | Search, trends and Explore |
| [rankings](rankings/README.md) | Top creators by region |

## Safety and business

| Module | What it does |
|---|---|
| [moderation](moderation/README.md) | Reports, cases, decisions, appeals, staff |
| [billing](billing/README.md) | The Plus subscription |
| [waitlist](waitlist/README.md) | Signups before launch |
| [webpreview](webpreview/README.md) | Public pages and social cards |

## Not a domain module

| Module | What it does |
|---|---|
| [apiserver](apiserver/README.md) | Wiring only: builds and joins everything |
| [firestoreindexes](firestoreindexes/README.md) | Tests that every query has an index |

## How a module is laid out

The modules use the same file names, so once you know one you can read them all:

| File | Holds |
|---|---|
| `api.go` | The package comment, and the interfaces other modules may use. **Start here.** |
| `model.go` | Documents, limits, and sometimes the `Repo` interface |
| `server*.go` | Connect handlers. Thin: caller, flag, deadline, conversion. |
| `service*.go` | The rules. No Firestore, no proto types. |
| `repo*.go` | Firestore, in transactions or batches |
| `convert.go` | Between proto and domain types |
| `cache.go` | The copy each process keeps for a short time |
| `purge*.go`, `eraser.go` | What account deletion removes |
| `export*.go` | What the data export includes |
| `report.go` | What `moderation` asks when someone reports this kind of thing |
| `repo_moderation.go`, `backfill*.go`, `repo_recount*.go` | Called by `opsctl`, not by the API |

The prefix groups files: everything about scheduled posts in `posts` has `scheduled` in its name, everything about groups in
`messaging` starts with `groups_`.

Tests sit beside the code. `*_integration_test.go` needs the emulators.

## Rules between modules

- A module owns its collections. Nobody else reads or writes them. The few exceptions are listed in
  [architecture.md](../../docs/guides/architecture.md#backend-modules).
- To use another module, depend on an interface in its `api.go`. If that would make an import cycle, declare the interface
  yourself and let `apiserver` join the two.
- The dependency table is in [architecture.md](../../docs/guides/architecture.md#backend-modules).

Some package comments were written while a module was being built, and describe steps that have long been finished. When a
comment and the code disagree, the code is right.
