# Articles and stories

Phase 1 · Module 19 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Article saves and image work cross asynchronous boundaries at `app/lib/features/articles/presentation/articles_persistence.dart:30-87` and `app/lib/features/articles/presentation/articles_persistence.dart:450-501`. Stories here are collaborative nodes with server authorization and voting at `backend/internal/stories/server.go:131-164` and `backend/internal/stories/server.go:365-400`. The expiry in `backend/internal/stories/rules.go:140-149` concerns claims. A timed disappearance of the story itself is not established.

## 19.1 · P1 · A vote rollback can undo the displayed report

`app/lib/features/stories/presentation/bloc/full_story_cubit.dart:123-152` guards votes per node. `app/lib/features/stories/presentation/bloc/full_story_cubit.dart:155-169` independently mutates the same node. A failed vote restores the entire earlier snapshot even if reporting succeeded. The repair read at `app/lib/features/stories/presentation/bloc/full_story_cubit.dart:85-117` may fail or finish behind another read, leaving the report action available again.

**Recommended change** — Merge pending changes by field over a versioned node. Retire only the failed operation and accept the latest refresh for that node.

## 19.2 · P2 · Unreadable drafts look absent

`app/lib/features/articles/data/article_local_drafts.dart:48-61` maps missing, malformed and mismatched data to null. The same slot is writable at `app/lib/features/articles/data/article_local_drafts.dart:65-76`. A writer cannot distinguish recoverable local work before replacing it.

**Recommended change** — Return absent, valid or unreadable. Quarantine unreadable bytes within the account, offer recovery or explicit discard and never apply another ID’s draft.

## 19.3 · P1 · Feature status survives a successful retry

`app/lib/features/stories/presentation/bloc/full_story_cubit.dart:53-60` retains the previous disabled flag. `app/lib/features/stories/presentation/bloc/full_story_cubit.dart:94-107` sets it on disablement and omits it on success. Consumers can receive ready content with a disabled flag.

**Recommended change** — Clear featureOff on success and guard overlapping reads with a request generation.

## Platform and experience checks

On Web reload during image attachment and recover keyboard focus in the editor. On iOS swipe back and Android system back during save, then reopen offline. Keep readable draft text visible with a recovery notice. Recheck access on resume before showing stale actions.

## Ownership and decomposition

Extract `story_node_mutations.dart` beside the story cubit for pending deltas and `article_image_upload.dart` beside article persistence for upload ownership and cancellation. Keep save sequencing with the editor.

## Regression coverage

Extend `app/test/features/stories/full_story_cubit_test.dart:47-82` and `app/test/features/stories/full_story_cubit_test.dart:93-108` with crossed vote/report completions, repair failure and disabled → enabled. Inject malformed local JSON and a mismatched draft ID, then verify that autosave preserves the original until a recovery choice.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
