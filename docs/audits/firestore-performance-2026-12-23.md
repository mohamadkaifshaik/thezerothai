# Firestore architecture and performance audit

Read-only audit of commit `b7fdee8`, 2026-12-23.

**Paths.** Unless they start with `app/`, `infra/`, `firebase/`, `scripts/` or `docs/`, paths are relative to `backend/`. So `internal/posts/...` means `backend/internal/posts/...`.

## Status of the fixes

Everything below was fixed on 2026-12-23 except the last four rows. The findings describe the code as it was audited.

| Finding | Status |
| --- | --- |
| P0-1 digest sweep, P0-2 report clusters | Fixed. A test now compares the Go queries with the declared indexes. |
| P1-1 open threads, P2-2 top replies | Fixed. A thread's first page is shared for 5 s, and later pages of top replies for 60 s. |
| P1-2 popular accounts, P2-5 communities and lists | Fixed behind `HOT_SOCIAL_COUNTER_THRESHOLD`: on in dev, off in prod (`docs/runbooks/hot-social-counters.md`). |
| P1-3 busy group chats | Fixed behind `GROUP_READ_POSITIONS`: on in dev, off in prod. |
| P1-4 post views | Fixed. One document per viewer and day. |
| P1-5 latest posts | Fixed. Needs the new posts(isReply, createdAt) index, which a release deploys and waits for. |
| P2-1, P2-9 unused indexes, `riskSignals` expiry | Fixed in config. The expiry policy needs a `terraform apply`. |
| P2-3, P2-6, P2-7, P3-2, P3-3, P3-4 round trips | Fixed. |
| P2-8 guards | Fixed. The promotion also waits for single-field indexes. |
| P1-6 expiry policies | Open: only someone with project access can see which ones exist. |
| P2-4 rankings scan | Not changed: the saving is small and a mistake gives a wrong leaderboard. |
| P3-1 articles index | Not changed: needs Query Explain on a real project first. |
| P3-5 | Left as it is, as recommended. |

## Summary

The data layer is in good shape. There is no `Offset()` anywhere, list queries carry a limit, known ids are read with `GetAll`, and hot post counters are already sharded. The Flutter app never touches Firestore: the rules deny everything (`firebase/firestore.rules:6-12`), so there are no `.snapshots()` listeners.

What is left falls into three groups:

1. **Two queries have no index and will fail on a real project** (P0). Both failures are silent, and the emulator cannot catch them.
2. **Reads that every viewer repeats** (P1). The largest is an open post thread, which the app polls every 8 seconds and the server never caches.
3. **Documents too many people write to** (P1). These are a popular account's profile and a busy group chat.

### What this audit could not check

- **No live project was queried.** Read counts below come from the code (limits × calls), not from billing data. Latency and contention claims are reasoned, not measured.
- **Flag state is unknown.** Most features default to `off` in Terraform, and the real `tfvars` are not in the repository. Several findings cost nothing until their flag is on; each one says which flag.
- **Index and TTL deployment state is unknown.** This report compares code with config files, not with what is deployed.

---

# Phase 1: Architecture inventory

## 1.1 Diagram

Solid arrows are subcollections. Dotted arrows are references by id.

```mermaid
flowchart LR
  subgraph ID["Identity and graph"]
    users["users/{uid}"]
    handles["handles/{handle}"]
    publicIds["publicIds/{id}"]
    graphc["graph/{uid}"]
    follows["follows/{a}_{b}"]
    followRequests["followRequests/{a}_{b}"]
    followChurn["followChurn/{a}_{b}_{day}"]
    privacy["privacy/protectedAuthors"]
  end
  subgraph USUB["Under users/{uid}"]
    notifications["notifications (CG)"]
    devices["devices"]
    settings["settings (CG, no index)"]
    bookmarks["bookmarks"]
    impressions["impressions"]
    dailyStats["dailyStats"]
    scheduled["scheduled (CG)"]
    exploreHidden["exploreHidden (CG)"]
    dmInbox["dmInbox / dmRequests"]
    welcomes["dmWelcomes / groupWelcomes"]
    archives["messageArchives"]
    keyDevices["keyDevices"]
    keyPackages["keyPackages"]
    beaconMemberships["beaconMemberships (CG)"]
    location["locationArea / locationConsents"]
  end
  subgraph CONTENT["Content"]
    posts["posts/{id}"]
    viewShards["viewShards/{0..9}"]
    modLog["modLog"]
    viewDirty["viewDirty/{window}_{post}"]
    articles["articles/{id}"]
    media["media/{id}"]
    likes["likes / reposts / postShares / pollVotes"]
    userLikes["userLikes/{uid}"]
    stories["stories/{id}"]
    storyNodes["storyNodes / storyNodeVotes"]
  end
  subgraph SOCIAL["Lists, communities, beacons"]
    lists["lists/{id}"]
    listFollows["listFollows/{list}_{uid}"]
    communities["communities/{id}"]
    communityMembers["communityMembers/{uid}"]
    communityMemberships["communityMemberships/{uid}"]
    beacons["beacons/{id}"]
    beaconParticipants["beaconParticipants (CG)"]
  end
  subgraph MSG["Messaging, end-to-end encrypted"]
    conversations["conversations/{hash}"]
    messages["messages (CG)"]
    commits["commits"]
    groups["groups/{gid}"]
    groupMessages["groupMessages (CG)"]
    groupCommits["groupCommits / groupWelcomeData"]
  end
  subgraph MODR["Moderation"]
    reports["reports/{hash}"]
    evidence["evidence/message"]
    cases["moderationCases/{id}"]
    enforcements["enforcements"]
    restrictions["accountRestrictions/{uid}"]
    challenges["challenges + votes"]
  end
  subgraph RANK["Rankings"]
    rProfiles["rankingsProfiles/{uid}"]
    rDaily["rankingsDaily"]
    rBoards["rankingsSnapshots / rankingsUserRanks"]
  end

  users --> notifications & devices & settings & bookmarks & impressions & dailyStats & scheduled & exploreHidden
  users --> dmInbox & welcomes & archives & keyDevices & beaconMemberships & location
  keyDevices --> keyPackages
  posts --> viewShards & modLog
  communities --> communityMembers
  beacons --> beaconParticipants
  conversations --> messages & commits
  groups --> groupMessages & groupCommits
  reports --> evidence

  handles -. uid .-> users
  publicIds -. uid .-> users
  graphc -. following, blockedBy .-> users
  follows -. followerId, followeeId .-> users
  followRequests -. followeeId .-> users
  posts -. authorId .-> users
  posts -. conversationId, quoteOfId, repostOfId .-> posts
  posts -. communityId .-> communities
  posts -. beaconId .-> beacons
  posts -. storyId .-> stories
  posts -. mediaId .-> media
  articles -. postId .-> posts
  likes -. postId, uid .-> posts
  userLikes -. recent, bookmarks .-> posts
  viewDirty -. postId .-> posts
  storyNodes -. storyId .-> stories
  listFollows -. listId .-> lists
  lists -. memberIds .-> users
  communityMemberships -. joined .-> communities
  beaconMemberships -. beaconId .-> beacons
  dmInbox -. convId .-> conversations
  groups -. members .-> users
  reports -. caseId .-> cases
  enforcements -. uid .-> users
  rDaily -. uid .-> rProfiles
```

