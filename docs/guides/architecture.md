# Architecture

How Dzeroth is put together: what the product does, how a request travels, which module owns what, and the rules that
keep the modules apart. For the client's own structure, read [app/README.md](../../app/README.md) after this. To change
something, continue with [development.md](development.md).

## What the product does (use cases)

Dzeroth is a social network where text is the main medium. Each capability below is one backend module (a Go package
under `backend/internal/`), one proto package (`proto/dzeroth/<pkg>/v1`) and, on the client, one folder under
`app/lib/features/`. Start from the capability you are changing; the three names line up.

| Capability | What a user does | Backend module | Client feature |
|---|---|---|---|
| Identity and accounts | Sign in (Google, Apple, email), pick a @handle, edit a profile, export or delete the account | `identity` | `auth`, `onboarding`, `profile`, `account`, `settings` |
| Posts | Write posts, threads, replies, quotes, polls, drafts, scheduled posts; attach up to 20 photos, one GIF or one video | `posts`, `media` | `posts`, `media` |
| Social graph | Follow, request to follow a private account, block, mute | `graph` | `graph` |
| Timeline | Read the home feed, a profile's feed, a list's feed | `timeline` (no storage of its own: feeds are built on read) | `timeline`, `home` |
| Engagement | Like, repost, bookmark, vote, share; view counts | `engagement` | `engagement` |
| Messages | 1:1 conversations and group chats (up to 20 people and 20 devices), end-to-end encrypted with MLS; plaintext is refused wherever `e2ee_required` is on. Photos, voice messages, files, video, replies, forwarding, pins, history transfer and encrypted backup each have their own flag. Delivery is by push and polling (the realtime socket is off and no client uses it) | `messaging`, `keys`, `realtime` | `messages`, `keys` |
| Communities and lists | Join interest communities; curate lists and pin them as Home tabs | `communities`, `lists` | `communities`, `lists` |
| Articles | Long-form articles read separately from timeline previews; publishing needs the Plus subscription | `articles` | `articles` |
| Plans (beacons) | Time-boxed invitations with request-to-join, tied to a chosen area | `beacons`, `location` | `beacons`, `location` |
| Search and discovery | People, posts, lists, communities, hashtags, trends, an explore feed, regional rankings | `search`, `rankings` | `search`, `rankings` |
| Notifications | In-app list and push, with preferences | `notifications` | `notifications` |
| Safety | Report content, see your account status and appeal; staff work cases in the app's moderation console or with `opsctl` | `moderation` | `moderation` |
| Creator tools | Creator Studio with an account overview and insights | `identity` (`GetCreatorInsights`) | `creator_studio`, `creator_insights` |
| Premium | Subscription status, authoritative on the server; checkout is not open yet | `billing` | `premium` |
| Full Story | Context added to a post and rated by the community, with contributor recognition. Off in every environment (`full_story`, `story_rewards`) | `stories` | `stories` |
| Public web | Landing page and app waitlist; server-rendered previews and social cards for public pages | `waitlist`, `webpreview` | `app/web/landing.html` |

Encrypted messages are the one area with their own Rust code. [crypto/README.md](../../crypto/README.md) explains where it sits in the
system and how a message travels; read it before touching `messaging`, `keys`, `app/lib/core/crypto`,
`app/lib/core/vault` or `app/lib/features/messages/domain/e2ee`.

## How the system fits together

```
 Flutter app (web, Android; iOS not released)           Google Cloud
 --------------------------------------------           ------------------------------------------------
 screens -> cubits/blocs -> repositories                Firebase Hosting (web app, /api/** rewrite) -+
        |                        |                                                                    |
   drift cache (local)      ApiClient (Connect-RPC over HTTPS, protobuf) --------------------------> Cloud Run "api"
   vault (encrypted chats)  interceptors: App Check + Firebase ID token                              (one Go binary)
                                                                                                          |
                                                                                Cloud Run "media-screen" (private, FFmpeg)
 Firebase Auth (identity provider) <- ID token verified by the API              Firestore  <-- the only datastore; the API
 Realtime: WebSocket /ws/messaging (built, off: REALTIME_WS)                    reaches it with the Admin SDK, clients never
                                                                                Cloud Storage (media), Pub/Sub (push + jobs),
 Operators: opsctl, seedstudio (never deployed)                                 Cloud Scheduler (cron), Secret Manager
```

- **One API process.** `backend/cmd/api` builds one HTTP server. Every client call is a Connect-RPC (HTTP + protobuf)
  procedure generated from `proto/`. The other kinds of route are `/internal/*` (Pub/Sub push and cron, protected by an
  OIDC verifier), the signed RevenueCat webhook, and a short allowlist of public routes (`publicRoutes` in
  `backend/internal/apiserver/routes.go`): health, web previews and the waitlist.
