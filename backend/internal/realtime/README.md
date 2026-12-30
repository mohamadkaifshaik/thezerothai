# realtime

A WebSocket hub that tells devices "something new is there", shows typing and presence. **Built but off** (`REALTIME_WS`), and no client uses it: delivery is by push and polling.

| | |
|---|---|
| Used by | [apiserver](../apiserver/README.md) (wiring) |

## Key files

| File | Role |
|---|---|
| `hub.go` | All of it: connections, tickets, and the Pub/Sub bridge between instances |

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## Watch out

- It carries hints, never content.
- Its state is in memory only.

## See also

- `service_realtime.go` in [messaging](../messaging/README.md) issues the tickets
