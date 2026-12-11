# Production roadmap

Living plan for taking Dzeroth to production grade on phone, tablet and desktop/web. Each task is ticked off here, with
its pull request, as it lands.

- **Status:** Phase 1 (audit) done 2026-12-10. The owner approved the plan on 2026-12-10, with one shell (Q1) and placeholders hidden (Q2). Work is now under way in P0 to P2 order.
- **Audited at:** `main` @ `8844f67`.
- **Method:** I read the code. I also ran the real app (Flutter web profile build + Go API + Firebase emulators, every
  feature flag on, two seeded accounts) and took screenshots of 18 screens at 390, 820, 1024 and 1440 px. Then I
  checked keyboard and history behaviour with Playwright. Screenshots are in the project files under
  `reviews/roadmap-shots/`.

---

## 1. Architecture map

| Layer | Where | Notes |
|---|---|---|
| Backend API | `backend/` (Go, Connect-RPC, Cloud Run) | Composition root `backend/cmd/api` + `pkg/apiserver/*_wiring.go`. Firestore, Pub/Sub, Storage. 71 feature flags (`flags.LoadSpec`). |
| Contracts | `proto/` → `backend/gen`, `app/lib/gen` | `make proto`. |
| Crypto | `crypto/` (Rust MLS), `app/rust`, `app/web/mls_worker.js` | E2EE DMs and groups. |
| Infra | `infra/terraform`, `.github/workflows`, `scripts/promotion` | dev/prod, flag ceilings in `scripts/promotion/flag-ceiling.json`. |
| App entry | `app/lib/main.dart` → `app/bootstrap.dart` → `app/app_widget.dart` | Hand-wired DI: repositories → `MultiRepositoryProvider` → global blocs. |
| Routing | `app/lib/core/router/` (go_router, 54 shell routes + 77 root routes) | `MainShell` (947 lines) picks the rail/bar, master panes and side column per location. Path URL strategy on web. |
| Responsive system | `core/widgets/layout/responsive_scaffold.dart`, `responsive_layout.dart`, `core/widgets/shell/*` | `ShellBand`: phone < 600, medium 600-839 (rail + 1 pane), expanded 840-1199 (rail + list/detail), desktop ≥ 1200 (extended rail + 600 px column + 350 px side column). `ShellGeometry` centres dialogs on the content. |
| State | `flutter_bloc` cubits per screen, global blocs in `app_widget.dart` | Repositories in `features/*/data`, `guardApiCall` + feature gates. |
| Local cache | drift (`core/storage/app_database.dart`, schema 17), in-memory fallback on web | `SessionEpoch` drops stale writes. |
| Tests | 974 test files in `app/test`, integration tests for crypto/vault, Go unit + emulator integration suites | CI: `make ci`, `make test-int`, promotion scripts. |

**Overall:** the codebase is mature. `flutter analyze` reports zero issues. There are no `TODO`/`FIXME` markers, no
stray `print` calls, and every runtime dependency is used. A real responsive shell already exists. The work below is
mostly about **one shell instead of two**, **pages that bypass the shell**, **one freeze bug**, **parity drift between
phone and wide layouts**, and **placeholder features**.

---

## 2. Dead code and stray files

