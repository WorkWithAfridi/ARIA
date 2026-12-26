import Flutter
import Foundation

/// iOS downloads (docs/IOS.md, Downloads D2): ranged chunks through a
/// background `URLSession`, so the song in flight finishes while iOS
/// suspends ARIA, and even after iOS ends it (the session relaunches the app
/// in the background and the job continues from its saved state).
///
/// Channel `aria/downloads`, the method names of Android's `AriaDownloads.kt`.
/// The Dart side (`IosDownloads`) names the file and answers every file
/// question; this class only fetches.
///
/// - `download` {id, url, headers, path, wifiOnly} → the saved file's URI, or
///   a `download_failed` error with a message for the listener.
/// - `cancel` {id}.
/// - `recovered` → {id: URI} for downloads that finished while no Dart call
///   was waiting (the app had been ended); each is reported once.
/// - Host → Dart: `progress` {id, progress, stage}.
///
/// The Downloads folder is excluded from iCloud backup: the files can be
/// downloaded again and would fill the listener's iCloud storage.
public final class DownloadController: NSObject, URLSessionDownloadDelegate {
  public static let shared = DownloadController()

  static let sessionIdentifier = "com.workwithafridi.aria.downloads"
  /// Whole-file requests to the stream servers are throttled to playback
  /// speed, and so are large ranges: measured on 2026-12-26, an 8.9 MB song
  /// took 34 s in 8 MB ranges and 1.8 s in 4 MB ones (the desktop size).
  static let chunk: Int64 = 4 * 1024 * 1024
  private static let jobsKey = "aria.downloads.jobs"
  private static let recoveredKey = "aria.downloads.recovered"
  /// Room left on the device after a download, so it never fills it.
  private static let storageMargin: Int64 = 200 * 1024 * 1024

  private struct Job: Codable {
    var id: String
    var url: String
    var path: String
    var headers: [String: String]
    var wifiOnly: Bool
    var received: Int64 = 0
    var total: Int64?
  }

  private var jobs: [String: Job] = [:]
  private var recovered: [String: String] = [:]
  private var results: [String: FlutterResult] = [:]
  private var lastProgress: [String: Date] = [:]
  private var channel: FlutterMethodChannel?
  private var backgroundCompletion: (() -> Void)?

  /// All delegate calls arrive on the main queue, like the channel calls, so
  /// the state above needs no lock.
  private lazy var session: URLSession = {
    let configuration = URLSessionConfiguration.background(
      withIdentifier: Self.sessionIdentifier)
    configuration.sessionSendsLaunchEvents = true
    configuration.isDiscretionary = false
    return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
  }()

  private override init() {
    super.init()
    let defaults = UserDefaults.standard
    if let data = defaults.data(forKey: Self.jobsKey),
       let saved = try? JSONDecoder().decode([String: Job].self, from: data) {
      jobs = saved
    }
    recovered = defaults.dictionary(forKey: Self.recoveredKey) as? [String: String] ?? [:]
  }