"CG" marks collections that code queries as a collection group. Operational collections are left out of the diagram for legibility: `idempotency`, `quotas`, `outbox`, `sharedDailyCaps`, `exports`, `trends`, `waitlist`, `admin`, `billing*`.

## 1.2 Master collection catalog

Only the Go API writes or reads Firestore. "Writer → reader" names the Go module that owns the collection, then the main read surface. **TTL** means a policy exists in `infra/terraform/modules/firestore/variables.tf`; the field is always `expireAt`.

ID types: **snowflake** is a time-ordered 19-digit id, **hash** is a deterministic digest, **natural** is built from other ids.

### Identity, graph and account

| Path | ID | Schema | Key fields and growth risk | Writer → reader | TTL |
|---|---|---|---|---|---|
| `users/{uid}` | natural | `internal/identity/repo_firestore.go:56` | Profile plus 3 counters. **`followersCount` is a hot field** (P1-2) | identity, billing, graph, posts → every API call, cached 60 s | none |
| `handles/{handle}` | natural | `internal/identity/repo_firestore.go:234` | Small | identity → handle lookup | 14 days, released handles only |
| `publicIds/{id}` | random | `internal/identity/repo_firestore.go:234` | Small | identity → profile links | none |
| `graph/{uid}` | natural | `internal/graph/repo_firestore.go:45` | 5 arrays, capped at 5,000 + 2,000 + 2,000 + 500 + 10,000, about 566 KB worst case (`internal/graph/repo_firestore.go:33`). All index-exempt | graph → feeds, blocks, every direct message | none |
| `follows/{a}_{b}` | natural | `internal/graph/repo_firestore.go:113` | Small | graph → follower lists, suggestions | none |
| `followRequests/{a}_{b}` | natural | `internal/graph/purge_requests.go:56` | Small | graph → request inbox | none |
| `followChurn/{a}_{b}_{day}` | natural | `internal/graph/follow_churn.go:68` | Counter | graph → follow | 48 h |
| `privacy/protectedAuthors` | fixed | `internal/identity/repo_privacy_firestore.go:65` | One `uids` array for all private accounts, capped | identity → every feed, cached | none |
| `quotas/{uid}` | natural | `pkg/platform/quota/quota.go:73` | 20-entry `recentPostKeys`, **indexed for no reason** (P2-1) | shared → post, DM, report | none |
| `exports/{id}` | see code | `internal/identity/repo_lifecycle_firestore.go:35` | Checkpoint blob | identity → export screen, backstop | yes |
| `users/{uid}/private/{doc}` | see code | `internal/identity/repo_lifecycle_firestore.go:330` | Only erased, no writer found | none → erasure | none |
| `riskSignals/{hash}` | hash | `internal/identity/risk.go:129` | Code says 7-day TTL. **No TTL policy exists** (P2-9) | no caller today | **missing** |
| `billingCustomers/{uid}` | natural | `internal/billing/repo_firestore.go:36`, `internal/billing/repo_webhook.go:24` | `webhookReceipts` array | billing → subscription state | none |
| `billingCustomerOwners/{hash}` | hash | `internal/billing/repo_firestore.go:43` | Small | billing → webhook | none |

### Under `users/{uid}`

| Path | ID | Schema | Key fields and growth risk | Writer → reader | TTL |
|---|---|---|---|---|---|
| `notifications/{nid}` | natural | `internal/notifications/repo_firestore.go:112` | `actorIds` capped at 50 | notifications → activity tab, badge | 90 days |
| `devices/{id}`, root `deviceTokens/{hash}` | natural, hash | `internal/notifications/repo_firestore.go:129` | Capped per user | notifications → push | none |
| `settings/notifications` | fixed | `internal/notifications/repo_prefs.go:27` | Small. **Queried as a collection group with no index** (P0-1) | notifications → push, digest | none |
| `bookmarks/{postId}` | natural | `internal/engagement/repo_bookmarks.go:38` | Capped at 1,000 per user | engagement → bookmarks | none |
| `impressions/{post}_{day}` | natural | `internal/engagement/repo_impressions.go:47` | **One document per viewer, post and day** (P1-4) | engagement → dedupe | 48 h |
| `dailyStats/{day}_{0..3}` | natural | `internal/identity/daily_stats.go:148` | 4 shards a day | posts, engagement, graph → creator insights | 400 days |
| `scheduled/{id}` | hash | `internal/posts/repo_scheduled.go:109` | Draft exempt | posts → scheduler | 7 days after finishing |
| `exploreHidden/{postId}` | natural | `internal/search/explore_hidden.go:62` | Small | search → Explore | 90 days |
| `dmInbox/{conv}`, `dmRequests/{conv}` | hash | `internal/messaging/model.go:352` | Preview empty when encrypted | messaging → inbox | none |
| `dmWelcomes`, `groupWelcomes` | hash | `internal/messaging/model.go:207`, `internal/messaging/groups_mls.go:82` | Opaque MLS bytes | messaging → device sync | 30 days |
| `messageArchives/{id}` | see code | `internal/messaging/archives.go:64` | `welcome` and `header` **blobs are indexed** (P2-1) | messaging → history transfer | 7 days |
| `keyDevices/{id}` | natural | `internal/keys/repo_firestore.go:46` | At most 5 per user | keys → claims | none |
| `keyDevices/{id}/keyPackages/{hash}` | hash | `internal/keys/repo_firestore.go:106` | Pool capped, blob exempt | keys → claims | none |
| `keyDeviceRemovals/{id}` | natural | `internal/keys/repo_firestore.go:76` | Small | keys → register | 90 days |
| `beaconMemberships/{id}` | natural | `internal/beacons/repo_firestore.go:98` | Small | beacons → My plans | yes |
| `locationArea/current`, `locationConsents/{id}` | fixed, snowflake | `internal/location/repo_firestore.go:54`, `internal/location/repo_firestore.go:71` | Append-only consent log | location → Nearby | none |
| `engagement/streaks` | fixed | `internal/engagement/streaks.go:30` | Small | engagement → streaks | none |

