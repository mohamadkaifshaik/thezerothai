# API contract

The shape of every call between the app and the server, as protocol buffers. The code on both sides is generated from here.

| Path | What it is |
|---|---|
| `dzeroth/<pkg>/v1/<pkg>.proto` | One package per capability, with the same name as its backend module |
| `dzeroth/moderation/v1/challenges.proto` | The second service of `moderation` |
| `dzeroth/common/v1/common.proto` | Shared types: users in lists, media, `ErrorReason`, `ErrorDetail` |
| `dzeroth/common/v1/options.proto` | The `user_ref` option, which marks fields that hold a user id |
| `buf.yaml`, `buf.gen.yaml` | Lint and compatibility rules; the pinned code generators |

**The comments are the spec.** The header of each file states behaviour, limits, errors, flags and paging rules. Read it
before the code, and change it together with the code.

## Change the contract

1. Edit the `.proto` file, comments included.
2. From the repository root, run `make proto`. It checks the style, checks that old apps still work, and generates the code.
3. Commit the changes in `backend/gen` and `app/lib/gen` in the same pull request. CI fails if they do not match.

## Rules

- Apps that are already installed keep calling the old shape. Never change the type, number or meaning of a field. To remove
  one, reserve both its number and its name.
- A read has `option idempotency_level = NO_SIDE_EFFECTS`. Without it, read-only mode blocks the call.
- A call that changes something takes `idempotency_key`.
- A list takes `page_size` and `page_token`.
- Every field with a user id has the `user_ref` option. A test in `backend/pkg/platform/userref` checks this.

All steps for a new RPC: [development.md](../docs/guides/development.md#add-an-rpc-end-to-end).
