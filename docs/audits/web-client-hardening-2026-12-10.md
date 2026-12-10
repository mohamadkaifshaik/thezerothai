# Client security pass and web bundle size (2026-12-10)

Roadmap item P2-6 (Phase 6). Main at the time of writing: after #1234.

## 1. Client security pass

### Storage

| What | Where | Finding |
|---|---|---|
| App cache (timelines, profiles, notifications, conversations and messages, settings) | drift (`AppDatabase`): sqlite on device, `sqlite3.wasm` in the browser, in-memory fallback | Owned by one account. `claimCacheFor(uid)` stamps the owner and wipes the cache when a different or unknown account arrives. Writes carry the session epoch, so a late response of a signed-out user is dropped. No change needed. |
| Encrypted-chat keys and state (MLS) | `SecureVault`, encrypted with `VaultCipher` (Android keystore key; on web a non-extractable WebCrypto key in IndexedDB) | Plaintext never goes to the general cache. Decrypted text is never copied to the clipboard without a security read (`e2ee_ui_guard_test`). No change needed. |
| Firebase sign-in session | Firebase Auth SDK (IndexedDB on web) | Emulator builds now forget it before start-up (#1234), so a local build never checks a session against the real Identity Toolkit. |
| `SharedPreferences`, `FlutterSecureStorage`, `localStorage` | Not used by app code | The only `localStorage` and `sessionStorage` access is the emulator-session cleanup above. |

### Logs and crash reports

- App code has no `print`. `debugPrint` is used only by the debug-only `Logger.root` listener (`bootstrap.dart`) and by telemetry under `kDebugMode`. Release builds print nothing.
- No log line includes a token, an email address or a password. The one auth-adjacent log, "App Check token fetch failed", prints the error, not the token.
- Crash reports send the type and stack. They send a message only for allowlisted types, after `CrashScrubber` and cut to 200 characters (`crash_payload.dart`).
- No secrets are in the client. Firebase web API keys and RevenueCat public keys are public by design.

### Web response headers (`firebase.json`)

Already set: `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: strict-origin-when-cross-origin`, and a strict `Content-Security-Policy` (hashed inline scripts, `object-src 'none'`, `base-uri 'self'`).

Added in this change:

- `Strict-Transport-Security: max-age=31536000`. `includeSubDomains` is left off on purpose, so a custom domain's other subdomains are not affected.
- `Permissions-Policy` turns off browser features the web app never uses: `geolocation`, `usb`, `serial`, `hid`, `bluetooth`, `midi` and `display-capture`. Camera, microphone and payment keep the browser's defaults, because the image picker, video and the RevenueCat web paywall may rely on them.

## 2. Web bundle size (release build, `flutter build web --release`)

Sizes are raw and gzip -6, as a server would compress them.

### First load (what a visitor downloads before the first frame)

| Part | Raw | gzip |
|---|---|---|
| `main.dart.js` | 12.1 MB | 3.3 MB |
| CanvasKit (`chromium/canvaskit.wasm` + `.js`, from the gstatic CDN) | 5.4 MB | 2.1 MB |
| Fonts in the manifest, all loaded at start | 2.4 MB | 1.3 MB |
| `sqlite3.wasm` + `drift_worker.js` (the cache) | 1.1 MB | 0.5 MB |
| **Total (app + engine)** | **~21 MB** | **~7.2 MB** |

The Firebase JS SDK scripts (from gstatic) come on top.

Fonts in detail, gzipped: Inter 448 KB, Inter Italic 488 KB, Plus Jakarta Sans 77 KB and its italic 85 KB, Roboto 88 KB (#1232), Courier Prime 34 KB, Abril Fatface 29 KB, Material Icons 20 KB (tree-shaken).

### Loaded later or never by default

- `ffmpeg/ffmpeg-core.wasm`: 31 MB raw, 10 MB gzip. Loaded only when a video is processed.
- The other CanvasKit and Skwasm variants (`canvaskit.wasm`, `skwasm*.wasm`, `wimp.wasm`) and their `.js.symbols`. The browser loads one variant.
- `assets/NOTICES`: 1.5 MB raw. Loaded only by the licenses page.
- `purchases_js_hybrid_mappings.js`: 1 MB raw. RevenueCat web.
- Landing page images: three JPEGs of 430-480 KB each, on the static landing page only.

### Recommendations (not done here)

1. **Deferred loading for `main.dart.js`** gives the largest saving. The photo editor, the article editor, Creator Studio, the encrypted-chat pipeline and video could each be a `deferred as` import, so the first load fetches only the feed and the shell. Expect 30-50 % off the 3.3 MB, depending on the split. This needs a route-level loading state, so it is a feature-sized change.
2. **Load the two editor fonts on demand.** Courier Prime and Abril Fatface (63 KB gzip) are used only by the photo editor's text layers. Flutter web loads every manifest font at start; a `FontLoader` when the editor opens would avoid that.
3. **Landing images as WebP or AVIF.** This would save about 60 % of 1.4 MB on the landing page.
4. **Inter Italic** (488 KB gzip) is the largest font. If italics are rare in the UI, a synthetic italic or an on-demand load would save most of it. Check with design first.
