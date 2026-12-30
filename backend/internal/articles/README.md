# articles

Long-form articles: drafts, publishing and editing. The feed shows a short preview; the body is read separately, with its own check.

| | |
|---|---|
| Service | `dzeroth.articles.v1.ArticleService`, specified in [articles.proto](../../../proto/dzeroth/articles/v1/articles.proto) |
| Owns (Firestore) | `articles` |
| Feature flags named here | `article_images` |
| In the app | [articles](../../../app/lib/features/articles/README.md) |
| Used by | [apiserver](../apiserver/README.md) (wiring), `cmd/opsctl` |

## Key files

| File | Role |
|---|---|
| `api.go` | Interfaces, and the errors |
| `content.go` | The structure of an article body and its limits |
| `service.go`, `list_cursor.go` | Handlers and rules: save, list, publish, delete |
| `publication.go`, `update.go` | Publishing and editing, joined to the post's transaction |
| `repo.go`, `repo_media_holds.go`, `backfill_excerpt.go` | Storage, and which pictures drafts still need |
| `post_delete_job.go`, `lifecycle.go` | Clean-up after the post is deleted, erasure and export |

<details><summary>RPCs</summary>

- **ArticleService**: GetArticle, ListArticles, SaveArticle, DeleteArticle, PublishArticle, UpdateArticle

</details>

## Dependencies

- [posts](../posts/README.md): the post that carries the article, and who may see it

## How to extend

- **A new kind of block:** `content.go` with its limits, then the app's `domain/article.dart`, `presentation/editor/` and `presentation/reader/`.

## Watch out

- A published article is a post plus a body. Both are written in one transaction.
- Publishing needs Plus, and the server checks it.
- This module has no `server.go`: `service.go` holds the handlers.

## See also

- [ARTICLES.md](../../../docs/design/ARTICLES.md)
