# premium

Plus: what it gives, buying it, and the status. The server decides who has it.

| | |
|---|---|
| Backend | [billing](../../../../backend/internal/billing/README.md) |
| Feature flags named here | `verified_ticks` |
| Uses features | [onboarding](../onboarding/README.md), [posts](../posts/README.md) |
| Used by | [posts](../posts/README.md), [account](../account/README.md), [settings](../settings/README.md), [articles](../articles/README.md), `lib/app`, `lib/core`, `lib/shared` |
| Tests | `app/test/features/premium/` |

## Key files

| Path | Role |
|---|---|
| `data` | The status from the server, joined with the store purchase (RevenueCat), one version per platform |
| `domain` | Plans, status, the repository interface |
| `presentation/bloc` | `SubscriptionCubit` |
| `presentation/*.dart` | The dialog, the status view, the hint shown where Plus is needed |

<details><summary>RPCs it calls</summary>

- **BillingService**: ensureBillingIdentity, getMySubscription

</details>

## How to extend

- **Something new for Plus:** the server's `policy.go` first. The app shows what the server lists.
- **A new place that needs Plus:** open `plus_upsell.dart` when the server answers `SubscriptionRequiredException`.

## Watch out

- A finished purchase on the phone proves nothing. Ask the server.
- "Could not check" is not "has no Plus" (`SubscriptionCheckUnavailableException`). Offer to try again.

## See also

- [SUBSCRIPTIONS.md](../../../../docs/design/SUBSCRIPTIONS.md)
- [PLUS_OPERATIONS.md](../../../../docs/runbooks/PLUS_OPERATIONS.md)
