part of '../../app/app.dart';

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,

  /// Downloaded and checked; waiting for the install permission or the click.
  ready,

  /// The system's install window is up (Android) or the setup has started.
  installing,

  /// A portable copy: the new ZIP is in Downloads.
  saved,
  failed,
}

@immutable
class UpdateState {
  const UpdateState(
      {this.phase = UpdatePhase.idle,
      this.release,
      this.current,
      this.received = 0,
      this.total = 0,
      this.error,
      this.needsPermission = false,
      this.metered = false,
      this.unsupportedReason,
      this.autoCheck = true,
      this.lastCheckAt,
      this.skipped,
      this.hidden = false,
      this.mandatory = false,
      this.manual = false});
  final UpdatePhase phase;
  final ReleaseInfo? release;
  final AppVersion? current;
  final int received, total;
  final String? error;

  /// Android: the "install unknown apps" switch is off for ARIA.
  final bool needsPermission;

  /// The download stopped because Wi-Fi only is on and the network is metered.
  final bool metered;

  /// Why this build cannot install updates itself (it opens the release page).
  final String? unsupportedReason;
  final bool autoCheck;
  final DateTime? lastCheckAt;
  final String? skipped;

  /// "Later" was pressed this session.
  final bool hidden;

  /// This version is older than the release's `minSupported`.
  final bool mandatory;

  /// The listener started this check; the notice shows even if skipped.
  final bool manual;

  bool get hasUpdate => release != null;

  /// Whether Home should show the notice.
  bool get showNotice =>
      hasUpdate &&
      phase != UpdatePhase.upToDate &&
      phase != UpdatePhase.idle &&
      phase != UpdatePhase.checking &&
      (mandatory ||
          (!hidden && skipped != release!.version.toString()) ||
          phase == UpdatePhase.downloading ||
          phase == UpdatePhase.ready ||
          phase == UpdatePhase.installing);

  double? get progress => total > 0 ? (received / total).clamp(0.0, 1.0) : null;

  UpdateState copyWith(
          {UpdatePhase? phase,
          ReleaseInfo? release,
          bool clearRelease = false,
          AppVersion? current,
          int? received,
          int? total,
          String? error,
          bool clearError = false,
          bool? needsPermission,
          bool? metered,
          String? unsupportedReason,
          bool? autoCheck,
          DateTime? lastCheckAt,
          String? skipped,
          bool? hidden,
          bool? mandatory,
          bool? manual}) =>
      UpdateState(
          phase: phase ?? this.phase,
          release: clearRelease ? null : release ?? this.release,
          current: current ?? this.current,
          received: received ?? this.received,
          total: total ?? this.total,
          error: clearError ? null : error ?? this.error,
          needsPermission: needsPermission ?? this.needsPermission,
          metered: metered ?? this.metered,
          unsupportedReason: unsupportedReason ?? this.unsupportedReason,
          autoCheck: autoCheck ?? this.autoCheck,
          lastCheckAt: lastCheckAt ?? this.lastCheckAt,
          skipped: skipped ?? this.skipped,
          hidden: hidden ?? this.hidden,
          mandatory: mandatory ?? this.mandatory,
          manual: manual ?? this.manual);
}

/// Finds a newer GitHub release and installs it. Owns no playback or catalog
/// state; it only reads the Wi-Fi-only preference and asks the session to
/// stop and save before a Windows setup runs.
class UpdateViewModel extends Cubit<UpdateState> {
  /// Hears every manifest read, newer or not: the stream provider kill
  /// switch rides along with it (docs/PROVIDERS.md §4.5).
  void Function(ReleaseInfo release)? onManifest;

  UpdateViewModel(
      {required this.feed,
      required this.installer,
      required this.wifiOnly,
      required this.canCheck,
      DateTime Function()? clock,
      int? bucket})
      : _clock = clock ?? DateTime.now,
        bucket = bucket ?? Random().nextInt(100),
        super(const UpdateState()) {
    _failures = installer.failures.listen((e) {
      if (isClosed) return;
      emit(state.copyWith(
          phase: state.release == null ? UpdatePhase.idle : UpdatePhase.ready,
          error: e.code == 'aborted' ? null : e.message,
          clearError: e.code == 'aborted'));
    });
  }

  final ReleaseFeed feed;
  final UpdateInstaller installer;
  final bool Function() wifiOnly;

  /// False in demo and offline mode.
  final bool Function() canCheck;
  final DateTime Function() _clock;

  /// 0–99, drawn once per install. A release with `rollout: 25` is offered
  /// to the installs whose bucket is below 25.
  int bucket;
  static const checkInterval = Duration(hours: 24);
  StreamSubscription<UpdateException>? _failures;
  AppInfo? _info;
  String? _file;
  bool _busy = false;

  /// Checks at startup, at most once a day, unless the listener turned it off.
  Future<void> checkIfDue() async {
    if (!state.autoCheck || !canCheck()) return;
    final last = state.lastCheckAt;
    if (last != null && _clock().difference(last) < checkInterval) return;
    await check();
  }