| # | Item | Evidence | Action |
|---|---|---|---|
| D1 | **Legacy app shell.** `ui_shell` (default off in every environment) switches between the legacy four-item navigation and the new shell. `MainShell` branches on `newShell` 32 times, and 14 more sites branch on `ShellLayout.legacy`/`redesignedRail`. The legacy path has no Messages, Explore, Bookmarks, Lists, Communities or Plans in the navigation. | `main_shell.dart:391-460`, `responsive_scaffold.dart`, `app_bottom_bar.dart` (`AppBottomBar` vs `AppFloatingBottomBar`) | Make the new shell the only shell and delete the legacy branches, the docked bar and the legacy rail style. Retire the flag server-side last. **Needs your decision (Q1).** |
| D2 | **`ui_tablet` flag is dead on the client.** `kFeatureUiTablet` is declared but never read: the tablet shell turns on with `ui_shell` alone. Doc comments in ~10 files still say "both flags". | `core/feature_flags/ui_shell_feature_flag.dart:16`, `tablet_layout.dart` | Remove the constant and fix the comments. Remove `FEATURE_UI_TABLET` from config, Terraform and the flag ceiling. |
| D3 | Doc comments cite a "tablet plan section N" and "W0 plan D3". Neither document is in the repo. | `shell_geometry.dart`, `messages_list_detail.dart`, `plans_list_detail.dart`, … | Point them at this roadmap or reword them. |
| D4 | Unreferenced assets `app/assets/branding/gemini-svg-favicon.svg` and `gemini-svg-transparent.svg`. | No references anywhere | Delete. |
| D5 | Unused dev dependency `json_serializable` (no `@JsonSerializable` anywhere). | `app/pubspec.yaml` | Remove. |
| D6 | `debugPrint` in release paths (`bootstrap.dart:226,915,935`, `interceptors.dart:126`). | — | Route through `logging`/telemetry. |

## 3. Incomplete features and bugs

| # | Pri | Item | Evidence |
|---|---|---|---|
| B1 | **P0** | **App freezes when you leave Plans at 840-1199 px.** At 1024 px, opening `/plans` and then any other destination (Explore, Rankings, by rail click or URL) hangs the main thread for good. Desktop and 820 px are fine. | Reproduced 4 of 4 times. CPU samples all sit in an endless build loop inside a `LayoutBuilder` layout callback, mounting new elements; the hottest frame is `_ShellFabState.didChangeDependencies → GoRouterState.of`. Likely an interaction between the band-B `PlansListPane`/`PlansMasterScope` swap in `MainShell` and the shell navigator's page. |
| B2 | P1 | **Group chats bypass the shell.** `/messages/groups/*` are root routes. On tablet and desktop they cover the whole window with no rail, and the group name field stretches to 1,400 px. They are not in the Messages list/detail either. | `group_routes.dart`, screenshots `desktop-…-groups`, `tablet-1024` |
| B3 | P1 | **Two message composers.** Group threads have their own `TextField` composer (`group_thread_screen.dart:245`) instead of `MessageComposer`. So no Enter-to-send/Shift+Enter, no emoji or GIF parity, and different validation. | — |
| B4 | P1 | Placeholder features are visible to users when `shells` is on: **Calls** and **Advertise** ("Coming soon" pages), **Creator Studio** earnings ("coming soon"). Tapping a **hashtag** shows a "Hashtags are coming soon" snackbar. | `calls_screen.dart`, `advertise_screen.dart`, `post_card_actions.dart:156`, `creator_studio_screen.dart:29-34` |
| B5 | P2 | Reloading the page on web came back signed out in my emulator run. This may be the known emulator-only auth stream issue. Check it on dev before treating it as a bug. | Playwright run |
| B6 | P2 | Flutter web downloads Roboto from `fonts.gstatic.com` at runtime (fallback glyphs). This is an extra third-party request, a privacy and CSP concern, and fails offline. | Network log |
| B7 | P2 | Known flaky Go test `TestHotCounters_LikeRepostShareThenRollup` at 5-minute window boundaries. | Project notes |

## 4. Tablet and desktop/web gaps

What already works well: an X-style desktop with an extended rail, a 600 px feed column and a side column. Compose
opens as a centred dialog and Esc closes it. Browser back and forward work across destinations. Messages, Settings
and Plans have a list/detail view at 840-1199 px. Settings has a two-pane view on desktop. Tab order and
screen-reader labels are good.

