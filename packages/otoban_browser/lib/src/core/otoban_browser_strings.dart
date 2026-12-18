import 'package:flutter/foundation.dart';

/// Host-overridable UI strings for [OtobanBrowser], decoupling Fushi's slang
/// localization bundle (`strings.g.dart`).
@immutable
class OtobanBrowserStrings {
  const OtobanBrowserStrings({
    this.browserTitle = 'Browser',
    this.searchHint = 'Search or enter URL',
    this.back = 'Back',
    this.forward = 'Forward',
    this.refresh = 'Refresh',
    this.close = 'Close',
    this.done = 'Done',
    this.retry = 'Retry',
    this.newTab = 'New tab',
    this.newIncognitoTab = 'New incognito tab',
    this.incognitoLabel = 'Incognito',
    this.closeTab = 'Close tab',
    this.closeOtherTabs = 'Close other tabs',
    this.reopenClosedTab = 'Reopen closed tab',
    this.tabsTitle = 'Tabs',
    this.tabsEmpty = 'No open tabs',
    this.sidebarToggle = 'Toggle sidebar',
    this.expandToolbar = 'Expand toolbar',
    this.bookmarksTitle = 'Bookmarks',
    this.bookmarkAdd = 'Add bookmark',
    this.bookmarkRemove = 'Remove bookmark',
    this.historyTitle = 'History',
    this.historyClear = 'Clear history',
    this.historyEmpty = 'No browsing history',
    this.bookmarksEmpty = 'No bookmarks',
    this.findHint = 'Find in page',
    this.findNone = '0/0',
    this.findPrevious = 'Previous match',
    this.findNext = 'Next match',
    this.findClose = 'Close find bar',
    this.copyLink = 'Copy link',
    this.copiedToClipboard = 'Copied to clipboard',
    this.openExternal = 'Open in external browser',
    this.openExternalFailed = 'Unable to open link externally',
    this.desktopSite = 'Desktop site',
    this.darkMode = 'Force dark web page',
    this.textSize = 'Text size',
    this.textSizeDecrease = 'Decrease text size',
    this.textSizeIncrease = 'Increase text size',
    this.tabStyle = 'Tab layout',
    this.tabStyleSidebar = 'Sidebar',
    this.tabStyleTop = 'Top bar',
    this.useTopTabs = 'Use top tab bar',
    this.useSidebarTabs = 'Use sidebar tabs',
    this.readerModeEnter = 'Reader mode',
    this.readerModeExit = 'Exit reader mode',
    this.readerModeFailed = 'Could not switch reader mode. Try again.',
    this.readerModeTimeout = 'Reader mode timed out. Try again.',
    this.readerModeEmpty = 'No readable article found on this page',
    this.scanMedia = 'Scan page media',
    this.scanMediaRunning = 'Scanning page media...',
    this.scanMediaTitle = 'Page Media',
    this.scanMediaEmpty = 'No directly deliverable images or videos found on this page.',
    this.scanMediaFailed = 'Failed to scan page media',
    this.scanMediaAllFilter = 'All',
    this.scanMediaImagesFilter = 'Images',
    this.scanMediaVideosFilter = 'Videos',
    this.scanMediaSelectAll = 'Select all',
    this.scanMediaClearSelection = 'Clear',
    this.scanMediaArticleFilter = 'Article',
    this.scanMediaOutsideFilter = 'Outside article',
    this.scanMediaUnknownFilter = 'Uncertain',
    this.scanMediaInvertSelection = 'Invert',
    this.scanMediaRangeHint =
        'Tap the first item, then long-press or Shift-click the last to apply the same selection.',
    this.downloadOnSend = 'Start downloading when sending',
    this.sendToReader = 'Send to Reader',
    this.skippedUnsupportedNotice =
        'Excluded unsupported streams that cannot be sent directly to Reader',
    this.rejectedReasonBlob =
        'blob: URLs are bound to the in-page session and cannot be sent directly',
    this.rejectedReasonMse =
        'MSE / segmented streams (MediaSource or DASH) cannot be sent directly',
    this.rejectedReasonDrm =
        'DRM-protected streams (EME) cannot be extracted or sent to Reader',
    this.rejectedReasonSummaryPrefix = 'Excluded',
    this.openNewTab = 'Open in new tab',
    this.openBackgroundTab = 'Open in background tab',
    this.openIncognitoTab = 'Open in incognito tab',
    this.openImageNewTab = 'Open image in new tab',
    this.copyImageUrl = 'Copy image URL',
    this.sendImageToReader = 'Send image to Reader',
    this.popupBlocked = 'Pop-up blocked',
    this.popupAllowAndOpen = 'Allow & open',
    this.permissionRemember = 'Remember for this site',
    this.permissionAllow = 'Allow',
    this.permissionBlock = 'Block',
    this.errorTitle = 'Page failed to load',
    this.errorOfflineTitle = 'You are offline',
    this.errorOfflineBody = 'Check your network connection and try again.',
    this.errorDnsTitle = 'Site cannot be reached',
    this.errorDnsBody = 'Server IP address could not be found.',
    this.errorConnectionTitle = 'Connection failed',
    this.errorConnectionBody = 'The server refused or reset the connection.',
    this.errorTimeoutTitle = 'Connection timed out',
    this.errorTimeoutBody = 'The page took too long to respond.',
    this.errorCertificateTitle = 'Your connection is not private',
    this.errorCertificateBody = 'The site security certificate could not be verified.',
    this.errorResponseTitle = 'Invalid server response',
    this.errorResponseBody = 'The server sent an unexpected or empty response.',
    this.errorRedirectTitle = 'Too many redirects',
    this.errorRedirectBody = 'This page redirected too many times.',
    this.errorGenericBody = 'An error occurred while loading this page.',
    this.errorDetailsShow = 'Show technical details',
    this.errorDetailsHide = 'Hide technical details',
  });

