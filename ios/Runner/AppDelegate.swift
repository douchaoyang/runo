import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var localNetworkBrowser: NWBrowser?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.pluginRegistry.registrar(forPlugin: "RunoNative")?.messenger()
      ?? engineBridge.applicationRegistrar.messenger()

    let hotspot = FlutterMethodChannel(
      name: "com.runo.driving/hotspot",
      binaryMessenger: messenger
    )
    hotspot.setMethodCallHandler { call, result in
      switch call.method {
      case "openWifiSettings":
        // 跳系统「无线局域网」（非公开 URL；本项目仅 IPA，不做商店审核）。
        // 部分 iOS 版本 canOpenURL 对 prefs 恒 false，故直接依次尝试 open。
        Self.openSystemWifiSettings(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let localHttp = FlutterMethodChannel(
      name: "com.runo.driving/local_http",
      binaryMessenger: messenger
    )
    localHttp.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "prepareLocalNetwork":
        self?.prepareLocalNetworkPermission()
        result(true)
      case "get":
        guard
          let args = call.arguments as? [String: Any],
          let urlString = args["url"] as? String,
          let url = URL(string: urlString)
        else {
          result(
            FlutterError(code: "bad_args", message: "url required", details: nil)
          )
          return
        }
        let timeout = (args["timeoutMs"] as? NSNumber)?.doubleValue ?? 5000
        let headers = (args["headers"] as? [String: String]) ?? [:]
        Self.localGet(url: url, timeoutMs: timeout, headers: headers, result: result)
      case "download":
        guard
          let args = call.arguments as? [String: Any],
          let urlString = args["url"] as? String,
          let savePath = args["savePath"] as? String,
          let url = URL(string: urlString)
        else {
          result(
            FlutterError(code: "bad_args", message: "url/savePath required", details: nil)
          )
          return
        }
        let downloadId = (args["id"] as? String) ?? ""
        Self.localDownload(
          url: url,
          savePath: savePath,
          downloadId: downloadId,
          channel: localHttp,
          result: result
        )
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// 打开系统设置。
  /// iOS 16+ 已封禁跳进「无线局域网」子页的 prefs 深链（open 常返回成功但只到设置首页）。
  /// 公开 API 无法直达 Wi‑Fi 页，这里打开系统设置 App（根页），由用户点「无线局域网」。
  private static func openSystemWifiSettings(result: @escaping FlutterResult) {
    // 仍先尝试 Wi‑Fi 深链（旧系统偶发可用）；iOS 16.2 通常落到设置首页。
    let candidates = [
      "App-Prefs:root=WIFI",
      "Prefs:root=WIFI",
      "prefs:root=WIFI",
      "App-Prefs:",
    ]
    func tryOpen(_ index: Int) {
      guard index < candidates.count, let url = URL(string: candidates[index]) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { ok in
        if ok {
          result(true)
        } else {
          tryOpen(index + 1)
        }
      }
    }
    tryOpen(0)
  }

  /// 触发 iOS「本地网络」权限弹窗（Safari 能访问不代表 App 已授权）
  private func prepareLocalNetworkPermission() {
    let params: NWParameters = NWParameters.tcp
    params.includePeerToPeer = true
    let descriptor: NWBrowser.Descriptor = NWBrowser.Descriptor.bonjour(type: "_http._tcp", domain: nil)
    let browser: NWBrowser = NWBrowser(for: descriptor, using: params)
    browser.stateUpdateHandler = { (_: NWBrowser.State) in }
    browser.browseResultsChangedHandler = { (_: Set<NWBrowser.Result>, _: Set<NWBrowser.Result.Change>) in }
    browser.start(queue: DispatchQueue.main)
    localNetworkBrowser = browser
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
      self?.localNetworkBrowser?.cancel()
      self?.localNetworkBrowser = nil
    }
  }

  /// 强制走 Wi‑Fi、禁止蜂窝，避免无互联网热点时请求被路由到蜂窝导致失败
  private static func localGet(
    url: URL,
    timeoutMs: Double,
    headers: [String: String],
    result: @escaping FlutterResult
  ) {
    let config = URLSessionConfiguration.ephemeral
    config.allowsCellularAccess = false
    config.timeoutIntervalForRequest = timeoutMs / 1000.0
    config.timeoutIntervalForResource = timeoutMs / 1000.0
    config.waitsForConnectivity = false
    let session = URLSession(configuration: config)
    var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeoutMs / 1000.0)
    request.httpMethod = "GET"
    for (key, value) in headers {
      request.setValue(value, forHTTPHeaderField: key)
    }

    let task = session.dataTask(with: request) { data, response, error in
      if let error = error as NSError? {
        result(
          [
            "ok": false,
            "statusCode": 0,
            "error": error.localizedDescription,
            "errorCode": error.code,
            "body": "",
          ] as [String: Any]
        )
        return
      }
      let http = response as? HTTPURLResponse
      let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
      result(
        [
          "ok": true,
          "statusCode": http?.statusCode ?? 0,
          "error": "",
          "errorCode": 0,
          "body": String(body.prefix(2000)),
        ] as [String: Any]
      )
    }
    task.resume()
  }

  private static func localDownload(
    url: URL,
    savePath: String,
    downloadId: String,
    channel: FlutterMethodChannel,
    result: @escaping FlutterResult
  ) {
    let config = URLSessionConfiguration.ephemeral
    config.allowsCellularAccess = false
    config.timeoutIntervalForRequest = 60
    config.timeoutIntervalForResource = 60 * 30
    config.waitsForConnectivity = false
    let delegate = RunoDownloadDelegate(
      savePath: savePath,
      downloadId: downloadId,
      channel: channel,
      result: result
    )
    // 回调在主线程，便于直接调 Flutter channel
    let session = URLSession(
      configuration: config,
      delegate: delegate,
      delegateQueue: OperationQueue.main
    )
    session.downloadTask(with: url).resume()
  }
}