### Content and engagement

| Path | ID | Schema | Key fields and growth risk | Writer → reader | TTL |
|---|---|---|---|---|---|
| `posts/{id}` | snowflake | `internal/posts/repo_firestore.go:115` | Bounded. **At least 12 index entries per post that no query uses** (P2-1) | posts, engagement → all feeds | none |
| `posts/{id}/viewShards/{0..9}` | sequential | `internal/posts/repo_views.go:40` | 10 shards | engagement → rollup | none |
| `posts/{id}/modLog/{id}` | auto | `internal/moderation/challenges.go:88` | Unbounded, low rate | moderation → post history | none |
| `viewDirty/{window}_{post}` | natural, time-prefixed | `internal/posts/repo_views.go:138` | Deleted by the rollup | posts → rollup | none |
| `viewRollup/state` | fixed | `internal/posts/repo_view_rollup.go:83` | Small | posts → rollup | none |
| `postRemovals/{postId}` | natural | `internal/posts/removals_firestore.go:27` | Small | posts → feed `removed_ids` | 32 days |
| `postCounterReleases/{post}_{kind}` | natural | `internal/posts/counter_release.go:58` | Small | posts → delete job | none |
| `likes`, `reposts`, `postShares` | natural | `internal/engagement/repo_firestore.go:93`, `internal/engagement/repo_firestore.go:99`, `internal/engagement/repo_shares.go:31` | One per user and post | engagement → clean-up, recount | none |
| `pollVotes/{post}_{uid}` | natural | `internal/engagement/repo_polls.go:37` | Small | engagement → polls | 30 days after close |
| `userLikes/{uid}` | natural | `internal/engagement/repo_firestore.go:106` | 1,000 likes, 500 reposts, 1,000 bookmarks; trimmed, exempt | engagement → viewer state, cached | none |
| `articles/{id}` | see code | `internal/articles/repo.go:20` | `body` exempt | articles → drafts, article page | none |
| `media/{id}` | snowflake | `internal/media/repo_firestore.go:39` | Hash and path fields indexed (P2-1) | media → posts, sweep | yes |
| `stories/{id}`, `storyNodes/{id}` | see code | `internal/stories/rules.go:36`, `internal/stories/rules.go:69` | Bounded node count per story | stories → post context | none |
| `storyNodeVotes/{node}_{uid}`, `storyVoters/{uid}` | natural | `internal/stories/rules.go:111`, `internal/stories/rules.go:142` | Small | stories → scoring | none |
| `storyVoteClaims/{kind}_{hash}` | hash | `internal/stories/rules.go:154` | `userIds` array | stories → anti-abuse | 90 days |
| `trends/current`, `trends/hidden` | fixed | `internal/search/trends_store.go:44`, `internal/search/trends_store.go:141` | Items exempt | search → trends | none |

### Lists, communities, beacons and messaging

| Path | ID | Schema | Key fields and growth risk | Writer → reader | TTL |
|---|---|---|---|---|---|
| `lists/{id}` | snowflake | `internal/lists/repo_firestore.go:35` | `memberIds` capped (default 150). **`followerCount` hot** (P2-5) | lists → list feeds, discovery | none |
| `listFollows/{list}_{uid}` | natural | `internal/lists/repo_follows.go:39` | Small | lists → followed lists | none |
| `communities/{id}` | snowflake | `internal/communities/repo_firestore.go:58` | Embeds a 100-entry `modlog` and 50 `recentRemovals`, **both indexed** (P2-1). `memberCount` hot (P2-5) | communities → directory, community page | none |
| `communities/{id}/communityMembers/{uid}` | natural | `internal/communities/repo_firestore.go:94` | One per member | communities → member lists | none |
| `communityMemberships/{uid}` | natural | `internal/communities/repo_firestore.go:114` | 5 arrays, joined capped at 50, indexed | communities → role checks | none |
| `beacons/{id}` | snowflake | `internal/beacons/repo_firestore.go:39` | Bounded | beacons → plans, Nearby | 30 days after start |
| `beacons/{id}/beaconParticipants/{uid}` | natural | `internal/beacons/repo_participation.go:27` | Bounded by spots and requests | beacons → participant list | yes |
| `conversations/{hash}` | hash | `internal/messaging/model.go:148` | Not written per message, by design | messaging → threads | none |
| `conversations/{id}/messages/{hash}` | hash | `internal/messaging/model.go:253` | **Grows without limit.** Ciphertext exempt, blanked by a sweep | messaging → threads | none, by design |
| `conversations/{id}/commits/{gen_epoch}` | sequential | `internal/messaging/model.go:194` | Opaque bytes | messaging → sync | 30 days |
| `groups/{gid}` | hash | `internal/messaging/groups_model.go:77` | Members (32, or 64 with a flag), unread map, devices map. **Hot document** (P1-3) | messaging → group list and chat | none |
| `groups/{gid}/groupMessages/{hash}` | hash | `internal/messaging/groups_model.go:115` | **Grows without limit** | messaging → group chat | none, by design |
| `groups/{gid}/groupCommits`, `groupWelcomeData` | sequential | `internal/messaging/groups_mls.go:59`, `internal/messaging/groups_mls.go:72` | Opaque bytes | messaging → sync | 30 days |

### Moderation, rankings and platform

