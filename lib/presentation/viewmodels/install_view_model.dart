import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../app/contracts/settings_store.dart';

/// "Install app" in a browser (docs/WEB_EMBED.md): opens the release page.
/// The state is whether Home still offers it; Settings always does.
class InstallViewModel extends Cubit<bool> {
  InstallViewModel(
      {required SettingsStore store,
      required this.releasePage,
      required Future<void> Function(String url) openUrl})
      : _store = store,
        _openUrl = openUrl,
        super(false) {
    unawaited(_restore());
  }

  final SettingsStore _store;
  final String releasePage;
  final Future<void> Function(String url) _openUrl;

  Future<void> _restore() async {
    String? saved;
    try {
      saved = await _store.read();
    } catch (_) {}
    if (!isClosed && saved != 'dismissed') emit(true);
  }

  /// Opens a new tab, so the music keeps playing in this one.
  void install() => unawaited(_openUrl(releasePage));

  void dismissHint() {
    emit(false);
    unawaited(_store.write('dismissed').catchError((_) {}));
  }
}