/// 下载并回传进度（received / total）到 Dart。
private final class RunoDownloadDelegate: NSObject, URLSessionDownloadDelegate {
  private let savePath: String
  private let downloadId: String
  private let channel: FlutterMethodChannel
  private var result: FlutterResult?
  private var moveError: Error?
  private var lastReport = Date.distantPast

  init(
    savePath: String,
    downloadId: String,
    channel: FlutterMethodChannel,
    result: @escaping FlutterResult
  ) {
    self.savePath = savePath
    self.downloadId = downloadId
    self.channel = channel
    self.result = result
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    let now = Date()
    // 约 5Hz，避免刷屏
    if now.timeIntervalSince(lastReport) < 0.2 && totalBytesWritten < totalBytesExpectedToWrite {
      return
    }
    lastReport = now
    channel.invokeMethod(
      "downloadProgress",
      arguments: [
        "id": downloadId,
        "received": totalBytesWritten,
        "total": totalBytesExpectedToWrite,
      ] as [String: Any]
    )
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    do {
      let dest = URL(fileURLWithPath: savePath)
      let fm = FileManager.default
      if fm.fileExists(atPath: savePath) {
        try fm.removeItem(at: dest)
      }
      try fm.createDirectory(
        at: dest.deletingLastPathComponent(),
        withIntermediateDirectories: true
      )
      try fm.moveItem(at: location, to: dest)
    } catch {
      moveError = error
    }
  }

  func urlSession(
    _ session: URLSession,
    task: URLSessionTask,
    didCompleteWithError error: Error?
  ) {
    defer { session.finishTasksAndInvalidate() }
    guard let result = result else { return }
    self.result = nil
    if let error = error {
      result(
        FlutterError(code: "download_failed", message: error.localizedDescription, details: nil)
      )
      return
    }
    if let moveError = moveError {
      result(
        FlutterError(code: "download_failed", message: moveError.localizedDescription, details: nil)
      )
      return
    }
    if let http = task.response as? HTTPURLResponse, http.statusCode >= 400 {
      result(
        FlutterError(
          code: "download_failed",
          message: "HTTP \(http.statusCode)",
          details: nil
        )
      )
      return
    }
    result(true)
  }
}