| Path | ID | Schema | Key fields and growth risk | Writer → reader | TTL |
|---|---|---|---|---|---|
| `reports/{hash}` | hash | `internal/moderation/repo_firestore.go:172` | Evidence exempt | moderation → case queue | 90 days after resolution |
| `reports/{id}/evidence/message` | fixed | `internal/moderation/repo_firestore.go:291` | Text the reporter submitted | moderation → case detail | yes |
| `moderationCases/{id}` | natural | `internal/moderation/case_firestore.go:38` | Bounded | moderation → staff queue | 90 days after resolution |
| `moderationAudit/{id}` | auto | `internal/moderation/audit.go:87` | Append-only, kept on purpose | moderation → staff | none |
| `enforcements/{id}` | see code | `internal/moderation/enforcement_firestore.go:42` | Small | moderation → appeals | 365 days after ending |
| `accountRestrictions/{uid}`, `staffRoles/{uid}` | natural | `internal/moderation/enforcement_firestore.go:89`, `internal/moderation/staff_firestore.go:36` | Small | moderation → every call, cached | none |
| `reporterStats/{uid}` | natural | `internal/moderation/integrity.go:36` | Small | moderation → report weight | none |
| `challenges/{id}`, `challenges/{id}/votes/{uid}`, `reviewers/{uid}` | see code, natural | `internal/moderation/challenges.go:69`, `internal/moderation/challenges_firestore.go:27`, `internal/moderation/challenges_firestore.go:20` | No retention policy | moderation → peer review | none |
| `rankingsProfiles/{uid}` | natural | `internal/rankings/model.go:99` | Small | rankings → rollup | none |
| `rankingsDaily/{uid}_{day}` | natural | `internal/rankings/model.go:151` | **30 days re-read every night** (P2-4) | rankings → rollup | yes |
| `rankingsEvents/{key}` | natural | `internal/rankings/repo_firestore.go:251` | Small | rankings → anti-gaming | yes |
| `rankingsSnapshots`, `rankingsUserRanks` | natural, 2 slots | `internal/rankings/model.go:179`, `internal/rankings/model.go:212` | Entries exempt | rankings → leaderboards | ranks only |
| `rankingsMeta/{name}` | fixed | `internal/rankings/model.go:199` | Small | rankings → rollup | none |
| `idempotency/{hash}` | hash | `pkg/platform/idempotency/idempotency.go:34` | 3 fields indexed for no reason (P2-1) | shared → retries | 24 h |
| `outbox/{kind}:{key}` | natural | `pkg/platform/outbox/outbox.go:157` | Payload up to 8 KB, **indexed** (P2-1) | shared → sweep | 30 days |
| `sharedDailyCaps/{cap}_{day}_{hash}` | hash | `pkg/platform/ratelimit/shared.go:142` | Counter | shared → abuse caps | 48 h |
| `waitlist/{hash}` | hash | `internal/waitlist/waitlist.go:138` | Small | waitlist → operator | none |
| `admin/vision-{month}` | natural | `internal/media/repo_firestore.go:226` | Counter | media → spend cap | none |

**Local stores (Flutter).** Two Drift (SQLite) databases: a cache at `app/lib/core/storage/app_database.dart:15`, and the message vault at `app/lib/core/vault/db/vault_database.dart:28`. The vault already has purpose-built indexes for the queries it runs (`app/lib/core/vault/db/vault_database.dart:180`). No action needed.

## 1.3 Index and rules cross-check

### Composite indexes (52)

Line numbers are in `firebase/firestore.indexes.json`. Every index has a matching query, so **there are no true orphans**.

| Line | Index | Used by |
|---:|---|---|
| 4 | groupMessages (senderId, createdAt↓) | `internal/messaging/groups_export.go:157` |
| 12 | listFollows (uid, createdAt↓) | `internal/lists/repo_follows.go:222` |
| 20 | lists (isPrivate, followerCount↓, name) | `internal/lists/repo_follows.go:249` |
| 29 | lists (isPrivate, nameLower) | `internal/lists/repo_search.go:25` |
| 37 | communities (status, nameLower) | `internal/communities/repo_search.go:25` |
| 45, 54 | communities (category, memberCount↓ / createdAt↓) | `internal/communities/repo_directory.go:34` |
| 63 | posts (authorId, hasArticle, createdAt↓) | `internal/posts/article_query.go:9` |
| 72 | articles (authorId, published) | `internal/articles/repo.go:96`. **Redundant** (P3-1) |
| 80 | articles (authorId, published, updatedAt↓) | `internal/articles/repo.go:143` |
| 90 | posts (authorId, isReply, createdAt↓) | `internal/posts/repo_firestore.go:502` (Home, Posts tab) |
| 99 | posts (authorId, viewCount↓) | `internal/posts/repo_top_posts.go:42` |
| 107 | posts (authorId, createdAt↓) | `internal/posts/repo_firestore.go:510`, `internal/posts/purge.go:46` |
| 115 | posts (conversationId, createdAt) | `internal/posts/repo_thread.go:47` |
| 123 | posts (conversationId, isAuthorThread, threadIndex) | `internal/posts/repo_thread.go:63` |
| 132, 144 | posts (conversationId, isReply, isAuthorThread, topReplyId, likeCount↓ / createdAt↓) | `internal/posts/repo_thread.go:79` |
| 155 | posts (conversationId, topReplyId, createdAt) | `internal/posts/repo_thread.go:108` |
| 164 | posts (hashtags, createdAt↓) | `internal/posts/repo_firestore.go:566` |
| 172 | posts (hasMedia, createdAt↓) | `internal/posts/repo_firestore.go:573` |
| 180 | posts (authorId, hasMedia, createdAt↓) | `internal/posts/repo_firestore.go:552` |
| 189 | posts (authorId, kind, createdAt↓) | `internal/posts/repo_firestore.go:558` |
| 198 | postRemovals (authorId, createdAt↓) | `internal/posts/removals_firestore.go:64` |
| 206, 214 | follows (followeeId / followerId, createdAt↓) | `internal/graph/repo_edges.go:63`, `internal/graph/repo_suggestions.go:27` |
| 222 | followRequests (followeeId, createdAt↓) | `internal/graph/repo_edges.go:63`, `internal/graph/repo_privacy_public.go:89` |
| 230 | users (status, deletionJob.progressAt) | `internal/identity/repo_lifecycle_firestore.go:465` |
| 238 | exports (status, createdAt) | `internal/identity/repo_lifecycle_firestore.go:506` |
| 246, 254 | reports (status, [reason,] createdAt) | `internal/moderation/repo_firestore.go:487`, `internal/moderation/repo_firestore.go:503` |
| 263, 273, 284, 295 | moderationCases (state, [targetType, severity,] priority↓, firstReportedAt, name) | `internal/moderation/case_firestore.go:187` |
| 307 | reports (caseId, createdAt↓) | `internal/moderation/case_firestore.go:255` |
| 315 | reviewers (active, reliabilityWeight↓) | `internal/moderation/challenges_firestore.go:51` |
| 323, 331 | enforcements (uid, createdAt↓), (appealState, appealedAt) | `internal/moderation/enforcement_firestore.go:252`, `internal/moderation/enforcement_firestore.go:319` |
| 340 | moderationAudit (targetKey, at↓) | `internal/moderation/audit.go:218` |
| 348 | scheduled, collection group (status, publishAt) | `internal/posts/repo_scheduled.go:625` |
| 356 | scheduled (status, publishAt) | `internal/posts/repo_scheduled.go:417`, `internal/posts/repo_scheduled.go:461` |
| 364, 373 | beacons (communityId, [activity,] status, startAt) | `internal/beacons/repo_read.go:56` |
| 383 | beacons (organiserId, status, endAt) | `internal/beacons/repo_firestore.go:223`, `internal/beacons/repo_read.go:168` |
| 392, 402 | beacons (communityId, nearAreaIds / cityId, status, startAt) | `internal/beacons/repo_read.go:96` |
| 412, 420 | beaconParticipants (state, respondedAt / requestedAt) | `internal/beacons/repo_participation_read.go:181` |
| 428, 436 | beaconMemberships (role, endAt↑ / endAt↓) | `internal/beacons/repo_participation_read.go:78` |
| 444 | messages (mlsKey, createdAt) | `internal/messaging/repo_mls.go:328` |
| 452 | groups (members, updatedAt↓) | `internal/messaging/groups_repo.go:123` |