- **One helper service.** With `MEDIA_SCREEN_MODE=remote` (the Terraform default) the API asks the private `media-screen`
  service for the still frames of a GIF or video; with `local` it builds them itself.
- **Firestore is private to the server.** `firebase/firestore.rules` denies every client read and write; all access goes
  through the Go API.
- **The contract is the proto.** `proto/dzeroth/<pkg>/v1/*.proto` header comments are the authoritative spec for
  behaviour, limits, errors and feature flags of each service. Read the header of the service you change before the code.
- **Client and server are versioned separately.** The client sends its capability level in the `x-dz-client` header, the
  server can set a minimum, and the client shows a feature only if `GetMe` lists it in `enabled_features`.

## The path of one request (backend)

1. Hosting forwards `/api/**` to Cloud Run. `backend/cmd/api/main.go` loads config, checks App Check settings and calls
   `apiserver.Build` (`backend/internal/apiserver/apiserver.go`), the only composition root. The end-to-end smoke tests in
   `backend/e2e` boot the same handler.
2. Outer layers: CORS, a per-IP flood limit (`/health` exempt), a request size cap, then the route table
   (`routes.go`). Only `routeTable` creates a mux; a guard test forbids any other.
3. Interceptor chain (`apiserver/chain.go`, pinned by `chain_test.go`), outermost first: logging, panic recovery, a 25 s
   deadline, client info, App Check, Firebase ID token, verified identity, session cut, sign-in method, rate limit, token revocation,
   session audit, degraded mode, account status, moderation restrictions, error mapping, public-id translation. Order
   matters: the session cut runs before the rate limiter.
4. The generated handler calls the module's `Server` (`internal/<module>/server.go`). It is thin: read the caller's uid
   from the context (never from the request body), check the feature flag, set a deadline, convert proto to domain types,
   call `Service`.
5. `Service` (`service*.go`) applies, in order: feature flag, validation, idempotency, policy and cross-module reads
   through other modules' `api.go`, then its `Repo`.
6. `Repo` (`repo_firestore*.go`) talks to Firestore in transactions or `store.Batch`. Errors are `*apierr.Error` and are
   mapped once, in `mw.ErrorMapping`; unknown errors become a generic INTERNAL and never leak.

The way back is the same list in reverse. On the client, `app/lib/core/network/connect_error_mapper.dart` turns the
server's `ErrorReason` into a typed `AppException`, so screens branch on a type and never on a message.

## Work that no request does

Some work runs after the response, or on a clock. All of it enters through `/internal/*`, registered in
`backend/internal/apiserver/internal_routes_wiring.go` behind the OIDC verifier.

| Kind | How it runs | Examples |
|---|---|---|
| Pub/Sub push | a module publishes, Pub/Sub calls `/internal/pubsub/*` | account deletion and export jobs, clean-up after a post is deleted, notification fan-out |
| Cron | Cloud Scheduler calls `/internal/cron/*` | daily maintenance, trends and rankings refresh, publishing scheduled posts, counter roll-ups, sweeps |
| Outbox | an item is written in the same transaction as the change, then done at once or retried by the sweep | clean-up after a post is deleted, the notices of a cancelled plan |

Notifications use the outbox differently. They are published after the change is committed, and an outbox item is written only
if that publish fails. If the process stops between the two, the notification is lost.

