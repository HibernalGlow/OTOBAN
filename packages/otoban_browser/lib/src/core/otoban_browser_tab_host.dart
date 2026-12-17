import 'otoban_browser_feature.dart';
import 'otoban_browser_sites.dart';
import 'otoban_browser_store.dart';
import 'otoban_browser_strings.dart';
import 'otoban_browser_tab.dart';
import 'otoban_site_settings.dart';

/// Host contract provided by [OtobanBrowser] to each [OtobanTabView], adapted
/// from Fushi's WebBrowserTabHost without Fushi AppModel coupling.
abstract interface class OtobanBrowserTabHost {
  OtobanBrowserStore get store;
  OtobanBrowserPreferences get preferences;
  OtobanSiteSettings get siteSettings;
  OtobanBrowserStrings get strings;
  List<OtobanBrowserFeature> get features;

  OtobanBrowserTab openTab(
    Uri? url, {
    String? openerId,
    int? windowId,
    bool incognito = false,
    bool activate = true,
  });

  void closeTab(OtobanBrowserTab tab);
  bool isActive(OtobanBrowserTab tab);

  void onContentScrolled(
    OtobanBrowserTab tab, {
    required int y,
    required int dy,
  });

  void onFullscreenChanged(OtobanBrowserTab tab, {required bool fullscreen});

  void showNotice(String message, {bool isError = false, bool isWarning = false});
}
