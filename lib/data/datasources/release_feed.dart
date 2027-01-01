part of '../../app/app.dart';

/// Ed25519 public key (base64, raw 32 bytes) that signs `update.json`. The
/// private half lives in the `UPDATE_SIGNING_KEY` repository secret and in the
/// maintainer's signing folder (docs/UPDATES.md). Forks replace both.
const updatePublicKey = String.fromEnvironment('ARIA_UPDATE_KEY',
    defaultValue: 'YcOKL+/NK3FPx+Ku41jetZgIdwrp2DCuoBQZCNy8tL8=');

/// `owner/name` of the repository whose releases this build follows.
const updateRepository = String.fromEnvironment('ARIA_UPDATE_REPO',
    defaultValue: 'WorkWithAfridi/ARIA');

/// Where `update.json` is read from. Tests and staging point this at a file
/// server with `--dart-define=ARIA_UPDATE_URL=...`.
const updateManifestUrl = String.fromEnvironment('ARIA_UPDATE_URL');

/// The page with every package of the latest release.
const releasePageUrl = 'https://github.com/$updateRepository/releases/latest';

String get _manifestUrl => updateManifestUrl.isNotEmpty
    ? updateManifestUrl
    : 'https://github.com/$updateRepository/releases/latest/download/update.json';

/// A semantic version. A pre-release ranks below its release.
@immutable
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.pre = const []]);
  final int major, minor, patch;
  final List<String> pre;

  static final _pattern = RegExp(
      r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$');

  static AppVersion? tryParse(String? text) {
    final match = _pattern.firstMatch((text ?? '').trim());
    if (match == null) return null;
    return AppVersion(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
        match[4] == null ? const [] : match[4]!.split('.'));
  }

  @override
  int compareTo(AppVersion other) {
    for (final pair in [
      (major, other.major),
      (minor, other.minor),
      (patch, other.patch)
    ]) {
      if (pair.$1 != pair.$2) return pair.$1.compareTo(pair.$2);
    }
    if (pre.isEmpty || other.pre.isEmpty) {
      return pre.isEmpty == other.pre.isEmpty ? 0 : (pre.isEmpty ? 1 : -1);
    }
    for (var i = 0; i < min(pre.length, other.pre.length); i++) {
      final a = pre[i], b = other.pre[i];
      final an = int.tryParse(a), bn = int.tryParse(b);
      final order = an != null && bn != null
          ? an.compareTo(bn)
          : an != null
              ? -1
              : bn != null
                  ? 1
                  : a.compareTo(b);
      if (order != 0) return order;
    }
    return pre.length.compareTo(other.pre.length);
  }

  bool operator >(AppVersion other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, pre.join('.'));

  @override
  String toString() =>
      '$major.$minor.$patch${pre.isEmpty ? '' : '-${pre.join('.')}'}';
}

/// One downloadable file of a release.
@immutable
class UpdateAsset {
  const UpdateAsset(
      {required this.url,
      required this.sha256,
      required this.size,
      this.versionCode});
  final String url;
  final String sha256;
  final int size;

  /// Android only: the `versionCode` this APK installs with.
  final int? versionCode;

  String get fileName => Uri.tryParse(url)?.pathSegments.lastOrNull ?? 'update';

  static UpdateAsset? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final url = raw['url'];
    final hash = raw['sha256'];
    final size = raw['size'];
    final uri = url is String ? Uri.tryParse(url) : null;
    // Only HTTPS downloads, and only a well-formed checksum.
    if (uri == null || uri.scheme != 'https') return null;
    if (hash is! String || !RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash)) {
      return null;
    }
    return UpdateAsset(
        url: url as String,
        sha256: hash.toLowerCase(),
        size: size is num ? size.toInt() : 0,
        versionCode: (raw['versionCode'] as num?)?.toInt());
  }
}

/// What `update.json` says about the newest release. Every field a client
/// does not understand is ignored; a missing platform block means no update
/// can be installed on that platform.
@immutable
class ReleaseInfo {
  const ReleaseInfo(
      {required this.version,
      required this.build,
      required this.tag,
      required this.notesUrl,
      required this.notes,
      this.minSupported,
      this.rollout = 100,
      this.androidVariants = const {},
      this.windowsInstaller,
      this.windowsPortable,
      this.disabledProviders = const {},
      this.providerOrder = const [],
      this.signed = false});
  final AppVersion version;
  final int build;
  final String tag, notesUrl, notes;
  final AppVersion? minSupported;
  final int rollout;
  final Map<String, UpdateAsset> androidVariants;
  final UpdateAsset? windowsInstaller, windowsPortable;

  /// The stream provider kill switch (docs/PROVIDERS.md §4.5): providers
  /// to turn off for everyone, and an order to try them in.
  final Set<String> disabledProviders;
  final List<String> providerOrder;

  /// The manifest's Ed25519 signature checked out.
  final bool signed;