Locally there is no scheduler and no push subscription: notifications are delivered inline
(`NOTIFICATIONS_DELIVERY=inline`), and you call a cron route by hand when you need it
(see [debugging.md](debugging.md#background-work-does-not-run-locally)).

## Backend modules

Each module has its own README with its files, dependencies and extension points:
[backend/internal/README.md](../../backend/internal/README.md).

| Module | Owns | Depends on |
|---|---|---|
| `identity` | `users/{uid}`, handles, public ids, privacy, session cut, creator insights, account lifecycle and deletion | location (place catalogue only) |
| `graph` | follows, follow requests, blocks, mutes | identity |
| `posts` | posts, scheduled posts, polls | graph, identity |
| `timeline` | nothing stored; feeds computed on read | communities, graph, identity, lists, posts |
| `engagement` | likes, reposts, bookmarks, poll votes, shares | graph, identity, posts |
| `media` | media records, signed upload and delivery URLs, screening | none |
| `notifications` | notifications, devices, push tokens | graph, identity |
| `search` | trends, people, posts and explore search | communities, graph, identity, lists, posts, timeline |
| `moderation` | reports, cases, appeals, account restrictions, the staff audit log | identity, posts |
| `messaging` | conversations, groups, messages, MLS commits and welcomes, message archives and backups | graph, identity, keys, posts |
| `keys` | E2EE device directory and key packages | none |
| `communities`, `lists` | their own collections | graph, identity |
| `articles`, `stories` | their own collections | posts |
| `beacons` | plans and their participants | communities, graph, identity, location |
| `rankings` | leaderboards and opt-ins | identity, location |
| `location`, `billing`, `waitlist` | their own collections | none |
| `realtime` | in-memory WebSocket hub, nothing persisted | none |
| `webpreview` | public server-rendered previews and OG cards; nothing stored | none |
| `firestoreindexes` | a test-only package that checks the queries against `firebase/firestore.indexes.json` | none |
| `apiserver` | wiring only | everything |

Each module owns its collections. Other modules use it only through its `api.go` interfaces (the consumer declares the
interface to avoid import cycles). A few modules read `users` directly (billing, rankings seed, search explore); treat
that as a documented exception to check, not as a pattern to copy. Shared infrastructure is in `backend/pkg/platform/`:

| Package | Role |
|---|---|
| `apierr` | the one error type (`code`, `reason`, `message`, `metadata`) |
| `authn` | ID token and App Check verification, `UIDFromContext`, account status and session-cut interceptors |
| `config` | environment-variable config and feature specs |
| `flags` | `FEATURE_*` registry: off, allowlist, percent, on |
| `idempotency` | `idempotency/{hash}` records, key format check |
| `cursor` | sealed (AES-GCM), bound, expiring page tokens |
| `limits`, `ratelimit` | page-size clamp; token buckets, daily caps, per-IP guard |
| `store`, `fsclient` | Firestore client, `Batch` unit of work, transaction helpers |
| `publicid`, `userref` | uid to public-id translation, driven by the `user_ref` proto option |
| `outbox`, `pubsubpush`, `pubsubpublish` | durable post-commit work, Pub/Sub push verification and publish |
| `logger`, `mw`, `degraded`, `cache`, `objstore`, `ticks`, `quota`, `snowflake` | logging with hashed ids, interceptors, read-only mode, caches, signed URLs, verification marks, counters, ids |
| `clientinfo`, `httpcors`, `health` | the app's capability header, browser CORS, the health probe |
| `handle`, `ids`, `namekey`, `pageresume`, `shardcount`, `riskhash` | the @handle grammar, uid format, name folding for search, resuming a page over a changing list, sharded counters, keyed hashes for risk signals |

## Conventions that must not break

- **The caller is the token, not the body.** Never read a user id from a request field to decide who is calling.
- **Thin handlers, plain domain types.** No Firestore code in `server.go`; no proto types in `api.go` or `service*.go`.
- **Errors:** return `*apierr.Error`; never build a `connect.Error` in a service. Flag-off is `flags.DisabledError()`.
- **Feature flags** are checked inside each service or server (not in a shared interceptor), before any Firestore read. A
  new flag needs a spec and load line in `backend/pkg/platform/config/config.go`, registration in
  `backend/internal/apiserver/flags_wiring.go`, and an entry in `scripts/promotion/flag-ceiling.json` (owner-reviewed).
- **Idempotency:** every mutating RPC takes `idempotency_key` (16 to 64 of `[A-Za-z0-9_-]`) and validates its format.
- **Pagination:** every list clamps with `limits.ClampPageSize` and uses sealed `cursor` tokens, never offsets.
- **Rate limits** live in `backend/internal/apiserver/ratelimit_config.go`; an RPC not listed gets the per-user default bucket.
- **Reads are marked** `option idempotency_level = NO_SIDE_EFFECTS` in the proto, because read-only (degraded) mode blocks every RPC without it.
- **User ids in protos** need the `user_ref` option; `backend/pkg/platform/userref` has a guard test. Modules keep Firebase uids
  internally and never translate ids themselves; the edge swaps them for public ids (`u` + 26 characters) when
  `FEATURE_PUBLIC_IDS` is on.
- **Logs carry no uids, handles, text or tokens.** Use `logger.HashUID` and enums, counts and booleans.
- **A new Firestore collection needs an owner for erasure and export:** `apiserver/lifecycle_collections_guard_test.go`
  fails otherwise. Queries that need a composite index go into `firebase/firestore.indexes.json` (the emulator does not
  enforce indexes).
- **Generated code is never edited** (`backend/gen`, `app/lib/gen`, `*.g.dart`, `*.freezed.dart`, the Rust bridge output).

## Where the pieces are named

| You know | Look in |
|---|---|
| an RPC name | `proto/dzeroth/<pkg>/v1/<pkg>.proto`, then `backend/internal/<pkg>/server*.go` |
| a route in the app | `app/lib/core/router/app_router.dart` and `app/lib/core/router/routes/` |
| a feature flag's wire name | `backend/pkg/platform/config/config.go`, and `app/lib/features/<f>/domain/*_feature_flag.dart` |
| a Firestore collection | `backend/internal/apiserver/lifecycle_collections_guard_test.go`: every collection, its owner and how it is erased |
| an error reason | `proto/dzeroth/common/v1/common.proto` (`ErrorReason`) |
| a rate limit | `backend/internal/apiserver/ratelimit_config.go` |
| a cron or job route | `backend/internal/apiserver/internal_routes_wiring.go` |