  final String browserTitle;
  final String searchHint;
  final String back;
  final String forward;
  final String refresh;
  final String close;
  final String done;
  final String retry;
  final String newTab;
  final String newIncognitoTab;
  final String incognitoLabel;
  final String closeTab;
  final String closeOtherTabs;
  final String reopenClosedTab;
  final String tabsTitle;
  final String tabsEmpty;
  final String sidebarToggle;
  final String expandToolbar;
  final String bookmarksTitle;
  final String bookmarkAdd;
  final String bookmarkRemove;
  final String historyTitle;
  final String historyClear;
  final String historyEmpty;
  final String bookmarksEmpty;
  final String findHint;
  final String findNone;
  final String findPrevious;
  final String findNext;
  final String findClose;
  final String copyLink;
  final String copiedToClipboard;
  final String openExternal;
  final String openExternalFailed;
  final String desktopSite;
  final String darkMode;
  final String textSize;
  final String textSizeDecrease;
  final String textSizeIncrease;
  final String tabStyle;
  final String tabStyleSidebar;
  final String tabStyleTop;
  final String useTopTabs;
  final String useSidebarTabs;
  final String readerModeEnter;
  final String readerModeExit;
  final String readerModeFailed;
  final String readerModeTimeout;
  final String readerModeEmpty;
  final String scanMedia;
  final String scanMediaRunning;
  final String scanMediaTitle;
  final String scanMediaEmpty;
  final String scanMediaFailed;
  final String scanMediaAllFilter;
  final String scanMediaImagesFilter;
  final String scanMediaVideosFilter;
  final String scanMediaSelectAll;
  final String scanMediaClearSelection;
  final String scanMediaArticleFilter;
  final String scanMediaOutsideFilter;
  final String scanMediaUnknownFilter;
  final String scanMediaInvertSelection;
  final String scanMediaRangeHint;
  final String downloadOnSend;
  final String sendToReader;
  final String skippedUnsupportedNotice;
  final String rejectedReasonBlob;
  final String rejectedReasonMse;
  final String rejectedReasonDrm;
  final String rejectedReasonSummaryPrefix;
  final String openNewTab;
  final String openBackgroundTab;
  final String openIncognitoTab;
  final String openImageNewTab;
  final String copyImageUrl;
  final String sendImageToReader;
  final String popupBlocked;
  final String popupAllowAndOpen;
  final String permissionRemember;
  final String permissionAllow;
  final String permissionBlock;
  final String errorTitle;
  final String errorOfflineTitle;
  final String errorOfflineBody;
  final String errorDnsTitle;
  final String errorDnsBody;
  final String errorConnectionTitle;
  final String errorConnectionBody;
  final String errorTimeoutTitle;
  final String errorTimeoutBody;
  final String errorCertificateTitle;
  final String errorCertificateBody;
  final String errorResponseTitle;
  final String errorResponseBody;
  final String errorRedirectTitle;
  final String errorRedirectBody;
  final String errorGenericBody;
  final String errorDetailsShow;
  final String errorDetailsHide;

  String tabCountLabel(int count) => '$tabsTitle ($count)';
  String errorHttpBody(int code) => 'HTTP error $code';
  String permissionRequestTitle(String site, String what) =>
      '$site wants to access $what';
  String sendToReaderWithCount(int count) => '$sendToReader ($count)';
  String skippedUnsupportedWithCount(int count) =>
      '$skippedUnsupportedNotice ($count)';
  String rejectedMediaReasonLabel(String code) => switch (code) {
    'blobUrl' => rejectedReasonBlob,
    'mseStream' => rejectedReasonMse,
    'drmEncrypted' => rejectedReasonDrm,
    _ => skippedUnsupportedNotice,
  };
}
