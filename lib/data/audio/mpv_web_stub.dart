part of '../../app/app.dart';

/// media_kit's web build has a [mk.NativePlayer] without libmpv's own calls.
/// On every other platform the real methods win over these, so they only let
/// the libmpv engines compile for the browser, where no feature selects them.
extension NativePlayerWebStub on mk.NativePlayer {
  Never _unsupported() => throw UnsupportedError('libmpv is not in a browser');

  Future<void> setProperty(String property, String value) async =>
      _unsupported();
  Future<String> getProperty(String property) async => _unsupported();
  Future<void> observeProperty(
          String property, Future<void> Function(String) listener) async =>
      _unsupported();
  Future<void> command(List<String> command) async => _unsupported();
}
