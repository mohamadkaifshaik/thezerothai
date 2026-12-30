# Shared test data

Rules that exist in more than one language are tested against the same file here. If the app and the server disagree, one of
the tests fails.

| File | Rule | Read by |
|---|---|---|
| `post_text_grammar.json` | Mentions, hashtags and links in a post | Go `posts/text`, `messaging`; Dart `posts`, `search` |
| `poll_rules.json` | What a poll may look like | Go `posts`; Dart `posts` |
| `search_query_grammar.json` | How a search query is read | Go `search`; Dart `search` |
| [profile_text/](profile_text/README.md) | Display name, bio, location, website and other one-line fields | Go `identity`; Dart `profile`, `lists`, `shared/format` |
| `location/area_rules.json` | Finding an area by name | Go `location`; Dart `location` |
| `gif_strip.json` | Removing metadata from a GIF | Go `media`; Dart `media` |
| `report_payload_decode.json` | Reading a reported encrypted message | Go `moderation`; Dart `messages` |
| `e2ee/derivations-v1.json` | Ids that both sides derive for encrypted chats | Go `messaging`; Dart `core/crypto` |
| `mls/vectors-v1.json`, `mls/vectors-v2.json` | A recorded encrypted conversation, in the old and the current cipher suite | Rust `crypto`; Go `messaging`; Dart integration tests |

To change a rule, change this file first, then both sides. Data that only one side needs belongs in that package's own
`testdata/`.

A change here turns on every CI job.