### Missing indexes

| Query | What it needs | Result on a real project |
|---|---|---|
| `internal/notifications/digest.go:35`: collection group `settings`, `digestMode ==` | A collection-group single-field index | Fails (P0-1) |
| `internal/moderation/integrity.go:204`: `state ==`, order by `priority` descending | An index ending in `priority↓, __name__↓` | Fails (P0-2) |

Queries with only equality filters, ordered by document id at most, are served by merging automatic indexes. Those were checked and are fine, for example `internal/posts/community_hidden.go:47` and `internal/moderation/challenges_firestore.go:87`.

**Why tests miss this.** The emulator enforces no indexes. The guard test says so itself: it "does NOT check that every composite query has an index at all" (`internal/firestoreindexes/id_order_test.go:11`). I ran both failing queries on the emulator and both succeeded.

### Single-field overrides (105)

- 6 overrides turn on a collection-group index, and each has a query: `notifications.actorIds` (`internal/notifications/purge.go:109`), `exploreHidden.authorId` (`internal/search/purge_hidden.go:83`), `messages.ctExpireAt`, `messages.disappearDue` and `groupMessages.ctExpireAt` (`internal/messaging/retention.go:90`), and `beaconParticipants.state` (`internal/beacons/repo_moderation.go:176`).
- The other 99 are plain exemptions. None of them blocks a query I found.
- TTL fields are exempted in Terraform (`infra/terraform/modules/firestore/main.tf:33`), so none is missing there.
- What is missing is listed in P2-1.

---

# Phase 2: Query, performance and cost audit

| Criterion | Result |
|---|---|
| N+1 and round trips | No unbounded N+1 on a request path. Four bounded sequential loops: P2-6, P2-7, P3-2, P3-3 |
| `Offset()` | None in the backend |
| Unbounded queries | None on a request path. One operator tool reads all of `waitlist` (`internal/waitlist/firestore.go:59`) |
| Re-reading rows while paging | Top-sorted replies re-read earlier pages (P2-2) |
| Filtering in memory | Latest-posts feed fetches replies and drops them (P1-5) |
| Projection | Used where it matters: `internal/posts/repo_firestore.go:588`, `internal/messaging/groups_export.go:157`. In Firestore, `Select()` saves bandwidth but **not** billed reads |
| Hot documents | `users.followersCount` (P1-2), `groups/{gid}` (P1-3), `communities.memberCount` and `lists.followerCount` (P2-5) |
| Hotspotting ids | Snowflake ids and `createdAt` both rise with time. This matters above roughly 500 post writes a second. Not a concern at this stage (P3-5) |
| Oversized transactions | Bounded. The largest pages stay below 500 writes |
| Index fan-out | P2-1 |
| Realtime listeners | None. The app polls instead (below) |

### Client polling replaces listeners

The realtime socket is off by default (`internal/apiserver/internal_routes_wiring.go:120`), so polling drives read cost.

| Surface | Cadence | Server cost per poll |
|---|---|---|
| **Open post thread** | 8 s, then 20 s, then 60 s, stops after 5 quiet minutes (`app/lib/features/posts/data/live_thread_poller.dart:18`) | **Up to 10 reads, or 35 on an author thread. Not cached** (P1-1) |
| Open chat, no push | 4 s rising to 60 s (`app/lib/features/messages/data/timer_thread_poller.dart:16`) | Usually 1 read, a since-query |
| Open chat, with push | 30 to 45 s (`app/lib/features/messages/data/timer_thread_poller.dart:24`) | Usually 1 read |
| Home | 60 s, backing off to 8 min (`app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:20`) | 1 read per uncached block of 30 followed accounts |
| Counters on visible posts | 20 to 30 s (`app/lib/features/timeline/presentation/bloc/timeline_cubit.dart:35`) | Mostly served from the 60 s post cache |

## Query Explain verification plan

I wrote a small read-only Go program that runs the ten queries below under Query Explain. It is delivered next to this report as `explain_queries.go` and is **not** in the repository. It compiles against the repo's own SDK version (v1.30.0), and all ten queries were accepted by the emulator. The emulator returns no Explain metrics, so **use a staging project**.

| # | Query | Source | Healthy result |
|---:|---|---|---|
| 1 | Home, one block of 30 authors | `internal/posts/repo_firestore.go:502` | index (authorId, isReply, createdAt↓); reads ≤ limit |
| 2 | Thread, top replies | `internal/posts/repo_thread.go:79` | the 6-field index; reads = rows returned |
| 3 | Thread, oldest first | `internal/posts/repo_thread.go:47` | index (conversationId, createdAt) |
| 4 | Latest posts feed | `internal/posts/repo_firestore.go:583` | `createdAt` index; 50 reads |
| 5 | Community feed | `internal/posts/repo_community.go:15` | single-field `communityId` |
| 6 | Digest sweep | `internal/notifications/digest.go:35` | **Expect FAILED_PRECONDITION today** |
| 7 | Open report clusters | `internal/moderation/integrity.go:204` | **Expect FAILED_PRECONDITION today** |
| 8 | Group list | `internal/messaging/groups_repo.go:123` | index (members, updatedAt↓) |
| 9 | Mutual followers, one block | `internal/graph/repo_edges.go:168` | entries scanned should not grow with the target's follower count |
| 10 | Rankings 30-day scan | `internal/rankings/repo_firestore.go:550` | shows the real size behind P2-4 |

