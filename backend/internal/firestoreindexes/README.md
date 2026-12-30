# firestoreindexes

Tests only. They compare the Firestore queries in the Go code with
[firebase/firestore.indexes.json](../../../firebase/firestore.indexes.json).

They exist because the emulator does not enforce indexes: a query without one passes every other test and fails on a real
project.

| File | Checks |
|---|---|
| `query_shape_test.go`, `query_steps_test.go`, `id_order_test.go` | finds the queries in the source and checks that each has an index |
| the others | one area each: the fields that must, or must not, be indexed |

When a test fails after you added a query, add the index to `firestore.indexes.json`. The owner reviews that file.
