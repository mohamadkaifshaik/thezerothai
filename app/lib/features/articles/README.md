# articles

Long-form articles: the library, the editor and the reader.

| | |
|---|---|
| Backend | [articles](../../../../backend/internal/articles/README.md), [posts](../../../../backend/internal/posts/README.md) |
| Feature flags named here | `article_images` |
| Uses features | [posts](../posts/README.md), [media](../media/README.md), [engagement](../engagement/README.md), [graph](../graph/README.md), [moderation](../moderation/README.md), [timeline](../timeline/README.md), [beacons](../beacons/README.md), [stories](../stories/README.md), [rankings](../rankings/README.md), [onboarding](../onboarding/README.md), [premium](../premium/README.md), [profile](../profile/README.md) |
| Used by | `lib/app`, `lib/core` |
| Tests | `app/test/features/articles/` |

## Key files

| Path | Role |
|---|---|
| `presentation/articles_screen.dart`, `presentation/articles_layout.dart` | The screen for all three, and its frame. The files in the folders below are `part`s of this one library. |
| `presentation/article_error_messages.dart` | What a failed load, save or publish says |
| `presentation/editor` | Writing: blocks, toolbar, links, saving by itself, publishing, updating, leaving safely |
| `presentation/reader` | Reading: the page, its actions, the replies, and the preview of a draft |
| `presentation/library` | Drafts and published articles |
| `presentation/widgets`, `presentation/unload` | Pictures and placeholders; the browser's warning before closing a tab |
| `data` | The server repository, and a copy of drafts on the device |
| `domain` | The article as blocks, and the repository interface |

<details><summary>RPCs it calls</summary>

- **ArticleService**: deleteArticle, getArticle, listArticles, publishArticle, saveArticle, updateArticle

</details>

## How to extend

- **A new kind of block:** `domain/article.dart`, then `articles_block_editors.dart` and `articles_reader.dart`. The server checks blocks too.

## Watch out

- A new file in `editor/`, `reader/` or `library/` starts with `part of '../articles_screen.dart';` and must be listed there.
- The screen says "Saved" only after the server answered.
- Publishing needs Plus.

## See also

- [ARTICLES.md](../../../../docs/design/ARTICLES.md)
