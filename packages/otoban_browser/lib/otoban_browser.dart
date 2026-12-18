/// Embeddable Fushi-derived Flutter browser component with multi-tab browsing,
/// Reader mode, and multi-select DOM media scanning for downstream Readers.
library;

export 'src/core/otoban_browser_feature.dart'
    show
        OtobanBrowserAction,
        OtobanBrowserActionPlacement,
        OtobanBrowserFeature,
        OtobanBrowserFeatureNotifier;
export 'src/core/otoban_browser_fullscreen.dart'
    show
        OtobanFullscreenDocumentGate,
        OtobanFullscreenDocumentVerdict,
        OtobanFullscreenFit,
        OtobanPageFullscreenReport,
        kOtobanIdleOrientations,
        otobanFullscreenOrientations,
        otobanFullscreenSplit,
        otobanFullscreenSplitVideoHeight;
export 'src/core/otoban_browser_scroll_collapse.dart'
    show kOtobanCollapseScrollThreshold;
export 'src/core/otoban_browser_sites.dart'
    show
        OtobanBrowserPreferences,
        OtobanBrowserSite,
        OtobanCustomSearchEngine,
        OtobanSearchEngine,
        OtobanSearchProvider,
        OtobanTabStyle,
        fillOtobanSearchTemplate,
        isValidOtobanSearchTemplate,
        kOtobanSearchPlaceholder,
        parseOtobanBrowserAddress,
        resolveOtobanBrowserInput;
export 'src/core/otoban_browser_store.dart'
    show
        OtobanBookmark,
        OtobanBrowserStore,
        OtobanClosedTab,
        OtobanDownload,
        OtobanDownloadState,
        OtobanHistoryEntry,
        OtobanSession,
        OtobanSessionTab;
export 'src/core/otoban_browser_strings.dart' show OtobanBrowserStrings;
export 'src/core/otoban_browser_suggestions.dart'
    show
        OtobanSuggestFetcher,
        OtobanSuggestion,
        OtobanSuggestionKind,
        OtobanSuggestionsController,
        mergeOtobanSuggestions,
        parseOpenSearchSuggestions,
        rankOtobanLocalSuggestions;
export 'src/core/otoban_browser_tab.dart'
    show OtobanBrowserTab, OtobanLoadError, OtobanLoadErrorKind;
export 'src/core/otoban_browser_tab_host.dart' show OtobanBrowserTabHost;
export 'src/core/otoban_browser_tabs_controller.dart'
    show
        OtobanErrorLogger,
        OtobanIncognitoDelegate,
        OtobanTabsController,
        kOtobanMaxLiveTabs,
        kOtobanSessionSaveDebounce;
export 'src/core/otoban_memory_browser_store.dart'
    show MemoryOtobanBrowserStore, normalizeOtobanSearchText;
export 'src/core/otoban_reader_mode_feature.dart'
    show
        OtobanReaderModeExtractor,
        OtobanReaderModeFeature,
        OtobanReaderNoticeCallback,
        kOtobanPageHtmlScript,
        otobanCssColor,
        otobanReaderThemeOf;
export 'src/core/otoban_site_settings.dart'
    show
        MemoryOtobanSiteSettingsStorage,
        OtobanPermissionDecision,
        OtobanSitePermission,
        OtobanSiteSettings,
        OtobanSiteSettingsStorage,
        decodeOtobanSitePermissions,
        encodeOtobanSitePermissions,
        kOtobanDefaultAllowedPermissions,
        otobanEffectiveDecision,
        otobanOriginOf;
export 'src/core/otoban_state_resource_scope.dart'
    show OtobanScopedRelease, OtobanStateResourceScope;
export 'src/media/otoban_media_models.dart'
    show
        OtobanMediaCollection,
        OtobanMediaItem,
        OtobanMediaRegion,
        OtobanMediaScanResult,
        OtobanMediaType,
        OtobanRejectedMedia,
        OtobanRejectedMediaReason;
export 'src/media/otoban_media_picker_sheet.dart'
    show
        OtobanMediaFilter,
        OtobanMediaPickerSheet,
        showOtobanMediaPickerSheet;
export 'src/media/otoban_media_scanner.dart'
    show
        OtobanCookieHeaderLookup,
        OtobanMediaScanOptions,
        OtobanMediaScanner,
        normalizeOtobanMediaScan,
        otobanCookieMatchesUri,
        otobanWebViewCookieLookup;
export 'src/media/otoban_media_scanner_script.dart'
    show kOtobanDomMediaScanScript, kOtobanMediaProbeBootScript;
export 'src/tab_view/otoban_adblock_wiring.dart'
    show
        OtobanAdblockCapability,
        OtobanAdblockDecision,
        OtobanAdblockPolicy,
        OtobanAdblockWiring,
        otobanCosmeticHideScript;
