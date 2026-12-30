# waitlist

Email signups from the landing page, before the apps are in the stores.

| | |
|---|---|
| Owns (Firestore) | `waitlist` |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `waitlist.go` | The model and the interfaces |
| `handler.go` | The public `POST /waitlist` route and its limits |
| `firestore.go`, `memory.go` | Storage, and an in-memory version for tests |

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## Watch out

- This is one of the few routes with no sign-in. It returns nothing that is stored.
- An entry is never linked to an account.

## See also

- [WAITLIST_LAUNCH.md](../../../docs/runbooks/WAITLIST_LAUNCH.md)
- `app/web/landing.html`: the form
