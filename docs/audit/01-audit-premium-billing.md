# Premium and billing

Phase 1 · Module 22 · [ebd4f8e](https://github.com/mohamadkaifshaik/thezerothai/tree/ebd4f8eab80b392472ef529697f597e8b95a10c2) · Source review

## Path reviewed

Web refreshes customer information and native platforms restore store purchases at `app/lib/features/premium/data/revenuecat_purchase_gateway.dart:170-183`. Compare webhook acceptance at `backend/internal/billing/webhook.go:71-87` and server reconciliation at `backend/internal/billing/reconcile.go:33-54`. The server remains authoritative.

## 22.1 · P1 · A terminal unpaid result can leave verification pending

`app/lib/features/premium/presentation/bloc/subscription_cubit.dart:263-300` treats a verifying restore as a purchase. `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:103-126` retains the waiting phase and suppresses offerings while free. `app/lib/features/premium/data/server_subscription_repository.dart:65-92` and `app/lib/features/premium/data/server_subscription_repository.dart:145-161` also latch verification until paid. If the store and server disagree indefinitely, ordinary free refreshes cannot distinguish delay from final denial. Pending also blocks restore.

**Recommended change** — Add an authoritative terminal resolution for the attempt, shared by both layers. Preserve the duplicate-charge guard while unresolved, show last check and support options, and clear both flags on a confirmed unpaid end state. Never grant access on a timer.

## 22.2 · P2 · A stale refresh can join another account’s work

`app/lib/features/premium/presentation/bloc/subscription_cubit.dart:63-76` clears the offerings future on account change but leaves the stale-refresh future intact. `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:198-209` returns it before checking ownership. After the new account’s initial refresh fails, a retry can wait on the outgoing account and perform no new read. Generation checks protect publication.

**Recommended change** — Scope refresh coalescing to UID and session epoch, detach on account change and clear only the matching completed future.

## Platform and experience checks

Use a delayed webhook on iOS and Android sandbox restores and a Web customer-info refresh. Exercise dismissal, pending approval and resumption. Keep restore feedback accessible to screen readers and distinguish checking, unpaid and unavailable. No live billing calls were made.

## Ownership and decomposition

Move purchase resolution into `purchase_resolution.dart` beside the subscription cubit. Keep SDK identity serialization in the repository and expose one attempt status to the UI. Preserve the management distinction at `app/lib/features/premium/presentation/bloc/subscription_cubit.dart:244-258`.

## Regression coverage

Extend `app/test/features/premium/presentation/bloc/subscription_cubit_test.dart:246-261` and `app/test/features/premium/presentation/bloc/subscription_cubit_test.dart:283-330` with verifying → repeated free → terminal unpaid and delayed paid. Block A’s refresh, switch to B, fail B’s first fetch and retry before A settles. Assert no cross-account publication or duplicate purchase.

These are source-based assessments. Proposed fault injections and device checks have not been run. See the [verification index](01-audit-index.md) for scope and results.
