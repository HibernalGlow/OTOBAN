/// Otoban entry point for the filtered Fushi web-content core.
///
/// The initial facade keeps the upstream API intact while host-independent
/// Otoban contracts are established. New application code should import this
/// library instead of depending on the filtered package directly.
library;

export 'package:fushi_web_core/fushi_web_core.dart'
    show
        WebArticle,
        WebArticleExtractor,
        WebNovelSession,
        WebNovelIngest,
        WebNovelIngestStatus,
        WebNovelSnapshot,
        FushiWebCoreLibrary,
        NativeLibraryUnavailableError,
        kWebArticleImagePlaceholderPrefix;