Run it from an empty folder. The first command only plans; the second also executes the queries and is billed as normal reads:

```bash
go mod init explaincheck && go get cloud.google.com/go/firestore@v1.30.0 && go mod tidy
```

```bash
go run . -project YOUR_STAGING_PROJECT -uid SOME_UID -uids UID1,UID2 -conv SOME_POST_ID -cid SOME_COMMUNITY_ID
```

```bash
go run . -analyze -project YOUR_STAGING_PROJECT -uid SOME_UID -uids UID1,UID2 -conv SOME_POST_ID -cid SOME_COMMUNITY_ID
```

The output gives `indexes_used`, `resultsReturned`, `readOperations`, and a `debug` object that contains `index_entries_scanned`.

The same check without Go, shown for query 7:

```bash
curl -s -X POST "https://firestore.googleapis.com/v1/projects/YOUR_STAGING_PROJECT/databases/(default)/documents:runQuery" \
  -H "Authorization: Bearer $(gcloud auth print-access-token)" -H "Content-Type: application/json" \
  -d '{"explainOptions":{"analyze":true},"structuredQuery":{"from":[{"collectionId":"moderationCases"}],"where":{"fieldFilter":{"field":{"fieldPath":"state"},"op":"EQUAL","value":{"stringValue":"PENDING"}}},"orderBy":[{"field":{"fieldPath":"priority"},"direction":"DESCENDING"}],"limit":20}}'
```

---

# Phase 3: Prioritized roadmap

| Priority | Module / query | `file:line` | Bottleneck and root cause | Estimated impact | Proposed fix | Migration risk |
|---|---|---|---|---|---|---|
| **P0-1** | Digest sweep | `internal/notifications/digest.go:35` | Collection-group query with no collection-group index. The error is then dropped by `internal/apiserver/poll_vote_sweep.go:67` | Sweep never works once `ethical_engagement` is on, with nothing in the logs | Add one field override; join step errors | Safe |
| **P0-2** | `opsctl reports clusters` | `internal/moderation/integrity.go:202` | No matching index, and the loop turns any error into an empty list | **Staff are told "no open report clusters" when there may be some** | Reuse an existing index; return the error | Safe, no new index |
| **P1-1** | Post thread | `internal/posts/service_thread.go:264` | Every viewer re-runs the same query on every poll; no shared cache | Up to 150 reads per viewer per 5 quiet minutes. With 100 viewers, about 98% fewer | Share the first page for 5 s per instance | Safe |
| **P1-2** | Follow | `internal/graph/repo_firestore.go:388` | Transaction reads and then increments the same `users/{uid}`, so simultaneous follows of one account conflict | Retries, then failed follows, during a surge on one account | Shard the counter for popular accounts, using `shardcount` | Dual-path, no backfill |
| **P1-3** | Group chat | `internal/messaging/groups_service.go:664` | Every message and every read receipt rewrites one document | 60 readers means about 60 writes to one document | Move read position to a per-user document | Dual-write |
| **P1-4** | Post views | `internal/engagement/repo_impressions.go:65` | One dedupe document per view, and 10 shards read per post per rollup | Up to 3 writes per view: the free 20,000 daily writes run out near 7,000 views | One dedupe document per viewer per day; read only shards that exist | Dual-read for 48 h |
| **P1-5** | Latest posts feed | `internal/search/service_posts_feed.go:39` | 50 reads per open, not shared, and replies are fetched only to be dropped | 1,000 opens = 50,000 reads, the whole free daily quota | Cache page one for 60 s; filter replies in the query | Safe |
| **P1-6** | TTL policies | `infra/terraform/modules/firestore/variables.tf:71` | 14 policies are commented "Edited only, not applied" | If still not applied, those collections grow forever | Check, then apply | Safe |
| P2-1 | Index exemptions | `internal/posts/repo_firestore.go:143` | Never-queried fields still indexed | Less storage and lower write latency. **Does not reduce billed operations** | Add field overrides, listed below | Safe |
| P2-2 | Top replies paging | `internal/posts/service_thread.go:268` | Each page re-reads all earlier pages, on purpose, for stable order | 150 reads for 50 replies instead of 50 | Serve from the P1-1 cache, widened to 60 rows | Safe |
| P2-3 | Direct message send | `internal/messaging/repo_firestore.go:311` | Reads the recipient's whole `graph` document in the transaction, up to about 566 KB | Slower sends to heavily connected accounts | Split block and mute arrays into their own document | Dual-write |
| P2-4 | Rankings rollup | `internal/rankings/repo_firestore.go:539` | Re-reads 30 days of scores every night | Up to 30 reads per creator per night; 1,000 creators = 30,000 | Keep a rolling 30-day total per creator, read only changed days | Dual-write |
| P2-5 | Community and list counters | `internal/communities/repo_membership.go:25`, `internal/lists/repo_follows.go:154` | One counter on one document. The list version has the same read-then-write conflict as P1-2 | Contention during a launch or a viral list | Reuse the P1-2 sharded counter | Dual-path |
| P2-6 | Mutual followers | `internal/graph/mutuals.go:99` | Up to 10 queries, one after another | Up to 10 round trips of latency; reads unchanged | Run in parallel, 5 at a time | Safe |
| P2-7 | Add people to a group | `internal/messaging/groups_service.go:147` | Loads each person's graph one at a time, up to 63 | Up to 63 round trips | Preload with the existing batched `Snapshots` | Safe |
| P2-8 | Index guard | `internal/firestoreindexes/id_order_test.go:11`, `scripts/promotion/wait-firestore-indexes.sh:11` | No test compares queries with indexes, and promotion waits only for composite indexes, not field overrides | Lets another P0 through | Add a query-shape test; wait for overrides too | Safe |
| P2-9 | `riskSignals` | `internal/identity/risk.go:129` | Code promises a 7-day TTL that Terraform does not define | Nothing today: no caller. Would grow forever, holding user ids | Add the TTL before `account_risk` is used | Safe |
| P3-1 | `articles` index | `firebase/firestore.indexes.json:72` | Automatic indexes can already serve this query | Small storage saving | Remove after checking with Explain | Safe |
| P3-2 | Beacon previews | `internal/beacons/service.go:266` | Community role checked one at a time | Small, cached | Batch the lookups | Safe |
| P3-3 | Co-participants | `internal/beacons/coparticipants.go:62` | One query per past plan | Small | Run in parallel | Safe |
| P3-4 | Create post | `internal/posts/repo_create.go:227` | Idempotency and quota read in separate round trips | One round trip per post | One `tx.GetAll` | Safe |
| P3-5 | Snowflake ids | `internal/posts/repo_create.go:312` | Ids rise with time | None below about 500 writes a second | Leave as is; feeds rely on the order | None |

