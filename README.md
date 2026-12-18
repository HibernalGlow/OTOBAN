# Otoban

Otoban is a home for reusable web-content and media-playback capabilities derived from Fushi and adapted for independent Flutter hosts such as Venire and Ptilo.

## Packages

- `packages/otoban_web_core`: thin Dart wrapper re-exporting Fushi's native article extraction FFI package.
- `packages/otoban_reader_document`: Reader-mode article HTML/CSS builder and minimum-length/URL gates adapted from Fushi.
- `packages/otoban_browser`: embeddable Flutter WebView browser (`OtobanBrowser`) adapted from Fushi's `tabs/`, `tab_view/`, `web_browser/`, and media scanner layers, decoupled from Fushi app providers, Riverpod `WidgetRef`, `FushiToast`, localization codegen, and bookshelf persistence.
- `packages/fushi_video_player`: standalone Fushi video playback contracts, recovery, seek tracking, playable-end fix, jump history, and `media_kit`-based live controller port (consolidated from `HibernalGlow/playback-kit`).

See [docs/integration.md](docs/integration.md) for the `OtobanBrowser` / `OtobanMediaCollection` embedding contract and excluded Fushi features, and [docs/upstream.md](docs/upstream.md) for pinned Fushi snapshot verification.

## Initial scope

- Web article extraction and metadata from the `fushi_web_core` Rust crate.
- Reader-mode document construction, including article HTML and presentation CSS.
- An embeddable Flutter browser (`OtobanBrowser`) with navigation, tabs, find-in-page, error views, reader mode, and DOM media extraction.
- A shared media extraction model (`OtobanMediaCollection` / `OtobanMediaItem`) carrying image and directly playable video candidates into downstream Reader flows while rejecting `blob:` / MSE / DRM streams.

The novel and EPUB reading engine is outside the initial scope. Venire tracks that capability separately through its novel-reader architecture.

## Upstream relationship

Fushi remains the upstream source. `upstream/fushi.json` pins a filtered snapshot and `tool/filter_fushi_sources.py` refreshes or verifies it. Host-specific browser state, navigation, UI, and persistence will be adapted behind Otoban interfaces rather than copied from Fushi's application layer.

The filtered snapshot contains Fushi's web-content Rust crate and its Dart FFI package with direct helper packages. The reader-mode document builder is adapted into `packages/otoban_reader_document`. The coupled Fushi WebView feature is excluded. Real third-party novel HTML samples are removed by the filter, while synthetic regression fixtures remain.

The Fushi repository root is GPL-3.0 and `native/fushi_web_core` declares MPL-2.0. The manifest records path-level license evidence and adapted-source provenance. License compatibility for downstream applications still needs an explicit decision.

Otoban records Fushi provenance by pinned commit, selected paths, exclusions, and local transformations. It does not copy Fushi's Git history into this repository.
