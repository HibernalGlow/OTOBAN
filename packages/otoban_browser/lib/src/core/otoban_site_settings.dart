import 'dart:convert';

/// Per-origin permission types adapted from Fushi's WebBrowserSiteSettings.
enum OtobanSitePermission {
  camera,
  microphone,
  geolocation,
  notifications,
  clipboard,
  protectedContent,
  autoplay,
  popups,
}

const Set<OtobanSitePermission> kOtobanDefaultAllowedPermissions =
    <OtobanSitePermission>{OtobanSitePermission.protectedContent};

enum OtobanPermissionDecision { ask, allow, block }

OtobanPermissionDecision otobanEffectiveDecision(
  OtobanSitePermission permission,
  OtobanPermissionDecision remembered,
) =>
    remembered == OtobanPermissionDecision.ask &&
        kOtobanDefaultAllowedPermissions.contains(permission)
    ? OtobanPermissionDecision.allow
    : remembered;

String? otobanOriginOf(Uri url) {
  if ((url.scheme != 'http' && url.scheme != 'https') || url.host.isEmpty) {
    return null;
  }
  final String host = url.host.toLowerCase();
  final String hostPart = host.contains(':') ? '[$host]' : host;
  final bool defaultPort =
      !url.hasPort ||
      (url.scheme == 'http' && url.port == 80) ||
      (url.scheme == 'https' && url.port == 443);
  return '${url.scheme}://$hostPart${defaultPort ? '' : ':${url.port}'}';
}

String _normalizeOrigin(String origin) {
  final Uri? uri = Uri.tryParse(origin.trim());
  final String? normalized = uri == null ? null : otobanOriginOf(uri);
  return normalized ?? origin.trim();
}

/// Optional host persistence hook for site permission JSON.
abstract interface class OtobanSiteSettingsStorage {
  String readPermissionsJson();
  Future<void> writePermissionsJson(String json);
}

class MemoryOtobanSiteSettingsStorage implements OtobanSiteSettingsStorage {
  String _json = '';

  @override
  String readPermissionsJson() => _json;

  @override
  Future<void> writePermissionsJson(String json) async {
    _json = json;
  }
}

/// Per-origin permission decision manager decoupled from Fushi's PrefStore.
class OtobanSiteSettings {
  OtobanSiteSettings([OtobanSiteSettingsStorage? storage])
    : _storage = storage ?? MemoryOtobanSiteSettingsStorage();

  final OtobanSiteSettingsStorage _storage;
  Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>>? _cache;

  Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>> _load() =>
      _cache ??= decodeOtobanSitePermissions(_storage.readPermissionsJson());

  Future<void> _save() =>
      _storage.writePermissionsJson(encodeOtobanSitePermissions(_load()));

  OtobanPermissionDecision decision(
    String origin,
    OtobanSitePermission permission,
  ) =>
      _load()[_normalizeOrigin(origin)]?[permission] ??
      OtobanPermissionDecision.ask;

  Future<void> setDecision(
    String origin,
    OtobanSitePermission permission,
    OtobanPermissionDecision decision,
  ) async {
    final String key = _normalizeOrigin(origin);
    if (key.isEmpty) return;
    final Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>>
    all = _load();
    if (decision == OtobanPermissionDecision.ask) {
      final Map<OtobanSitePermission, OtobanPermissionDecision>? site =
          all[key];
      if (site == null || site.remove(permission) == null) return;
      if (site.isEmpty) all.remove(key);
    } else {
      (all[key] ??=
              <OtobanSitePermission, OtobanPermissionDecision>{})[permission] =
          decision;
    }
    await _save();
  }

  Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>> all() {
    final List<String> origins = _load().keys.toList()..sort();
    return Map<
      String,
      Map<OtobanSitePermission, OtobanPermissionDecision>
    >.unmodifiable(<String, Map<OtobanSitePermission, OtobanPermissionDecision>>{
      for (final String origin in origins)
        origin:
            Map<OtobanSitePermission, OtobanPermissionDecision>.unmodifiable(
              _load()[origin]!,
            ),
    });
  }

  Future<void> clearSite(String origin) async {
    if (_load().remove(_normalizeOrigin(origin)) == null) return;
    await _save();
  }

  Future<void> clearAll() async {
    _load().clear();
    await _save();
  }
}

Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>>
decodeOtobanSitePermissions(String raw) {
  final Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>>
  result = <String, Map<OtobanSitePermission, OtobanPermissionDecision>>{};
  if (raw.trim().isEmpty) return result;
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return result;
  }
  if (decoded is! Map) return result;
  for (final MapEntry<Object?, Object?> site in decoded.entries) {
    final Object? perms = site.value;
    if (site.key is! String || perms is! Map) continue;
    final Map<OtobanSitePermission, OtobanPermissionDecision> parsed =
        <OtobanSitePermission, OtobanPermissionDecision>{};
    for (final MapEntry<Object?, Object?> entry in perms.entries) {
      final OtobanSitePermission? permission = _byName(
        OtobanSitePermission.values,
        entry.key,
      );
      final OtobanPermissionDecision? decision = _byName(
        OtobanPermissionDecision.values,
        entry.value,
      );
      if (permission == null ||
          decision == null ||
          decision == OtobanPermissionDecision.ask) {
        continue;
      }
      parsed[permission] = decision;
    }
    if (parsed.isNotEmpty) result[site.key! as String] = parsed;
  }
  return result;
}

String encodeOtobanSitePermissions(
  Map<String, Map<OtobanSitePermission, OtobanPermissionDecision>> all,
) => jsonEncode(<String, Object?>{
  for (final MapEntry<
        String,
        Map<OtobanSitePermission, OtobanPermissionDecision>
      >
      site
      in all.entries)
    site.key: <String, String>{
      for (final MapEntry<OtobanSitePermission, OtobanPermissionDecision> e
          in site.value.entries)
        e.key.name: e.value.name,
    },
});

T? _byName<T extends Enum>(List<T> values, Object? name) {
  for (final T v in values) {
    if (v.name == name) return v;
  }
  return null;
}