## P0 details

### P0-1: Digest sweep

**Current.** The query at `internal/notifications/digest.go:35`:

```go
r.client.CollectionGroup("settings").Where("digestMode", "==", string(mode)).Limit(limit)
```

Firestore creates single-field indexes automatically for collections, not for collection groups. The failure is invisible because `stepChain` keeps only the last step's error, and its caller then discards that too (`internal/apiserver/daily_maintenance.go`).

**Proposed.**

```diff
 // firebase/firestore.indexes.json, fieldOverrides
+{ "collectionGroup": "settings", "fieldPath": "digestMode",
+  "indexes": [{ "order": "ASCENDING", "queryScope": "COLLECTION_GROUP" }] }
```

```diff
 // internal/apiserver/poll_vote_sweep.go
 for _, s := range c {
-    err = s.Refresh(ctx)
+    err = errors.Join(err, s.Refresh(ctx))
 }
```

The joined error must also be logged by the caller, or it is still lost.

**Also worth knowing.** The sweep only counts subscribers and logs the totals. It sends no digest, and it stops at 200 people with no cursor. Building delivery is separate work.

**Index impact.** One field override added. The hash in `firebase/field-overrides.ack` must be updated in the same PR.

**Rollout.** Deploy the index, confirm it is ready with `gcloud firestore indexes fields describe digestMode --collection-group=settings`, then turn the flag on. The promotion script will not wait for this one (P2-8).

### P0-2: Open report clusters

**Current.** `internal/moderation/integrity.go:204` orders only by `priority`, which matches no index. Then:

```go
if err != nil {
    if err.Error() == "no more items in iterator" { break }
    break            // every other error also ends the loop
}
...
return out, nil      // the failure becomes an empty list
```

`cmd/opsctl/moderation.go` then prints "no open report clusters". No test covers this function.

**Proposed.** Match the order of the index that already exists at `firebase/firestore.indexes.json:263`, and return real errors:

```diff
-    OrderBy("priority", firestore.Desc).
+    OrderBy("priority", firestore.Desc).OrderBy("firstReportedAt", firestore.Asc).
+    OrderBy(firestore.DocumentID, firestore.Asc).
```

```diff
-if err != nil {
-    if err.Error() == "no more items in iterator" { break }
-    break
-}
+if errors.Is(err, iterator.Done) { break }
+if err != nil { return nil, fmt.Errorf("moderation: list open clusters: %w", err) }
```

**Index impact.** None. Ties now sort oldest first, which matches the main case queue.

**Rollout.** Ship the code. Until then, use the normal case queue rather than `opsctl reports clusters`.

## P1 details

### P1-1: Share the first page of a thread

**Current.** `GetThread` calls the repository on every request. Posts, graph and profiles are cached; the reply query is not. Community feeds and Explore already share their first page this way (`internal/timeline/service_community.go:36`, `internal/search/service_explore_feed.go:77`).

**Proposed.** Cache the unfiltered rows, then apply the existing per-viewer filters exactly as now:

```go
type threadKey struct{ root string; sort postsv1.ReplySort }
type threadPage struct{ replies, authorThread []*Post }

// First page only. The rows are viewer-independent; blocks, mutes, protected
// accounts and moderation are still applied per viewer after this call.
page, err := s.threadPages.Load(ctx, threadKey{root, in.Sort}, func(ctx context.Context) (threadPage, error) {
    return s.readThreadFirstPage(ctx, root, in.Sort)
})
```

Use a 5-second lifetime, one shared load at a time, and a small limit of about 200 threads, because a cached thread can hold 35 posts. Drop the entry when this instance creates, deletes or hides a reply. The cache must key on the page size, or always load the maximum and trim.

**Effect.** 100 viewers in the 8-second phase run about 12 queries a second today, and at most one per 5 s per instance after. New replies written on another instance appear up to 5 s later.

**Index impact.** None. **Rollout.** Code only. Watch the read count on `GetThread` before and after.

### P1-2: Follower count on popular accounts

**Current.** One transaction reads the target's profile (`internal/graph/repo_firestore.go:388`) and increments a field on it (`internal/graph/repo_firestore.go:484`). The database runs in optimistic mode (`infra/terraform/modules/firestore/main.tf:13`), so each commit invalidates every other follow of that account still in flight. The code already anticipates this: its contention warning is "the measurement that decides whether to shard the counter" (`internal/graph/repo_firestore.go:604`).

**Proposed.** The pattern hot posts already use, with the existing `pkg/platform/shardcount` package:

```diff
-r.counters.AddFollowersCount(b, targetUID, 1)
+// target was just read in this transaction, so its count is known.
+r.counters.StageFollowersCount(b, targetUID, 1, target.FollowersCount)
+// below the threshold: increment users/{uid}, as today
+// at or above it: increment users/{uid}/followerShards/{0..9} and mark for rollup
```

The profile read stays. It is needed to see a switch to private, and it stops conflicting once follows no longer write that document.

**Index impact.** Exempt the shard counter field. No composite index.

**Rollout.**
1. Ship the rollup that folds shards into `followersCount`, with nothing writing shards yet.
2. Ship the sharded write behind a threshold set to 0, meaning off.
3. Turn it on in dev, and run `loadtest/scenarios/creator_hot.js` with a high follow rate.
4. Turn it on in production. To roll back, set the threshold to 0 and let the rollup drain.

Unfollow, block and account deletion change this counter too and need the same path. **Check first** whether the `graph_txn_contention` warning has ever fired; if it has not, this can wait.

### P1-3: Group chat document

**Current.** Sending rewrites the whole group document and raises one unread number per member (`internal/messaging/groups_service.go:562`). Marking as read rewrites it again (`internal/messaging/groups_service.go:677`). Each `updatedAt` change also rewrites one index entry per member, up to 64. The team's own notes describe this and ask for a load test (`docs/audits/messages-larger-groups-2026-12-22.md`).

