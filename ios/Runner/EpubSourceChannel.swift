import CryptoKit
import Flutter
import UIKit
import UniformTypeIdentifiers

/// Open Files documents in place and retain only a security-scoped bookmark.
final class EpubSourceChannel: NSObject, UIDocumentPickerDelegate, FlutterSceneLifeCycleDelegate {
  private let queue = DispatchQueue(label: "kira.epub-source", qos: .userInitiated)
  private static let maxBytes = 128 * 1024 * 1024
  private static let maxIncoming = 8
  private let channel: FlutterMethodChannel
  private var pending: FlutterResult?
  private var selection: [String: URL] = [:]
  private var incoming: [(url: URL, scoped: Bool)] = []

  private init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "io.github.caolib.kira/epub_source", binaryMessenger: messenger
    )
    super.init()
  }

  static func register(_ registrar: FlutterPluginRegistrar) {
    let handler = EpubSourceChannel(messenger: registrar.messenger())
    registrar.addSceneDelegate(handler)
    handler.channel.setMethodCallHandler { call, result in
      handler.handle(call, result: result)
    }
  }

  @objc(scene:willConnectToSession:options:)
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
             options connectionOptions: UIScene.ConnectionOptions?) -> Bool {
    enqueue(connectionOptions?.urlContexts ?? [])
  }

  @objc(scene:openURLContexts:)
  func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) -> Bool {
    enqueue(contexts)
  }

  private func enqueue(_ contexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in contexts {
      let url = context.url
      guard url.isFileURL, url.pathExtension.lowercased() == "epub" else { continue }
      handled = true
      guard incoming.count < Self.maxIncoming else { continue }
      // Keep the temporary scope alive until the queued document is staged.
      incoming.append((url, url.startAccessingSecurityScopedResource()))
    }
    if handled { channel.invokeMethod("incomingAvailable", arguments: nil) }
    return handled
  }

  private func stageIncoming(_ args: [String: Any], result: @escaping FlutterResult) {
    guard !incoming.isEmpty else { result(nil); return }
    let document = incoming.removeFirst()
    queue.async {
      defer { if document.scoped { document.url.stopAccessingSecurityScopedResource() } }
      do {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath()
        let file = document.url.resolvingSymlinksInPath()
        guard document.scoped || file.path.hasPrefix(home.path + "/") else {
          throw SourceError.unavailable
        }
        try self.coordinateRead(document.url) { try self.stage($0, args: args) }
        DispatchQueue.main.async { result(document.url.lastPathComponent) }
      } catch {
        self.sendError(error, operation: "stageIncoming", result: result)
      }
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "pick":
      DispatchQueue.main.async { self.pick(result) }
    case "discardSelection":
      let tickets = call.arguments as? [String] ?? []
      DispatchQueue.main.async {
        for ticket in tickets { self.selection.removeValue(forKey: ticket) }
        result(nil)
      }
    case "stageSelection", "linkSelection":
      DispatchQueue.main.async { self.accessSelection(call, result: result) }
    case "incomingCount":
      DispatchQueue.main.async { result(self.incoming.count) }
    case "stageIncoming":
      guard let args = call.arguments as? [String: Any] else {
        sendError(SourceError.io, operation: call.method, result: result)
        return
      }
      DispatchQueue.main.async { self.stageIncoming(args, result: result) }
    case "stage", "verify", "delete":
      queue.async {
        do {
          try self.access(call)
          DispatchQueue.main.async { result(nil) }
        } catch {
          self.sendError(error, operation: call.method, result: result)
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func sendError(_ error: Error, operation: String, result: @escaping FlutterResult) {
    let code = (error as? SourceError)?.rawValue ?? SourceError.io.rawValue
    let cause = error as NSError
    NSLog("EPUB source %@: %@ (%@/%ld)", operation, code, cause.domain, cause.code)
    DispatchQueue.main.async {
      result(FlutterError(code: code, message: nil, details: nil))
    }
  }

  private func coordinateRead(_ url: URL, _ read: @escaping (URL) throws -> Void) throws {
    var coordinationError: NSError?
    var operationError: Error?
    NSFileCoordinator(filePresenter: nil).coordinate(
      readingItemAt: url, options: .withoutChanges, error: &coordinationError
    ) { original in
      do { try read(original) } catch { operationError = error }
    }
    if let error = operationError { throw error }
    if let error = coordinationError {
      NSLog("EPUB read coordination failed (%@/%ld)", error.domain, error.code)
      throw SourceError.unavailable
    }
  }

  private func pick(_ result: @escaping FlutterResult) {
    guard pending == nil, selection.isEmpty else {
      result(FlutterError(code: "source_busy", message: nil, details: nil))
      return
    }
    let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive }
      .flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
    guard var presenter = root else {
      result(FlutterError(code: SourceError.unavailable.rawValue, message: nil, details: nil))
      return
    }
    while let next = presenter.presentedViewController { presenter = next }
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: [.epub], asCopy: false
    )
    picker.allowsMultipleSelection = true
    picker.delegate = self
    pending = result
    presenter.present(picker, animated: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let result = pending
    pending = nil
    result?([[String: String]]())
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let result = pending
    pending = nil
    let entries = urls.map { url in
      let ticket = UUID().uuidString
      selection[ticket] = url
      return ["name": url.lastPathComponent, "ticket": ticket]
    }
    result?(entries)
  }

  private func accessSelection(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let linking = call.method == "linkSelection"
    let args = call.arguments as? [String: Any] ?? [:]
    let id = linking ? call.arguments as? String : args["ticket"] as? String
    guard let ticket = id, let url = selection.removeValue(forKey: ticket) else {
      sendError(SourceError.unavailable, operation: call.method, result: result)
      return
    }
    queue.async {
      guard url.isFileURL, url.startAccessingSecurityScopedResource() else {
        self.sendError(SourceError.unavailable, operation: call.method, result: result)
        return
      }
      defer { url.stopAccessingSecurityScopedResource() }
      do {
        if linking {
          // On iOS the picker URL carries the scope; Apple's bookmark example
          // uses .minimalBookmark, not the macOS .withSecurityScope option.
          let token = try url.bookmarkData(options: .minimalBookmark).base64EncodedString()
          guard token.utf8.count <= 64 * 1024 else { throw SourceError.unavailable }
          DispatchQueue.main.async { result(token) }
        } else {
          try self.coordinateRead(url) { try self.stage($0, args: args) }
          DispatchQueue.main.async { result(nil) }
        }
      } catch {
        self.sendError(error, operation: call.method, result: result)
      }
    }
  }

  private func access(_ call: FlutterMethodCall) throws {
    guard let args = call.arguments as? [String: Any],
          let token = args["token"] as? String, token.utf8.count <= 64 * 1024,
          let data = Data(base64Encoded: token) else { throw SourceError.unavailable }
    var stale = false
    let url: URL
    do {
      url = try URL(resolvingBookmarkData: data, options: .withoutUI,
                    relativeTo: nil, bookmarkDataIsStale: &stale)
    } catch {
      let cause = error as NSError
      NSLog("EPUB bookmark resolution failed (%@/%ld)", cause.domain, cause.code)
      throw SourceError.unavailable
    }
    guard !stale, url.isFileURL, url.startAccessingSecurityScopedResource() else {
      throw SourceError.unavailable
    }
    defer { url.stopAccessingSecurityScopedResource() }

    let coordinator = NSFileCoordinator(filePresenter: nil)
    var coordinationError: NSError?
    var operationError: Error?
    if call.method == "delete" {
      coordinator.coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { original in
        do {
          try self.verify(original, args: args)
          do {
            try FileManager.default.removeItem(at: original)
          } catch {
            let cause = error as NSError
            NSLog("EPUB provider delete failed (%@/%ld)", cause.domain, cause.code)
            throw SourceError.deleteDenied
          }
        } catch { operationError = error }
      }
    } else {
      try coordinateRead(url) { original in
        if call.method == "stage" {
          try self.stage(original, args: args)
        } else {
          try self.verify(original, args: args)
        }
      }
      return
    }
    if let error = operationError { throw error }
    if let error = coordinationError {
      NSLog("EPUB coordination failed (%@/%ld)", error.domain, error.code)
      throw SourceError.unavailable
    }
  }

  private func stage(_ original: URL, args: [String: Any]) throws {
    guard let path = args["path"] as? String, let limit = args["limit"] as? Int,
          (1...Self.maxBytes).contains(limit) else { throw SourceError.io }
    let target = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
    let home = URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.resolvingSymlinksInPath()
    guard target.path.hasPrefix(home.path + "/"), target.lastPathComponent == "source.epub",
          target.deletingLastPathComponent().lastPathComponent.hasPrefix(".import-"),
          !FileManager.default.fileExists(atPath: target.path),
          FileManager.default.createFile(atPath: target.path, contents: nil) else { throw SourceError.io }
    let output = try FileHandle(forWritingTo: target)
    defer { output.closeFile() }
    try stream(original, limit: limit, onExceed: .tooLarge) { try output.write(contentsOf: $0) }
    try output.synchronize()
  }

  private func verify(_ original: URL, args: [String: Any]) throws {
    guard let size = args["size"] as? Int, (1...Self.maxBytes).contains(size),
          let expected = args["digest"] as? String else { throw SourceError.changed }
    var hash = SHA256()
    var length = 0
    try stream(original, limit: size, onExceed: .changed) { bytes in
      hash.update(data: bytes)
      length += bytes.count
    }
    let actual = hash.finalize().map { String(format: "%02x", Int($0)) }.joined()
    guard length == size, actual == expected else { throw SourceError.changed }
  }

  private func stream(
    _ original: URL, limit: Int, onExceed: SourceError, consume: (Data) throws -> Void
  ) throws {
    let input: FileHandle
    do {
      let values = try original.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard values.isRegularFile == true, values.isSymbolicLink != true else { throw SourceError.unavailable }
      input = try FileHandle(forReadingFrom: original)
    } catch {
      let cause = error as NSError
      NSLog("EPUB original unavailable (%@/%ld)", cause.domain, cause.code)
      throw SourceError.unavailable
    }
    defer { input.closeFile() }
    var length = 0
    while let bytes = try input.read(upToCount: 256 * 1024), !bytes.isEmpty {
      length += bytes.count
      if length > limit { throw onExceed }
      try consume(bytes)
    }
  }

  private enum SourceError: String, Error {
    case unavailable = "source_unavailable"
    case changed = "source_changed"
    case tooLarge = "source_too_large"
    case deleteDenied = "source_delete_denied"
    case io = "source_io"
  }
}
