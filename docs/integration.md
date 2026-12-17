# Otoban Browser Integration Guide

## Packages & Path Dependencies

Otoban (`publish_to: none`, Dart workspace root) exposes three packages:

- `packages/otoban_browser` (`otoban_browser`): Embeddable Flutter WebView browser widget (`OtobanBrowser`), `OtobanBrowserController`, tabs/history/bookmarks/site permissions, DOM media scanner, and multi-select picker sheet. Depends on `flutter`, `flutter_inappwebview: ^6.1.5`, `otoban_web_core`, and `otoban_reader_document`.
- `packages/otoban_reader_document` (`otoban_reader_document`): Reader-mode article HTML/CSS builder.
- `packages/otoban_web_core` (`otoban_web_core`): FFI wrapper over Fushi's Rust `fushi_web_core` extraction crate (requires compiled native shared library on target platforms when running native extraction).

Until Ptilo adds a direct `path` dependency to `packages/otoban_browser`, keep Ptilo behind a host-owned browser adapter interface and mirror the DTO fields below.

## Widget Entry & Navigation API

```dart
import 'package:otoban_browser/otoban_browser.dart';

OtobanBrowser(
  initialUrl: Uri.parse('https://example.org/'),
  onSendToReader: (OtobanMediaCollection collection) {
    // Open host Reader / detail view using `collection.items`.
    // When closing Reader / detail view, release volatile session headers:
    // collection.release();
  },
)
```

Optional integration parameters on `OtobanBrowser`:

- `controller` (`OtobanBrowserController?`): Programmatic control (`navigateTo`, `submitInput`, `goBack`, `goForward`, `reload`, `stopLoading`, `openTab`, `closeTab`, `scanActiveTabMedia`).
- `store` (`OtobanBrowserStore?`): Defaults to `MemoryOtobanBrowserStore`.
- `preferences` (`OtobanBrowserPreferences?`) and `siteSettings` (`OtobanSiteSettings?`).
- `strings` (`OtobanBrowserStrings`): Localizable strings replacing Fushi's generated `slang` translations.
- `adblockPolicy` (`OtobanAdblockPolicy?`): Host content-blocking hook (requests & cosmetic CSS scripts).
- `cookieHeaderLookup` (`Future<String?> Function(Uri mediaUri)?`): Optional domain-scoped cookie lookup override (defaults to `otobanWebViewCookieLookup` using `CookieManager.instance()` on non-incognito tabs).
- `customNewWindowDecline` / `incognitoDelegate` / `incognitoEnvironment` / `regularEnvironment`: Hooks for hosts using custom `flutter_inappwebview` platform features.
- `onOpenExternalUrl`, `onDownloadRequest`, `onRequestExitBrowser`.
- `webViewBuilder`: Test seam to mount `OtobanBrowser` without live platform WebViews.

## Media Scan DTO & Credential Boundary

Tapping the toolbar's Scan Media button runs DOM scanning on currently rendered images (`<img>`, `<picture>`) and directly playable videos (`<video>`, `<source>`), opens a multi-select sheet (`OtobanMediaPickerSheet`), and passes the user's chosen `OtobanMediaCollection` to `onSendToReader`.

DTO types:

- `OtobanMediaType`: `image`, `video`
- `OtobanMediaItem`:
  - `Uri uri`
  - `OtobanMediaType type`
  - `Uri pageUri`
  - `String pageTitle`
  - `Uri? poster`
  - `Uri? referer`
  - `Map<String, String> headers` (contains `Referer`, `User-Agent`, and domain-matching `Cookie` only)
  - `int? width`, `int? height`, `double? durationSeconds`, `String? mimeType`, `String? label`
  - `bool get isReleased`, `void release()`
- `OtobanMediaCollection`:
  - `Uri pageUri`, `String pageTitle`, `Uri? referer`
  - `Map<String, String> headers` (non-cookie shared headers such as `Referer` and `User-Agent`; never includes `Cookie`)
  - `List<OtobanMediaItem> items` (`images`, `videos`, `length`, `isEmpty`, `isNotEmpty`)
  - `bool get isReleased`, `void release()`

Security and privacy guarantees implemented in `otoban_browser`:

1. **`blob:` / MSE / DRM rejection + user feedback**: `blob:`, `mediastream:`, `MediaSource` / `ManagedMediaSource` / `srcObject`, `.mpd` / `application/dash+xml`, and EME/DRM (`setMediaKeys`, `encrypted` event) streams are never returned in `OtobanMediaCollection.items`. The picker displays explicit per-item exclusion reasons to the user even when zero deliverable items remain.
2. **Domain-scoped in-memory Cookies**: Cookies are read only per `OtobanMediaItem.uri` matching domain/path/secure/expiry rules (`otobanCookieMatchesUri` / `otobanWebViewCookieLookup`), never copied from `pageUri` onto cross-domain media URLs, and never attached to `OtobanMediaCollection.headers` or incognito tabs.
3. **Volatile session lifecycle**: `User-Agent`, `Referer`, and domain `Cookie` headers are omitted from `toJson()` and `toString()`, never written to bookmarks, history, downloads, sessions, preferences, or logs, and cleared via `release()` on picker dismissal, for unselected items, or when the downstream Reader/detail host closes.

## Excluded / Missing Fushi Features

Because Otoban targets host-neutral Flutter embedding on standard pub.dev `flutter_inappwebview: ^6.1.5`, the following upstream Fushi application features are excluded:

- Fushi Riverpod (`AppModel`, `WidgetRef`), `FushiToast`, `slang` localization codegen, `fushi_skin`, `material_ui`, and `liquid_glass_widgets`.
- Bookshelf persistence, manga/novel auto-follow, chapter prefetch/import, offline EPUB/comic library writing.
- SRS card lookup (`SrsCardLookup`), subtitle overlay/video-word mining (`web_video_subtitle_media`, `web_video_glue.js`, Anki export).
- Native Rust `AdblockService` singleton / platform content rule installer channel (`FushiContentRuleLists`; replaced by the host-injectable `OtobanAdblockPolicy`).
- Patched `flutter_inappwebview` plugin fork APIs (`AndroidWebViewProfile` multi-profile incognito isolation, `WindowsInAppWebViewController.declineNewWindow`, Android WebView APK downloader/installer; exposed as optional delegate hooks instead).
- Embedded Fushi video player handoff (`PlayInFushiFeature` / native VLC-mpv player).

## Upstream Sync Workflow

From repository root, verify against a pinned Fushi checkout:

```bash
python3 tool/filter_fushi_sources.py check --source /path/to/Fushi
python3 tool/filter_fushi_sources.py sync --source /path/to/Fushi
python3 tool/filter_fushi_sources.py export-adapted --source /path/to/Fushi --output build/fushi_adapted
```
