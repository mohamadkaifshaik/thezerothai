# shared

Widgets and helpers that more than one feature uses. No screens, and no calls to the server.

| Folder | What is in it |
|---|---|
| `widgets/primitives/` | The app's own buttons, inputs, dialogs, lists and empty states. **Use these instead of the Material ones.** |
| `widgets/post/card/` | The post card and its parts. Every feed uses it. |
| `widgets/post/media/` | Photos and videos inside a post, playing by itself, picture in picture |
| `widgets/post/menus/`, `widgets/post/gates/` | The menu of a post, polls, sharing; what shows instead of a post you may not see |
| `widgets/post/link_preview/`, `widgets/post/pending/` | Link previews; the row of a post that is still being sent |
| `widgets/user/` | People: rows, the follow button, badges |
| `widgets/speech/` | Speech to text: the view of its steps, the language and setup sheets, the dictation button, its translation with Google's badge, every text it says |
| `media/` | Signed picture links that expire, their cache keys, loading ahead |
| `format/` | Dates, counts, one-line text, and error texts that many screens share |

The frame of the app (bars, rail, page layout) is not here. It is in [core/widgets](../core/README.md).

## Dependencies

The post card uses state from several features (`posts`, `engagement`, `media`, `stories`, `graph`, ...), because it shows all
of them. The primitives use no feature,
except `mobile_data_warning_sheet.dart` and `pin_to_home.dart`. `widgets/speech/` reads the flags (`onboarding`) and whether
this is mobile data (`settings`).

## Extension points

- **A new part of the post card:** a file in `widgets/post/card/`, placed in `post_card.dart`. It shows in every feed, so hide it
  when its flag is off, and look at the picture tests in `app/test/looks`.
- **Speech in a new place:** `SpeechFlowView` for a recording, `DictationButton` for a field. Both draw nothing where there is no
  speech to text ([ON_DEVICE_SPEECH.md](../../../docs/design/ON_DEVICE_SPEECH.md#extend-it)).
- **A new primitive:** only when a second screen needs it. Take colours and spacing from `core/theme`.

## Watch out

- `shared_parts_guard_test.dart` counts the raw Material parts still in use. The number may only go down.
- The colour of a button has a meaning: teal for the main action of a page, navy for an action inside a row or card.
- Media links expire. Use the helpers in `media/`, and never store a link.
