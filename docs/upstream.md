# Fushi upstream inventory

This inventory records the source areas selected for the first filtered snapshot. It does not claim that the browser feature itself has been made host-independent. Otoban tracks source provenance by pinned commit and path mapping. It does not import Fushi's Git history.

## Snapshot inspected

- Repository: `https://github.com/hajisensai/Fushi`
- Branch: `develop`
- Revision: `996a89f00fa253ce66b11782d1eedd2bc67958f4`
- Inspection date: 2026-12-17

## Candidate source areas

| Upstream path | Candidate responsibility | Initial disposition |
| --- | --- | --- |
| `native/fushi_web_core/` | Rust web-content extraction and article model | Filter as an unchanged source snapshot, including its tests and fixtures |
| `packages/fushi_web_core/` | Dart FFI bindings for the Rust core | Filter together with its `fushi_failures` and `fushi_ffi_view` path dependencies |
| `packages/fushi_failures/` | Native-library error types used by the FFI package | Include as a required dependency |
| `packages/fushi_ffi_view/` | FFI memory views and native-library loading helpers | Include as a required dependency |
| `fushi/lib/src/web_browser/features/reader_mode/web_reader_mode_document.dart` | Reader article HTML and CSS construction | Adapted into `packages/otoban_reader_document`; tracked in `adapted_sources` |
| `fushi/lib/src/web_browser/tabs/*`, `tab_view/*`, `web_browser/*`, `webview/*`, `web_adblock/web_adblock_wiring.dart`, `media/manga/web/*`, `pages/.../fushi_web_browser_page.dart` | Decoupled browser controller, tab host, WebView shell, reader mode feature, and DOM media scanner | Adapted into `packages/otoban_browser`; tracked in `adapted_sources` with `required_symbols`, not copied into `upstream/fushi` |
| Coupled Fushi app providers, Riverpod UI, Toast, bookshelf/Anki/SRS/DRM players | Application-specific Fushi flows | Excluded from Otoban; documented in `docs/integration.md` |

## License review

The Fushi repository root contains a GPL-3.0 license. The selected Dart packages have no separate license files and are recorded as inheriting that repository-level declaration. `native/fushi_web_core/Cargo.toml` separately declares MPL-2.0 for that crate. The adapted reader document is recorded as GPL-3.0-derived. These declarations and notices are recorded in `upstream/fushi.json`. Whether that license mix is suitable for each downstream application remains unresolved.

Four real web-novel HTML samples from Syosetu, Kakuyomu, and JJWXC are excluded because they contain third-party text and page material. Their expectation cases are removed automatically when the snapshot is generated. Synthetic regression fixtures remain. The unrelated Dart-output recorder and Fushi-workspace-only analysis/build files are also excluded.

## Sync requirements

- Pin every imported upstream revision.
- Keep a machine-readable source-to-destination mapping, license inventory, exclusions, and local transformations.
- Preserve upstream names and provenance where practical so source changes can be matched during review.
- Make missing or renamed source symbols fail synchronization and CI.
- Keep Otoban-only host adapters outside the filtered upstream snapshot.
- Review upstream changes before advancing the pin. A passing filter check alone does not establish behavioral parity.

The current local checkout contains this filtered snapshot. Run `python3 tool/filter_fushi_sources.py sync --source /path/to/Fushi` to refresh it, `check` to verify it against the pinned revision without changing files, or `export-adapted --source /path/to/Fushi --output build/fushi_adapted` to materialize all upstream files referenced by `adapted_sources` for diffing during an upgrade. Synchronization preserves local `.dart_tool`, `target`, `build`, and `__pycache__` directories while replacing the source snapshot. The license compatibility decision remains open.