export 'src/tab_view/otoban_context_menu.dart'
    show
        OtobanContextMenuItem,
        OtobanHitTarget,
        otobanContextMenuItems,
        otobanHitTargetFromHitTest,
        otobanHitTargetFromJs,
        showOtobanContextMenuSheet;
export 'src/tab_view/otoban_load_errors.dart'
    show
        OtobanNavigationLog,
        classifyOtobanMainFrameError,
        isOtobanHttpErrorCandidate,
        isOtobanNavigableUrl,
        kOtobanBlankPageProbeScript,
        otobanLoadErrorKindOf,
        shouldShowOtobanHttpError;
export 'src/tab_view/otoban_page_scripts.dart'
    show
        OtobanFindResult,
        kOtobanContextMenuHandler,
        kOtobanContextMenuScript,
        kOtobanExitFullscreenScript,
        kOtobanFaviconScript,
        kOtobanFindClearScript,
        kOtobanFindInstallScript,
        kOtobanFullscreenHandler,
        kOtobanScrollHandler,
        kOtobanScrollScript,
        otobanFindRunScript,
        otobanFindStepScript,
        otobanFullscreenScript,
        parseOtobanFindResult;
export 'src/tab_view/otoban_page_settings.dart'
    show
        OtobanFullscreenZoomGuard,
        OtobanTextZoomMode,
        applyOtobanPageSettings,
        applyOtobanPageStyle,
        kOtobanFallbackDesktopUserAgent,
        kOtobanPageStyleScriptGroup,
        otobanDesktopModeSupported,
        otobanDesktopModeSupportedOn,
        otobanDesktopUserAgentFrom,
        otobanForceDarkScript,
        otobanPageStyleScript,
        otobanPageStyleUserScript,
        otobanTextZoomModeOn,
        otobanTextZoomScript,
        otobanUserAgentFor;
export 'src/tab_view/otoban_tab_view.dart'
    show OtobanTabView, OtobanTabWebViewBuilder;
export 'src/tab_view/otoban_visit_recorder.dart' show OtobanVisitRecorder;
export 'src/tab_view/otoban_webview_guards.dart'
    show
        OtobanActivation,
        OtobanDeclineNewWindowHook,
        OtobanEscapePermission,
        OtobanEscapeRequest,
        OtobanNewWindowVerdict,
        OtobanWebViewDeathGuard,
        declineOtobanNewWindow,
        kOtobanPayloadMaxDepth,
        kOtobanPayloadMediumMaxChars,
        kOtobanPayloadSmallMaxChars,
        kOtobanPayloadTinyMaxChars,
        limitOtobanPayload,
        otobanJavaScriptCanOpenWindowsAutomatically,
        otobanMayEscape,
        otobanNewWindowVerdict,
        otobanPayloadWithinLimit,
        otobanPlatformActivation,
        otobanPopupPermission;
export 'src/ui/otoban_address_bar.dart'
    show OtobanAddressBar, OtobanSuggestionsOverlay;
export 'src/ui/otoban_browser_controller.dart'
    show
        OtobanBrowserController,
        OtobanTabCommandDelegate,
        OtobanTabMediaScanRunner;
export 'src/ui/otoban_browser_data_sheets.dart'
    show showOtobanBookmarksDialog, showOtobanHistoryDialog;
export 'src/ui/otoban_browser_icons.dart'
    show
        OtobanBrowserIcon,
        OtobanBrowserIconBuilder,
        OtobanBrowserIconTheme;
export 'src/ui/otoban_browser_layout.dart'
    show
        OtobanAddressParts,
        OtobanBackStep,
        OtobanChromeLayout,
        OtobanCollapseState,
        OtobanShellLayout,
        OtobanTabOverflow,
        OtobanTabPresentation,
        kOtobanCompactBreakpoint,
        kOtobanCompactHeight,
        kOtobanSidebarTabMinWidth,
        kOtobanSidebarWidth,
        otobanAddressPartsOf,
        otobanBackStep,
        otobanCanCloseChildOnBack,
        otobanChromeLayoutFor,
        otobanLayoutFor,
        otobanNextCollapseState,
        otobanTabOverflowFor;
export 'src/ui/otoban_browser_widget.dart'
    show OtobanBrowser, OtobanBrowserState;
export 'src/ui/otoban_error_view.dart' show OtobanErrorView;
export 'src/ui/otoban_favicon.dart' show OtobanFavicon;
export 'src/ui/otoban_find_bar.dart' show OtobanFindBar;
export 'src/ui/otoban_menus.dart' show OtobanOverflowMenuButton;
export 'src/ui/otoban_tab_lists.dart'
    show OtobanTabCountButton, OtobanTabGrid, OtobanTabSidebar, OtobanTabStrip;