**Proposed.** Store a message number on the group and each person's position in their own document:

```text
groups/{gid}.seq                       +1 per message, replaces the unread map
users/{uid}/groupReads/state.pos.{gid}   last number read, written only by that user
unread = seq - pos
```

Read receipts stop touching the group. Listing groups costs one extra read in total, not one per group. This uses message counts only and touches no encrypted content.

**Index impact.** Exempt `groupReads.pos`. No composite index.

**Rollout.**
1. Write both the unread map and the new fields; keep reading the map.
2. When a user first opens a group, set their position from the current map.
3. Read from the new fields; keep writing the map for one release so a rollback is safe.
4. Stop writing the map.

The member's position must be removed when they leave, and the new document added to account deletion and export.

### P1-4: Post views

Only applies once `post_views` is on.

**Current.** Each new view writes a dedupe document, a shard increment and usually a marker, and later costs a TTL delete. The rollup then reads all 10 shards of every viewed post (`internal/posts/repo_view_rollup.go:159`), even when a post had one view.

**Proposed, two independent parts.**

```diff
 // Part A: one dedupe document per viewer per day
-users/{uid}/impressions/{postId}_{day}      one read and one write per post
+users/{uid}/impressions/{day}               one read and one write per batch of up to 50
+  posts: [ids], index-exempt, continued in {day}_1 above 2,000 ids
```

```diff
 // Part B: read only shards that exist
-viewShards.Read(ctx, r.client, refs, viewShardField)          // 10 reads per post, always
+post.Collection("viewShards").Limit(10).Documents(ctx)        // 1 to 10 reads, run 10 at a time
```

**Effect.** For a batch of 50 new views, part A takes reads from 50 to 1 and writes from as many as 150 to about 101. Part B takes a one-view post from 10 reads to 1.

**Index impact.** Add an exemption for `impressions.posts`. The existing `impressions` TTL policy still applies.

**Rollout.** For the first 48 hours check both the old and new documents, so nobody is counted twice. After that the TTL has removed the old ones and the old check can go. If the flag has never been on, skip this step.

### P1-5: Latest posts feed

Only applies once `trending_posts` is on.

**Current.** Each call reads 50 full posts (`internal/search/service_explore.go:51`), then drops replies and reposts in memory (`internal/search/service_posts_feed.go:27`). The query avoids a filter only because the index does not exist (`internal/posts/repo_firestore.go:580`).

**Proposed.** Reuse `windowCache` for page one with a 60 s lifetime, and filter in the query:

```diff
-return r.run(ctx, r.client.Collection(postsCollection).Query, w, limit)
+return r.run(ctx, r.client.Collection(postsCollection).Where("isReply", "==", false), w, limit)
```

**Index impact.** Add one composite index:

```json
{ "collectionGroup": "posts", "queryScope": "COLLECTION",
  "fields": [ { "fieldPath": "isReply", "order": "ASCENDING" },
              { "fieldPath": "createdAt", "order": "DESCENDING" } ] }
```

**Rollout.** Ship the cache first; it gives most of the saving and needs no index. Then deploy the index, wait until it is ready, and ship the filter. `isReply` is always stored (`internal/posts/repo_firestore.go:130`), so no backfill is needed.

### P1-6: Check that TTL policies are live

**Current.** 14 policies carry the comment "Edited only, not applied", including `outbox`, `impressions`, `beacons`, `pollVotes` and `sharedDailyCaps`. The comments may simply be out of date. Terraform guards exist for three groups of them (`infra/terraform/envs/prod/main.tf:836`), but not for these five.

**Check.**

```bash
gcloud firestore fields ttls list --project=YOUR_PROJECT
```

Compare the result with the 32 collections in `infra/terraform/modules/firestore/variables.tf`. If any is missing, apply Terraform. A new policy also deletes documents that have already expired, and each delete is billed, so apply during a quiet period.

**Index impact.** Terraform also exempts each `expireAt` from indexing.

## P2-1: Index exemptions to add

These fields have no query anywhere in the backend. Removing an exemption later means rebuilding the index, so treat the list as reviewed but reversible. Composite indexes that include these fields keep working.

| Collection | Fields to exempt | Evidence |
|---|---|---|
| `posts` | `likeCount`, `repostCount`, `replyCount`, `quoteCount`, `shareCount`, `viewCount`, `visibility`, `snapshotVersion`, `article`, `beacon`, `community` | `internal/posts/repo_firestore.go:115` |
| `users` | `followersCount`, `followingCount`, `postsCount`, `notificationsSeenAt`, `updatedAt`, `snapshotVersion`, `socialLinks`, `homeTabs`, `authBaseline` | `internal/identity/repo_firestore.go:56` |
| `communities` | `modlog`, `recentRemovals`, `rules`, `description`, `moderatorIds`, `pinnedPostIds` | `internal/communities/repo_firestore.go:58` |
| `communityMemberships` | `joined`, `owned`, `banned`, `modlogged`, `requested` | `internal/communities/repo_firestore.go:114` |
| `groups` | `rejoin`, `mutedUntil`, `muted`, `admins`, `description`, `mlsGroupId` | `internal/messaging/groups_model.go:77` |
| `messageArchives` | `welcome`, `header` | `internal/messaging/archives.go:64` |
| `outbox` | `payload` | `pkg/platform/outbox/outbox.go:157` |
| `idempotency` | `uid`, `rpc`, `requestHash` | `pkg/platform/idempotency/idempotency.go:34` |
| `quotas` | `recentPostKeys` | `pkg/platform/quota/quota.go:87` |
| `media` | `partMd5s`, `fullMd5`, `thumbMd5`, `uploadPath`, `thumbUploadPath` | `internal/media/repo_firestore.go:39` |

Start with `posts`: likes, views and replies change those counters constantly. Do **not** exempt `communities.memberCount` or `createdAt`; the directory sorts by them.

## Paid infrastructure

None is needed for anything above. If the per-instance caches stop being effective because many instances are running, a shared cache such as Memorystore is a **post-MVP fallback** only. The zero-cost steps come first: P1-1, P1-5, and P2-4.

---

# Phase 4: Approval gate

Nothing will be changed until you choose. Suggested first PR: **P0-1, P0-2, P1-1, and the cache half of P1-5**. All of it is safe to deploy, with one index override and no data migration. P1-6 is a single command for you to run, and it does not need a PR.
