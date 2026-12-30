# billing

The Plus subscription: who has it, what it gives, and the link to RevenueCat. The server decides; a purchase reported by the app grants nothing.

| | |
|---|---|
| Service | `dzeroth.billing.v1.BillingService`, specified in [billing.proto](../../../proto/dzeroth/billing/v1/billing.proto) |
| Owns (Firestore) | `billingCustomers`, `billingCustomerOwners` |
| In the app | [premium](../../../app/lib/features/premium/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring) |

## Key files

| File | Role |
|---|---|
| `api.go`, `identity.go` | Interfaces, and the private customer id |
| `policy.go` | Who has which tier, and the one list of what Plus gives |
| `server.go` | Handlers |
| `provider_revenuecat.go`, `reconcile.go`, `paid_until.go`, `catalog.go` | Asking RevenueCat, and storing the verified answer |
| `webhook.go`, `signature.go`, `repo_webhook.go` | The signed webhook |
| `repo_firestore.go`, `repo_verification.go`, `erase_customer.go` | Storage, and erasing the customer at RevenueCat |

<details><summary>RPCs</summary>

- **BillingService**: GetMySubscription, GetAvailablePlans, EnsureBillingIdentity

</details>

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## How to extend

- **Something new for Plus:** add a field to `FeatureAvailability` and `Capabilities` in `policy.go`, set it in `LaunchFeatures`, and check it on the server where the action happens.

## Watch out

- A webhook is a hint to ask RevenueCat again. It never grants access.
- If the subscription cannot be verified, paid actions answer "try again". Do not treat that as "not paid".
- Never send a Firebase uid to the payment provider.

## See also

- [SUBSCRIPTIONS.md](../../../docs/design/SUBSCRIPTIONS.md)
- [PLUS_OPERATIONS.md](../../../docs/runbooks/PLUS_OPERATIONS.md)
