# Firebase rules and indexes

| File | What it is |
|---|---|
| `firestore.rules`, `storage.rules` | Refuse everything. Only the API touches the data, and these rules do not apply to it. |
| `firestore.indexes.json` | Composite indexes, and the fields that are not indexed on their own |
| `field-overrides.ack` | A hash of the second part, so that changing it is always a deliberate step |

The root `firebase.json` points here. It also holds Hosting (rewrites, security headers) and the emulator ports.

## Add an index

1. Add it to `firestore.indexes.json`. The tests in
   [firestoreindexes](../backend/internal/firestoreindexes/README.md) tell you when a query lacks one.
2. If you changed `fieldOverrides`, CI prints a new hash. Put it in `field-overrides.ack` only after you made sure that neither
   the running version nor the one before it needs the old index: such a change can remove an index.
3. Roll out the index before the code that needs it. The release scripts wait until it is ready.

## Watch out

- The emulator does not enforce indexes. A missing one shows only on a real project.
- The rules must stay closed. `backend/e2e/client_rules_test.go` and a release check refuse anything else.
- The owner reviews both files with indexes (see `.github/CODEOWNERS`).