  /// [manual] is the Settings button: it ignores a skipped version and the
  /// rollout, and says when nothing newer exists.
  Future<void> check({bool manual = false}) async {
    if (_busy || isClosed) return;
    if (!canCheck()) {
      if (manual) {
        emit(state.copyWith(
            phase: UpdatePhase.failed,
            error: 'Go online to check for updates.'));
      }
      return;
    }
    final working = const {
      UpdatePhase.downloading,
      UpdatePhase.ready,
      UpdatePhase.installing
    };
    if (working.contains(state.phase)) return;
    _busy = true;
    final before = state.phase;
    emit(state.copyWith(
        phase: UpdatePhase.checking, manual: manual, clearError: true));
    try {
      final info = _info ??= await installer.info();
      final release = await feed.latest();
      if (isClosed) return;
      if (release != null) onManifest?.call(release);
      final now = _clock();
      if (release == null) {
        emit(state.copyWith(
            phase: manual ? UpdatePhase.failed : before,
            current: info.version,
            unsupportedReason: info.unsupportedReason,
            error: manual
                ? 'Could not reach GitHub. Check your connection and try again.'
                : null,
            clearError: !manual));
        return;
      }
      final newer = release.version > info.version;
      final offered = newer && (manual || bucket < release.rollout);
      final mandatory = newer &&
          release.minSupported != null &&
          release.minSupported! > info.version;
      emit(UpdateState(
          phase: offered ? UpdatePhase.available : UpdatePhase.upToDate,
          release: offered ? release : null,
          current: info.version,
          unsupportedReason: info.unsupportedReason,
          autoCheck: state.autoCheck,
          lastCheckAt: now,
          skipped: state.skipped,
          hidden: false,
          mandatory: mandatory,
          manual: manual));
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(
            phase: manual ? UpdatePhase.failed : before,
            error: manual ? 'The update check failed. Try again later.' : null,
            clearError: !manual));
      }
    } finally {
      _busy = false;
    }
  }

  /// Update: download the right package, then install it. A build that
  /// cannot do that itself opens the release page instead.
  Future<void> startUpdate({bool allowMetered = false}) async {
    final release = state.release;
    if (release == null || _busy) return;
    final info = _info ??= await installer.info();
    final asset = installer.assetFor(release, info);
    final signedEnough = release.signed || !installer.requiresSignedManifest;
    if (!info.canSelfUpdate || asset == null || !signedEnough) {
      await installer.openReleasePage(release.notesUrl);
      return;
    }
    _busy = true;
    emit(state.copyWith(
        phase: UpdatePhase.downloading,
        received: 0,
        total: asset.size,
        metered: false,
        clearError: true));
    try {
      _file = await installer.download(asset,
          wifiOnly: wifiOnly() && !allowMetered, onProgress: (received, total) {
        if (isClosed || state.phase != UpdatePhase.downloading) return;
        emit(state.copyWith(received: received, total: total));
      });
    } on UpdateException catch (e) {
      _busy = false;
      if (isClosed) return;
      if (e.code == 'cancelled') {
        emit(state.copyWith(phase: UpdatePhase.available, clearError: true));
      } else {
        emit(state.copyWith(
            phase: UpdatePhase.failed,
            metered: e.code == 'metered',
            error: e.message));
      }
      return;
    } catch (_) {
      _busy = false;
      if (!isClosed) {
        emit(state.copyWith(
            phase: UpdatePhase.failed, error: 'The download failed.'));
      }
      return;
    }
    _busy = false;
    if (isClosed) return;
    emit(state.copyWith(phase: UpdatePhase.ready, clearError: true));
    await install();
  }

  /// Hands the downloaded file to the system. Asks for the Android
  /// "install unknown apps" switch first when it is off.
  Future<void> install() async {
    final path = _file;
    if (path == null || state.release == null || _busy) return;
    if (!await installer.canInstall()) {
      emit(state.copyWith(
          phase: UpdatePhase.ready, needsPermission: true, clearError: true));
      return;
    }
    emit(state.copyWith(
        phase: UpdatePhase.installing,
        needsPermission: false,
        clearError: true));
    try {
      await installer.install(path);
      if (!isClosed && path.endsWith('.zip')) {
        emit(state.copyWith(phase: UpdatePhase.saved));
      }
    } on UpdateException catch (e) {
      if (!isClosed) {
        emit(state.copyWith(phase: UpdatePhase.ready, error: e.message));
      }
    }
  }

  Future<void> openInstallSettings() => installer.openInstallSettings();

  /// "12.4 MB": the size of the package this install would download.
  String sizeLabel(ReleaseInfo release) {
    final info = _info;
    if (info == null) return '';
    return formatUpdateSize(installer.assetFor(release, info)?.size ?? 0);
  }

  /// Retry after "Failed": a metered-network stop offers the download once more
  /// over mobile data.
  Future<void> retry({bool allowMetered = false}) async {
    if (state.release == null) return check(manual: true);
    return startUpdate(allowMetered: allowMetered);
  }

  void cancel() {
    if (state.phase == UpdatePhase.downloading) installer.cancelDownload();
  }

  /// Hides the notice until the next launch.
  void later() => emit(state.copyWith(hidden: true));

  /// Hides the notice for this version.
  void skip() {
    final release = state.release;
    if (release == null) return;
    emit(state.copyWith(skipped: release.version.toString(), hidden: true));
  }

  void setAutoCheck(bool value) => emit(state.copyWith(autoCheck: value));

  Future<void> cleanup() => installer.cleanup();

  /// What goes into the snapshot. Version, phase and progress are not saved.
  Map<String, Object> get persisted => {
        'autoCheck': state.autoCheck,
        if (state.lastCheckAt != null)
          'lastCheckAt': state.lastCheckAt!.millisecondsSinceEpoch,
        if (state.skipped != null) 'skipped': state.skipped!,
        'bucket': bucket,
      };

  void restore(Map<String, dynamic> data) {
    final last = data['lastCheckAt'];
    if (data['bucket'] is int) bucket = (data['bucket'] as int).clamp(0, 99);
    emit(state.copyWith(
        autoCheck: data['autoCheck'] as bool?,
        lastCheckAt: last is num
            ? DateTime.fromMillisecondsSinceEpoch(last.toInt())
            : null,
        skipped: data['skipped'] as String?));
  }

  @override
  Future<void> close() async {
    await _failures?.cancel();
    return super.close();
  }
}