  /// The folder `IosDownloads` saves into (`containerDownloadsFolder()` in
  /// Dart), created and kept out of iCloud backup.
  public static func prepareFolder() {
    guard let support = FileManager.default.urls(
      for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
    var folder = support.appendingPathComponent("ARIA/Downloads", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try folder.setResourceValues(values)
    } catch {
      NSLog("ARIA: could not exclude downloads from backup: \(error)")
    }
  }

  func attach(messenger: FlutterBinaryMessenger) {
    Self.prepareFolder()
    let channel = FlutterMethodChannel(name: "aria/downloads", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    self.channel = channel
    // Reconnects to transfers that ran while the app was not, and restarts a
    // saved job whose transfer is gone.
    session.getAllTasks { [weak self] tasks in
      let running = Set(tasks.compactMap { $0.taskDescription })
      DispatchQueue.main.async {
        guard let self else { return }
        for job in self.jobs.values where !running.contains(job.id) {
          self.resume(job)
        }
      }
    }
  }

  /// `application(_:handleEventsForBackgroundURLSession:completionHandler:)`.
  public func handleEvents(identifier: String, completion: @escaping () -> Void) -> Bool {
    guard identifier == Self.sessionIdentifier else { return false }
    backgroundCompletion = completion
    _ = session
    return true
  }

  // MARK: - Channel

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "download":
      start(args, result: result)
    case "cancel":
      cancel(args["id"] as? String ?? "")
      result(nil)
    case "recovered":
      let done = recovered
      recovered = [:]
      saveRecovered()
      result(done)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func start(_ args: [String: Any], result: @escaping FlutterResult) {
    let id = args["id"] as? String ?? ""
    let url = args["url"] as? String ?? ""
    let path = args["path"] as? String ?? ""
    guard !id.isEmpty, !path.isEmpty, let parsed = URL(string: url),
          parsed.scheme == "https" else {
      result(failure("No downloadable audio source available."))
      return
    }
    if jobs[id] != nil {
      // A transfer for this song is already running (from before a
      // relaunch); wait for it instead of starting a second one.
      results[id] = result
      return
    }
    Self.prepareFolder()
    let headers = (args["headers"] as? [String: Any] ?? [:])
      .compactMapValues { $0 as? String }
    let job = Job(id: id, url: url, path: path, headers: headers,
                  wifiOnly: args["wifiOnly"] as? Bool ?? false)
    try? FileManager.default.removeItem(atPath: partPath(job))
    jobs[id] = job
    results[id] = result
    saveJobs()
    resume(job)
  }

  private func cancel(_ id: String) {
    guard jobs[id] != nil else { return }
    session.getAllTasks { tasks in
      for task in tasks where task.taskDescription == id { task.cancel() }
    }
    fail(id, "Download cancelled.")
  }

  // MARK: - Transfer

  /// Asks for the next range of the file.
  private func resume(_ job: Job) {
    guard let url = URL(string: job.url) else {
      fail(job.id, "No downloadable audio source available.")
      return
    }
    var request = URLRequest(url: url)
    for (name, value) in job.headers { request.setValue(value, forHTTPHeaderField: name) }
    request.setValue("bytes=\(job.received)-\(job.received + Self.chunk - 1)",
                     forHTTPHeaderField: "Range")
    // "Wi-Fi downloads only": the transfer waits for Wi-Fi rather than fail.
    request.allowsCellularAccess = !job.wifiOnly
    let task = session.downloadTask(with: request)
    task.taskDescription = job.id
    task.resume()
  }

  public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                         didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                         totalBytesExpectedToWrite: Int64) {
    guard let id = downloadTask.taskDescription, let job = jobs[id],
          let total = job.total ?? (totalBytesExpectedToWrite > 0
            ? job.received + totalBytesExpectedToWrite : nil),
          total > 0 else { return }
    let now = Date()
    if let last = lastProgress[id], now.timeIntervalSince(last) < 0.25 { return }
    lastProgress[id] = now
    let fraction = Double(job.received + totalBytesWritten) / Double(total)
    channel?.invokeMethod("progress", arguments: [
      "id": id, "progress": min(fraction, 0.99), "stage": "downloading",
    ])
  }

  /// The chunk is in a temporary file that iOS deletes when this returns, so
  /// it is appended here.
  public func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                         didFinishDownloadingTo location: URL) {
    guard let id = downloadTask.taskDescription, var job = jobs[id] else { return }
    guard let response = downloadTask.response as? HTTPURLResponse else {
      fail(id, "Download failed. Tap to retry.")
      return
    }
    let status = response.statusCode
    guard status == 200 || status == 206 else {
      fail(id, "Download server returned \(status).")
      return
    }
    let type = (response.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
    if type.contains("text") || type.contains("json") {
      fail(id, "Server did not return audio.")
      return
    }
    let range = Self.contentRange(response.value(forHTTPHeaderField: "Content-Range"))
    if status == 206 {
      guard let range, range.start == job.received else {
        fail(id, "Server returned the wrong part of the audio. Try again.")
        return
      }
      job.total = range.total
    } else if job.received != 0 {
      // The server ignored the range after the first part.
      fail(id, "Server returned the wrong part of the audio. Try again.")
      return
    }

    let written: Int64
    do {
      written = try append(location, to: partPath(job))
    } catch {
      fail(id, "Could not save the audio file.")
      return
    }
    guard written > 0 else {
      fail(id, "Incomplete audio file.")
      return
    }
    job.received += written
    if status == 200 { job.total = job.received }

    if job.received == written, let total = job.total,
       !hasRoom(for: total - job.received) {
      fail(id, "Not enough storage on this iPhone for this song.")
      return
    }

    jobs[id] = job
    saveJobs()
    if let total = job.total, job.received >= total {
      finish(job)
    } else {
      resume(job)
    }
  }

  public func urlSession(_ session: URLSession, task: URLSessionTask,
                         didCompleteWithError error: Error?) {
    // Success was handled when the chunk was saved.
    guard let error, let id = task.taskDescription, jobs[id] != nil else { return }
    let cancelled = (error as NSError).code == NSURLErrorCancelled
    fail(id, cancelled ? "Download cancelled." : "Download failed. Tap to retry.")
  }

  public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    let completion = backgroundCompletion
    backgroundCompletion = nil
    completion?()
  }