| # | Pri | Gap | Where |
|---|---|---|---|
| W1 | P1 | **Desktop Messages is not a split view.** At ≥ 1200 px the inbox is one column, with a "Select a conversation" card in the side column. Opening a chat replaces the inbox. Tablet band B already has true list/detail, so desktop is *worse* than tablet. | `main_shell.dart` (`messagesBandB` only), `thread_route_page.dart` |
| W2 | P1 | **Pages with no rail on wide screens:** Drafts/Scheduled (`/drafts`), the group pages (B2), the article editor and `/compose` when deep-linked (full page, not the dialog). | Screenshots |
| W3 | P1 | **Parity drift between phone and wide:** Messages has search plus All/Unread/Groups filter chips on phones but only icons on wide screens. Plans has a "Public" scope toggle on phones only. Post detail shows Replies/Reposts/Likes counts on phones but not on wide screens. | `phone_inbox_controls.dart`, `*_phone.dart` (19 phone-only widget files) |
| W4 | P1 | **Weak right rail.** On every desktop page the side column repeats the account card (already in the rail's bottom chip) plus Settings and Privacy links. Trends and suggestions draw nothing when empty, so most pages have no real context. | `ShellSideColumnView`, `AppSideColumn` |
| W5 | P2 | Navigation labels: "History" uses a bookmark icon and opens a page titled "Bookmarks" with a back arrow, even though it is a top-level destination. | `bookmarks_screen.dart`, `_destinationsFor` |
| W6 | P2 | Rail differences between tablet bands: band A shows the logo and labels only the first five items. Band B has no logo. Unlabelled icons rely on tooltips. | `app_nav_rail.dart` |
| W7 | P2 | Wide panes that fill the width: Explore's empty and grid states and the Messages empty state mix left-aligned text with centred buttons at 820 px. | Screenshots |
| W8 | P2 | Keyboard: no app-wide shortcuts (for example `n` for a new post, `/` for search, `j`/`k` through the feed, `Esc` in side sheets everywhere). `CallbackShortcuts` is used in only 10 files. Hover affordances are custom in only 4 files. | grep |
| W9 | P2 | The Home header bell duplicates the Notifications rail item on desktop and tablet. | `home_screen.dart` |

## 5. Phase 5 polish already in place (verify, don't rebuild)

Optimistic engagement and bookmarks with rollback (`engagement_cubit`, `bookmarks_cubit`), feed autoplay on visibility
(`feed_autoplay.dart`), prefetch-on-scroll pagination (`scroll_prefetch_listener.dart`), skeletons
(`post_list_skeleton.dart`), `cached_network_image`, and submit shortcuts in the composers. Phase 5 is an audit pass on
these plus follows and replies, not new infrastructure.

---

## 6. Prioritized fix order

Each item is one focused PR. Each PR runs `flutter analyze`, the affected `flutter test` batches, `make ci` and, where
the backend is touched, `make test-int`. Each item is checked in the running web app at 390, 820, 1024 and 1440 px.

### P0: blockers
- [x] **P0-1** Fix the band-B Plans freeze (B1). **Root cause:** `GoRouterState.of` (go_router 18.1.5, still in
  18.2.0) loops forever when it is called from a page that go_router has already removed. It walks up to the
  enclosing navigator, and `Navigator.maybeOf(navigator.context)` returns that same navigator again. At 840-1199 px,
  leaving `/plans` turns off the list pane, so the outgoing Plans page rebuilds into the full list during its exit
  transition and mounts a new `ShellFab`, which asked `GoRouterState.of` for its location. **Fix:** a new
  `pageLocationOf` (`core/router/page_location.dart`) returns null for an inactive route. `ShellFab` and
  `ShellSideColumn` now use it. Regression tests are in `app_router_plans_test.dart` (they hung before the fix). I
  checked the fix in the browser at 1024 px (Plans → Rankings and Plans → Explore).

### P1: structure and parity
- [x] **P1-1** One shell: remove the legacy shell and the `ui_tablet` flag (D1, D2, D3). Q1 approved.
  Done: the client no longer reads `ui_shell` or `ui_tablet`. Width alone picks the phone, tablet or desktop layout.
  Removed: the legacy branches in `MainShell`, `ResponsiveScaffold`, `AppTopBar`, the router and the home screens,
  the docked `AppBottomBar` and the legacy rail style, `ui_shell_feature_flag.dart`, and the unused phone-menu path of
  `showAppSheet` (`menuFromWidth`). `ShellLayout.legacy` is now `ShellLayout.window`. Tests that only covered the old
  navigation were deleted; the flag-mode matrices in the tablet rigs now run the one layout. D3 (comments that cite
  the missing "tablet plan") is not done yet and moves to P2-1.
  **Owner follow-up:** remove `FEATURE_UI_SHELL` and `FEATURE_UI_TABLET` from `backend/internal/config`, the dev and
  prod Terraform and `flag-ceiling.json` once this app version is the minimum supported one (older apps still read
  `ui_shell`).
- [x] **P1-2** Hygiene sweep: D4, D5, D6. Done: the two unused Gemini SVGs and the `json_serializable` dev dependency
  are gone; `bootstrap.dart` and `interceptors.dart` log through `package:logging` (printed in debug builds only).
- [x] **P1-3** Group chats inside the shell and in Messages list/detail on tablet and desktop (B2), on the shared
  `MessageComposer` (B3). The group pages (new, thread, info) are now pages of the Messages split, as a one-to-one
  thread is: full screen on phones, rail + inbox list + group from 840 dp (the open group's row selected, other rows
  replace it), inside the desktop shell from 1200 dp. The field, Send button, counter, problem hint and Enter rules
  moved into one `MessageInputBar` that both composers use; group text is checked with the same `analyzePostDraft`
  as the server's post grammar. Group message actions use `showAppSheet` (a dialog on wide screens).
- [x] **P1-4** Desktop Messages split view: inbox + conversation side by side, peer details in the side column (W1).
  From 840 dp at every width the conversation list is a pane beside the thread (or the "Select a conversation"
  placeholder). The peer's side column stays beside them on windows that fit all four columns
  (`ShellGeometry.desktopFourColumnsMin`, 1,580 dp); narrower desktops open the same peer card and actions from the
  info button as a side sheet, as tablets do (`threadInfoAsSheetAt`). The old desktop "Select a conversation" side
  card (`MessagesSideCard`) is deleted.
- [x] **P1-5** Rail on Drafts/Scheduled and the article editor. Deep-linked `/compose` opens the dialog over Home on
  wide screens (W2).
  - [x] Drafts, Scheduled and the article reader keep the shell from 600 dp (`ShellFramedPage`: a root route that
    draws `MainShell` around itself when opened over a shell page or from a link; the composer's draft picker and
    pages opened over the composer stay full screen, so a rail tap never strands a draft). The article editor
    keeps the rail on the tablet layout; from 1200 dp it keeps the whole window for its library pane. Focus mode
    stays full screen. No rail destination is selected on these pages.
  - [x] Deep-linked `/compose` as a dialog over Home. From 600 dp a typed, reloaded or shared `/compose` link
    (with its `draft`, `community` or `quote` query) goes to Home and opens the composer over it, so Close lands on
    Home with the rail (`ComposeLinkOverHome`). This replaces the old "desktop `/compose` stays full screen" rule
    (R-1). Phones keep the full-screen composer; a reply link keeps its own rule.
- [x] **P1-6** Parity: one inbox control set, Plans scope toggle, post detail counts at every width. Fold `*_phone.dart`
  widgets into shared responsive widgets where they differ only in layout (W3).
  - [x] One inbox control set (`InboxControls`, was `PhoneInboxControls`): the search field and All / Unread / Groups
    at every width. They now narrow the group rows too (name search, unread groups; Groups shows only groups), so
    "No group conversations" no longer shows under a list of groups. Groups is offered only with the `groups` flag.
    The wide top bar's search icon is gone: the field's message-search button is the one way in, as on phones.
  - [x] Plans: the "Who can see them" chips (Public alone without communities) at every width.
  - [x] Post detail counts: checked in the browser at 390 and 1440. Wide screens already show them, beside the
    action icons instead of in a summary line. Not a missing feature, so no change.
  - [x] `*_phone.dart` audit: the 16 files are phone layouts of shared state and cubits. A scan of their actions
    against the wide widgets found one phone-only control, the search "In your area" chip, whose menu only said
    "Area filtering is unavailable". It is removed (a stub). The rest differ in layout only and stay as they are;
    merging them would change phone designs with no feature gain.
- [x] **P1-7** Placeholders (B4), per Q2. `kVisibleShells` now ships `{creatorStudio, premium}`: Calls and Advertise
  have no drawer, rail or settings entry and their paths are unknown routes, while their pages stay in the code for
  when those features exist (tests turn them on with `useAllShells`). Creator Studio keeps the real numbers and
  drops the "coming soon" Insights and Programs rows. Hashtags open search where search is on and are plain text
  where it is off (no "Hashtags are coming soon" snackbar, no dead link).
- [x] **P1-8** Side column: drop the duplicate account card and give each page useful context (trends, who to follow,
  plan or profile details), with an honest empty state (W4).
  - [x] The account card is gone from the column (`AppSideProfile`, `AppSideProfileCard` deleted). The rail's account
    chip already shows the name, handle and your own tick.
  - [x] Group chats lend their boxes, as one-to-one chats do (`GroupSideBoxes`): the group's name, size and
    encryption, the first 8 members (admins marked, you as "You") and Group info. They show where the column sits
    beside the Messages list (from 1,580 dp).
  - [x] Context per page, checked: Home (nearby, trends, You might like), Notifications (follow requests), Explore
    and post pages (plans near you), Profile (media), Rankings, Lists (discover), Communities and one-to-one and group
    chats each have their own boxes. Each card hides when it has nothing, so an empty column shows only search and
    the links. No filler copy is added.
  - Follow-up (done in P2-1): with groups but no one-to-one chats, the inbox showed "Welcome to your inbox" under
    the group list.

### P2: polish and hardening
- [x] **P2-1** Navigation naming and icons (W5, W9), rail consistency (W6), alignment in wide empty states (W7),
  and reword the "tablet plan section N" comments (D3).
  - [x] W5: the page is "Saved" everywhere (rail, drawer, header; `kSavedTitle` in `saved_copy.dart`). It already held
    Bookmarks, History and Likes, and the phone already called it Saved. The bookmark icon fits the name. Wide
    screens reach it from the rail, so its header has no Back, and it now offers Clear history as the phone does.
  - [x] W9: no bell in the wide Home header. Notifications is in the rail with its unread badge; phones keep the bell.
  - [x] W6: checked at 700 and 1000 dp. Both tablet bands draw the same rail (logo, five labelled primaries,
    icon-only secondaries with tooltips) since P1-1. No change.
  - [x] W7: the Messages empty state's New message button and note follow the view's alignment (start on wide,
    centred on phones). Explore's empty states were already start-aligned. Also fixed: with groups but no
    one-to-one chats, the inbox says "No direct messages yet" instead of "Welcome to your inbox".
  - [x] D3 moves to P2-7: 64 comments in 43 files, comment-only. A scripted rewrite left broken sentences, so it
    needs a careful pass of its own.
- [x] **P2-2** Keyboard shortcuts and a help overlay (`?`), hover states on cards and rows, focus rings (W8).
  - [x] Shell keys (`ShellShortcuts` in `core/widgets/shell/shell_shortcuts.dart`): `n` a new post (only where the
    New post button shows), `/` focuses the search field on screen (`ShellSearchTarget`: the side column, Explore,
    the Messages inbox) or else opens Explore, `?` lists the keys, `g` then a letter opens a rail page (`g h` Home,
    `g m` Messages, `g s` Saved and so on). Keys are ignored while a text field has the focus, with Ctrl, Cmd or
    Alt held, and under a dialog or another page.
  - [x] Feeds: `j` and `k` select the next and previous post of the feed on screen (gaps skipped), scroll it near
    the top and draw a focus ring; Enter opens it (`KeyboardFeedRow` in `timeline/.../keyboard_feed_rows.dart`).
  - [x] Hover: feed rows, inbox rows and rail items already show the theme's hover through their `InkWell`s; no
    custom hover added.
- [x] **P2-3** Bundle Roboto or remove the fallback fetch (B6).
  - [x] Roboto Regular (Apache 2.0, from the Flutter SDK's material fonts) is bundled as the `Roboto` family. The web
    engine fetches Roboto from `fonts.gstatic.com` at every start unless the font manifest names that family; with
    it bundled the start makes no font request to Google (checked in the browser's network log). Cost: 171 KB
    (91 KB gzipped) on every platform. App text still uses Inter, and the first screen renders pixel-identical.
  - Still from `fonts.gstatic.com`, on demand only: the Noto fonts the engine loads for glyphs no bundled font has
    (emoji, CJK and other scripts). Self-hosting them (`fontFallbackBaseUrl`) means hosting the whole Noto set; not
    done. The privacy policy's gstatic wording stays accurate, and the CSP keeps `fonts.gstatic.com`.
- [x] **P2-4** Check the web reload sign-in on dev (B5).
  - [x] Cause of the emulator sign-out found: on web, Firebase checks a saved sign-in while it starts, before
    `useAuthEmulator` runs, so the check went to the real Identity Toolkit with the emulator's fake key (400) and
    the session was cleared. FlutterFire then dropped the emulator switch without an error, so the "refuse
    production" guard in `auth_emulator.dart` was bypassed. Emulator web builds now forget the saved sign-in before
    Firebase starts (`app/emulator_session*.dart`), except on FlutterFire's own debug `localhost` reload path. Dev
    builds use no emulator, so the start-up check goes to the real project as it should.
  - [x] Owner check: sign in on dzeroth-dev.web.app, reload, still signed in (KK, 2026-12-11).
- [x] **P2-5** Phase 5 audit of optimistic follows and replies, loading, empty and error states per screen, and form
  validation.
  - [x] Audited in the browser (no data, then API unreachable) and in code; notes in
    `docs/audits/states-and-forms-audit-2026-12-10.md`. Every top screen has a loading, empty and error state, every
    form checks its fields before sending, and follows, likes and replies are optimistic with rollback. No code change
    needed. Two polish notes (Plans said "Try again" where other screens say "Retry"; Messages showed the network
    error in both the Groups strip and the chat list) are fixed in P3-1.
- [x] **P2-6** Phase 6: security pass on the client (storage, logs), web bundle size report, a responsive golden or
  screenshot test per breakpoint for the top 10 screens, and the flaky counter test (B7).
  - [x] B7: the hot-counter tests wrote their markers on the wall clock, so a run that crossed a 5-minute
    `ViewWindow` boundary wrote two markers ("counter markers = 2"). Reproduced by moving the clock one window
    mid-test. The like/repost/share and poll tests now pin the posts repo clock (`SetClockForTest`) and roll up from
    that instant; 3 runs in the emulator pass.
  - [x] Client security pass and web bundle size report: `docs/audits/web-client-hardening-2026-12-10.md`. Storage,
    logs and crash reports already met the bar. Hosting now also sends `Strict-Transport-Security` and a
    `Permissions-Policy` that turns off unused browser features. First load is about 7.2 MB gzipped (`main.dart.js`
    3.3 MB, CanvasKit 2.1 MB, fonts 1.3 MB); deferred loading is the main follow-up.
  - [x] Breakpoint tests: the layout suites of the top 10 screens (Home, Explore, Plans, Notifications, Messages,
    post thread, Profile, Saved, Communities, Settings) now run at every band: phone 390, tablet band A 744, band B
    1024 and desktop 1440. Settings already ran at 700, 1024 and 1440. Each suite has an opt-in screenshot group per
    breakpoint and theme (for example `--dart-define=FEED_SCREENSHOTS=true`), and Home gained an always-on "renders
    without an overflow" check per band. Pixel goldens stay opt-in (`RUN_GOLDENS=1`), because the baselines
    differ between Linux CI and Windows.
- [x] **P2-7** Reword the "tablet plan section N" comments (D3): drop the citation, keep what each comment says.
  - [x] About 125 citations in 85 files (lib and tests), including "plan section N" and test group names. Where a
    citation carried content (for example "limit 2", or the Settings "up" rule) the content stays and only the
    section number goes. Paragraphs are rewrapped only where a line changed; no code changed.

### P3: follow-ups (KK, 2026-12-11)

- [x] **P3-1** Plans error views use the same "Retry" pill as other screens; Messages hides the Groups strip's
  network error while the chat list already shows it.
- [x] **P3-2** Photos, profile pictures and article images don't load on the dev web app (videos do).
  - Cause: media is served through signed links that expire after 30 minutes. On web, `cached_network_image`
  used its `HtmlImage` path, which never evicts a failed load, and the cache key ignores the signature. So once
  one expired link failed (`ExpiredToken`, 400), that photo stayed broken for the session even after a fresh
  link arrived. Saved feed rows made it likely: a since-refresh never re-sends old rows, so their links expire.
  Android evicts failed loads and keeps a disk cache, which is why it looked fine there. Videos are fetched fresh.
  - Fix: every media image uses the `HttpGet` path on web (`kMediaRenderMethodForWeb`), which evicts a failed
  load; a saved feed whose top 20 rows hold expired links reloads from the server (`hasExpiredMediaLink`).
  - Also: link previews no longer fetch other sites from the browser (the CSP and CORS always block it).
- [x] **P3-3** Deferred loading to shrink the first web load (about 7.2 MB gzipped).
  - [x] Fonts: the web engine downloads every face in the font manifest before the first frame. Inter Italic,
    Plus Jakarta Sans Italic and the photo editor's Courier Prime and Abril Fatface (about 650 KB gzipped) are now
    plain assets loaded right after the first frame (`core/theme/deferred_fonts.dart`); exports wait for them.
  - Fix (2026-12-11): the italic faces are back in the font manifest as `style: italic`. Loading them with a
    `FontLoader` under the `Inter` family replaced that family on Android and iOS, so all text showed italic.
    Only the editor's own families load late now; a test keeps deferred families out of the manifest's.
  - Code: a source-map breakdown of `main.dart.js` shows the app's own largest feature (Messages, with encryption)
    at about 480 KB of 12.4 MB unminified; the rest is the Flutter framework and engine. Deferred Dart imports
    per route would save little for the risk, so they are not done.
- [x] **P3-4** Bug sweep of every screen at phone, tablet and desktop sizes.
  - 23 routes at 390, 744, 1024 and 1440 px: no layout bugs found beyond P3-2.
- [x] **P3-5** Remove the `FEATURE_UI_SHELL` and `FEATURE_UI_TABLET` server flags once the oldest supported app no
  longer reads them.
  - The app has never shipped a store update (still `1.0.0+1`) and prod's default for both flags is `off`, so no
  installed app depends on them; an old build without them just shows the old shell.
  - [x] Step 1: Terraform (dev and prod) no longer sets `FEATURE_UI_SHELL*` or `FEATURE_UI_TABLET*`. The server
    still accepts them, so deploys keep passing `validate-revision.sh` until the next apply.
  - [x] Owner: apply dev and prod Terraform (KK, 2026-12-11) (and delete any `feature_ui_shell*` / `feature_ui_tablet*` lines from
    the private `terraform.tfvars`; Terraform only warns about them).
  - [x] Step 2, after that apply: remove the two `LoadSpec` calls, their ceiling entries and tests. Doing this
    first would fail every deploy, because the serving revision still carries the env vars.
- [x] **P3-6** Landing page images as WebP with a JPEG fallback: 1.4 MB down to about 100 KB WebP (JPEG
  fallback recompressed to about 100 KB each); the unused `screen-chat.jpg` is gone.

## 7. Decisions needed from the owner

- **Q1. Retire the legacy shell?** **Decided 2026-12-10 by KK: yes, one shell.** The new shell becomes the only layout at every width, and
  `FEATURE_UI_SHELL`/`FEATURE_UI_TABLET` are removed after the app ships. Cost: anyone still on `ui_shell=off` sees
  the new navigation on their next app update.
- **Q2. Placeholder pages (Calls, Advertise, Creator Studio earnings, hashtags).** **Decided 2026-12-10 by KK: hide them.** Recommended: hide the entries until
  the features exist (keep the code behind `shells`), and make hashtags open a search for the tag instead of a
  snackbar.

## 8. Change log

| Date | Change | PR |
|---|---|---|
| 2026-12-10 | Phase 1 audit and this roadmap | #1224 |
| 2026-12-10 | P0-1: Plans freeze at 840-1199 px fixed (`pageLocationOf`) | #1225 |
| 2026-12-10 | P1-1: one shell (legacy shell, `ui_shell`/`ui_tablet` client checks and their tests removed) | #1225 |
| 2026-12-10 | P1-2: unused assets and dev dependency removed, release `debugPrint` routed through `logging` | #1225 |
| 2026-12-10 | P1-7: Calls and Advertise hidden, Creator Studio placeholders removed, hashtags open search or stay plain | #1225 |
| 2026-12-10 | P1-3: group chats in the shell and the Messages split, one shared message input bar | #1225 |
| 2026-12-10 | P1-4: desktop Messages is list + conversation; peer column beside them from 1,580 dp | #1225 |
| 2026-12-10 | P1-5 (part): Drafts, Scheduled and articles keep the rail on wide screens | #1226 |
| 2026-12-10 | P1-5: a `/compose` link opens the composer as a dialog over Home on wide screens | #1227 |
| 2026-12-10 | P1-6: one inbox control set at every width (filters cover groups), Plans audience chips on wide, phone-only area stub removed | #1228 |
| 2026-12-10 | P1-8: no account card in the side column; group chats lend a members box | #1229 |
| 2026-12-10 | P2-1: "Saved" everywhere, no wide Home bell, Messages empty state aligned and aware of groups | #1230 |
| 2026-12-10 | P2-2: keyboard shortcuts (`n`, `/`, `?`, `g` + letter, `j`/`k` with focus rings, Enter opens) | #1231 |
| 2026-12-10 | P2-3: Roboto bundled, so the web app no longer fetches it from Google at start | #1232 |
| 2026-12-10 | P2-4 (part): emulator web builds forget a saved sign-in before Firebase starts, so start-up never reaches the real Identity Toolkit | #1234 |
| 2026-12-10 | P2-7: "tablet plan section N" citations removed from comments and test names | #1235 |
| 2026-12-10 | P2-6 (part): B7 hot-counter tests pin their clock, so they no longer fail across a 5-minute window | #1236 |
| 2026-12-10 | P2-6 (part): client security pass, HSTS and Permissions-Policy headers, web bundle size report | #1237 |
| 2026-12-10 | P2-6: layout tests of the top 10 screens run at every band, including tablet band A (744) | #1238 |
| 2026-12-10 | P2-5: states and forms audit, no gaps found | #1239 |
| 2026-12-11 | P2-4 owner check passed; P3-1: Plans "Retry", Messages shows the network error once | #1240 |
| 2026-12-11 | P3-3: italic and photo editor fonts load after the first frame (about 650 KB gzipped off the start) | #1242 |
| 2026-12-11 | P3-2: web photos load again after a link expires; P3-4: screen size bug sweep | #1243 |
| 2026-12-11 | P3-5 (part): Terraform stops setting the retired UI flags; P3-6: landing images as WebP | #1244 |
| 2026-12-11 | P3-5: the server drops the retired `ui_shell` and `ui_tablet` flags | #1245 |
| 2026-12-11 | P3-3 fix: Inter and Plus Jakarta Sans italics back in the font manifest (mobile text showed italic) | this PR |
