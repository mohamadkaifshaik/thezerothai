# Navigation and shared UI

Phase 1 · Module 9 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

`app/lib/core/router/app_router.dart:438-466` restricts carried destinations to relative paths and applies tighter query handling to messages. `app/lib/core/router/profile_url_sync.dart:10-23` uses browser replacement for profile canonicalization. `app/lib/core/router/main_shell.dart:627-645` derives keyboard destinations from visible tabs and hands layout to ResponsiveScaffold.

## 9.1 · P1 · Fresh links after a previous login can be discarded

`app/lib/core/router/app_router.dart:399-410` stores a router-lifetime landed flag. `app/lib/core/router/app_router.dart:491-513` sets it once and refuses to retain targets thereafter. This correctly prevents an old route from reopening on sign-out. It also suppresses a different valid link arriving while signed out in the same running router. The next sign-in falls back to Home at `app/lib/core/router/app_router.dart:480-482` and `app/lib/core/router/app_router.dart:539-543`.

**Recommended change** — Distinguish a new external navigation intent from the route being left on logout. Store a validated target with a one-use intent ID, clear it on consumption and never replay an old private route automatically.

## Platform and experience checks

Compare a fresh Web tab with an in-place link after logout. Test iOS universal links followed by swipe-back and Android intents followed by system Back. At narrow and wide widths, verify keyboard shortcuts select the visible destination, browser Back does not repeat a canonical replacement and screen focus reaches the destination heading.

## Ownership and decomposition

Extract `app/lib/core/router/pending_destination.dart` for `app/lib/core/router/app_router.dart:438-514`. Keep path validation pure. Move shortcut generation at `app/lib/core/router/main_shell.dart:627-640` to `app/lib/core/router/shell_shortcuts_config.dart`, sharing the visible destination list with touch navigation.

## Regression coverage

`app/test/core/router/routes/app_router_deep_link_test.dart:553-567` proves the previous target is forgotten. Add a second distinct link between logout and the next sign-in on the same router, plus repeated redirect callbacks and invalid absolute destinations. Verify exactly one new landing.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