  ReleaseInfo withSigned(bool value) => ReleaseInfo(
      version: version,
      build: build,
      tag: tag,
      notesUrl: notesUrl,
      notes: notes,
      minSupported: minSupported,
      rollout: rollout,
      androidVariants: androidVariants,
      windowsInstaller: windowsInstaller,
      windowsPortable: windowsPortable,
      disabledProviders: disabledProviders,
      providerOrder: providerOrder,
      signed: value);

  /// Parses `update.json`; null when it is not a manifest this build reads.
  static ReleaseInfo? tryParse(Object? decoded) {
    if (decoded is! Map) return null;
    if ((decoded['schema'] as num?)?.toInt() != 1) return null;
    final version = AppVersion.tryParse(decoded['version'] as String?);
    if (version == null) return null;
    final android = decoded['android'];
    final variants = <String, UpdateAsset>{};
    if (android is Map && android['variants'] is Map) {
      for (final entry in (android['variants'] as Map).entries) {
        final asset = UpdateAsset.tryParse(entry.value);
        if (asset != null) variants['${entry.key}'] = asset;
      }
    }
    final windows = decoded['windows'];
    final providers = decoded['providers'];
    List<String> names(Object? raw) =>
        [if (raw is List) ...raw.whereType<String>()];
    final tag = decoded['tag'];
    final notesUrl = decoded['notesUrl'];
    return ReleaseInfo(
        version: version,
        build: (decoded['build'] as num?)?.toInt() ?? 0,
        tag: tag is String ? tag : 'v$version',
        notesUrl: notesUrl is String
            ? notesUrl
            : releasePageUrl,
        notes: decoded['notes'] is String ? decoded['notes'] as String : '',
        minSupported: AppVersion.tryParse(decoded['minSupported'] as String?),
        rollout: ((decoded['rollout'] as num?)?.toInt() ?? 100).clamp(0, 100),
        androidVariants: Map.unmodifiable(variants),
        windowsInstaller:
            windows is Map ? UpdateAsset.tryParse(windows['installer']) : null,
        windowsPortable:
            windows is Map ? UpdateAsset.tryParse(windows['portable']) : null,
        disabledProviders: Set.unmodifiable(
            providers is Map ? names(providers['disabled']) : const []),
        providerOrder: List.unmodifiable(
            providers is Map ? names(providers['order']) : const []));
  }
}

/// Picks the APK for this install. Split APKs add `1000 * abi` to the
/// version code (armeabi-v7a 1, arm64-v8a 2, x86_64 4), so an install stays
/// on its own variant: the universal APK of the next build would look like a
/// downgrade to Android. The TV APK ([tv], `ARIA_BUILD=tv`) only ever takes
/// the `tv` asset, never the universal one (docs/TV.md T6). Returns null
/// when nothing installable is offered.
UpdateAsset? pickAndroidAsset(ReleaseInfo release, int installedVersionCode,
    {bool tv = false}) {
  const abis = {1: 'armeabi-v7a', 2: 'arm64-v8a', 4: 'x86_64'};
  final abi = abis[installedVersionCode ~/ 1000];
  final asset = release.androidVariants[tv ? 'tv' : abi ?? 'universal'];
  if (asset == null) return null;
  final offered = asset.versionCode;
  if (offered != null && offered <= installedVersionCode) return null;
  return asset;
}

/// Reads `update.json` and its signature. Network failures are reported as
/// null, never thrown: an update check must not disturb the app.
class ReleaseFeed {
  ReleaseFeed({http.Client? client, String? manifestUrl, String? publicKey})
      : _client = client ?? http.Client(),
        _url = manifestUrl ?? _manifestUrl,
        _publicKey = publicKey ?? updatePublicKey;
  final http.Client _client;
  final String _url;
  final String _publicKey;

  Future<ReleaseInfo?> latest() async {
    try {
      final response = await _client
          .get(Uri.parse(_url))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final release =
          ReleaseInfo.tryParse(jsonDecode(utf8.decode(response.bodyBytes)));
      if (release == null) return null;
      return release.withSigned(await _verified(response.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  Future<bool> _verified(List<int> body) async {
    try {
      final response = await _client
          .get(Uri.parse('$_url.sig'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return false;
      return await verifyManifestSignature(
          body, base64.decode(response.body.trim()), base64.decode(_publicKey));
    } catch (_) {
      return false;
    }
  }
}

/// Checks an Ed25519 signature over the exact bytes of `update.json`.
Future<bool> verifyManifestSignature(
    List<int> body, List<int> signature, List<int> publicKey) async {
  try {
    return await cryptography.Ed25519().verify(body,
        signature: cryptography.Signature(signature,
            publicKey: cryptography.SimplePublicKey(publicKey,
                type: cryptography.KeyPairType.ed25519)));
  } catch (_) {
    return false;
  }
}