  // MARK: - Outcomes

  private func finish(_ job: Job) {
    let fileManager = FileManager.default
    do {
      if fileManager.fileExists(atPath: job.path) {
        try fileManager.removeItem(atPath: job.path)
      }
      try fileManager.moveItem(atPath: partPath(job), toPath: job.path)
    } catch {
      fail(job.id, "Could not save the audio file.")
      return
    }
    let size = (try? fileManager.attributesOfItem(atPath: job.path)[.size] as? Int64) ?? 0
    guard size > 0 else {
      fail(job.id, "Saved audio file is empty.")
      return
    }
    let uri = URL(fileURLWithPath: job.path).absoluteString
    jobs[job.id] = nil
    lastProgress[job.id] = nil
    saveJobs()
    if let result = results.removeValue(forKey: job.id) {
      result(uri)
    } else {
      // Nobody is waiting: the app was ended while this ran.
      recovered[job.id] = uri
      saveRecovered()
    }
  }

  private func fail(_ id: String, _ message: String) {
    if let job = jobs.removeValue(forKey: id) {
      try? FileManager.default.removeItem(atPath: partPath(job))
    }
    lastProgress[id] = nil
    saveJobs()
    results.removeValue(forKey: id)?(failure(message))
  }

  private func failure(_ message: String) -> FlutterError {
    FlutterError(code: "download_failed", message: message, details: nil)
  }

  // MARK: - Files

  private func partPath(_ job: Job) -> String { job.path + ".part" }

  private func append(_ chunk: URL, to path: String) throws -> Int64 {
    let data = try Data(contentsOf: chunk)
    let fileManager = FileManager.default
    if !fileManager.fileExists(atPath: path) {
      fileManager.createFile(atPath: path, contents: nil)
    }
    let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: data)
    return Int64(data.count)
  }

  private func hasRoom(for bytes: Int64) -> Bool {
    let home = URL(fileURLWithPath: NSHomeDirectory())
    guard let values = try? home.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
          let available = values.volumeAvailableCapacityForImportantUsage else {
      return true
    }
    return available - bytes > Self.storageMargin
  }

  /// `bytes <start>-<end>/<total>`.
  static func contentRange(_ header: String?) -> (start: Int64, total: Int64)? {
    guard let header, header.hasPrefix("bytes ") else { return nil }
    let parts = header.dropFirst(6).split(separator: "/")
    guard parts.count == 2, let total = Int64(parts[1]),
          let start = parts[0].split(separator: "-").first.flatMap({ Int64($0) })
    else { return nil }
    return (start, total)
  }

  private func saveJobs() {
    if let data = try? JSONEncoder().encode(jobs) {
      UserDefaults.standard.set(data, forKey: Self.jobsKey)
    }
  }

  private func saveRecovered() {
    UserDefaults.standard.set(recovered, forKey: Self.recoveredKey)
  }
}
