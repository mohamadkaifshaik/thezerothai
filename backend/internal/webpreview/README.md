# webpreview

Web pages and social cards for shared links, drawn on the server for people who are signed out and for crawlers.

| | |
|---|---|
| Feature flags named here | `web_preview` |
| Used by | [apiserver](../apiserver/README.md) (wiring) |

## Key files

| File | Role |
|---|---|
| `types.go` | What each page may show, and one reader interface per kind of page |
| `handler.go`, `meta.go`, `templates.go` | Routes, titles and descriptions, the HTML templates |
| `ogimage.go`, `ogshape.go` | The 1200 x 630 picture, with the fonts for Indian scripts |
| `templates`, `fonts` | Files built into the binary |

## Dependencies

None of the other modules. It uses only `pkg/platform`.

## How to extend

- **A new public page:** a reader interface in `types.go`, a template, its adapter in `internal/apiserver/webpreview_wiring.go`, the route in `publicRoutes` (`internal/apiserver/routes.go`) and a rewrite in the root `firebase.json`.

## Watch out

- This package never receives a user id. Its types have no field for one.
- When in doubt, answer 404: private, hidden, inactive and missing look the same.
