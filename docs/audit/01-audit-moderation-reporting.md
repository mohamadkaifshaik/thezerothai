# Moderation and reporting

Phase 1 · Module 23 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Report submission goes through `app/lib/features/moderation/presentation/bloc/report_cubit.dart:70-89` and `app/lib/features/moderation/data/moderation_repository.dart:43-72` to `backend/internal/moderation/service.go:99-133`. Keep optional evidence out of view state. Compare client length gating at `app/lib/features/moderation/presentation/bloc/report_cubit.dart:25-41` with server normalization and control checks at `backend/internal/moderation/service.go:363-380`.

## 23.1 · P1 · A late status read can reverse an appeal update on screen

`app/lib/features/moderation/presentation/bloc/account_status_cubit.dart:36-51` publishes the entire list after awaiting the server. `app/lib/features/moderation/presentation/bloc/account_status_cubit.dart:55-65` replaces one enforcement without invalidating the read. An older response can restore the prior active status and obsolete actions. This concerns presentation, independent of backend enforcement.

**Recommended change** — Invalidate older reads on replacement and merge by enforcement ID using authoritative versions where available. Refetch on return and disable uncertain actions while reconciling.

## 23.2 · P2 · Unchanged input can discard a retry key

`app/lib/features/moderation/presentation/bloc/report_cubit.dart:94-118` and `app/lib/features/moderation/presentation/bloc/appeal_cubit.dart:49-65` clear the key on each edit, even an identical reason or whitespace that submission trims. After a lost receipt, the same normalized request can arrive under a second key. The already-reported response at `app/lib/features/moderation/presentation/bloc/report_cubit.dart:119-130` can still limit the effect.

**Recommended change** — Bind the retry key to the last normalized submission, including target and reason. Retain it for equivalent edits and rotate for a genuinely different submission. Avoid retaining evidence in logs.

## Platform and experience checks

Check Web paste and keyboard submission, iOS composition and Android back with the keyboard open. Exercise combining accents, emoji, CRLF and rejected controls at the length limit. Preserve typed text and move focus to actionable errors. Reopen a restricted item after an appeal decision.

## Ownership and decomposition

Extract `moderation_submission_intent.dart` beside the report cubit for normalized input equality and retry identity. Keep enforcement refresh logic in the account status cubit and policy validation on the server.

## Regression coverage

Extend `app/test/features/moderation/report_cubit_test.dart:136-176` with same-reason selection and trailing spaces after timeout. Repeat for appeals. Resolve an older active list after a replacement and assert the updated row persists. Keep the payload isolation test at `app/test/features/moderation/report_cubit_test.dart:264-280`.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
