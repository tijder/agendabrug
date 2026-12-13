import Cocoa
import EventKit
import FlutterMacOS

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var calendarBridge: CalendarBridge?
  private var shellBridge: ShellBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger
    calendarBridge = CalendarBridge(messenger: messenger)
    shellBridge = ShellBridge(messenger: messenger, window: self)

    self.title = "Agendabrug"
    self.isReleasedWhenClosed = false
    self.delegate = self

    super.awakeFromNib()

    // Started at login (see lib/services/launch_agent.dart): stay in the menu bar.
    if ProcessInfo.processInfo.environment["AGENDABRUG_HIDDEN"] == "1" {
      DispatchQueue.main.async { self.orderOut(nil) }
    }
  }

  /// Closing the window only hides it; the app lives on in the menu bar.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    orderOut(nil)
    return false
  }
}

/// The menu bar icon and its menu. Channel `agendabrug/shell`.
///
/// Dart → native: `setMenu` (the texts, so that they follow the app's language), `show`,
/// `hide`, `quit`. Native → Dart: `syncNow`.
final class ShellBridge: NSObject {
  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let statusLine = NSMenuItem(title: "Agendabrug", action: nil, keyEquivalent: "")
  private let syncItem = NSMenuItem(title: "Sync now", action: nil, keyEquivalent: "")
  private let openItem = NSMenuItem(title: "Open Agendabrug…", action: nil, keyEquivalent: "")
  private let quitItem = NSMenuItem(title: "Quit", action: nil, keyEquivalent: "q")

  init(messenger: FlutterBinaryMessenger, window: NSWindow) {
    channel = FlutterMethodChannel(name: "agendabrug/shell", binaryMessenger: messenger)
    self.window = window
    super.init()

    if let button = statusItem.button {
      if let image = NSImage(
        systemSymbolName: "calendar.badge.clock", accessibilityDescription: "Agendabrug")
      {
        image.isTemplate = true
        button.image = image
      } else {
        button.title = "AB"
      }
    }

    syncItem.action = #selector(syncNow)
    openItem.action = #selector(showWindow)
    quitItem.action = #selector(quit)
    for item in [syncItem, openItem, quitItem] {
      item.target = self
    }
    statusLine.isEnabled = false

    let menu = NSMenu()
    menu.autoenablesItems = false
    menu.addItem(statusLine)
    menu.addItem(NSMenuItem.separator())
    menu.addItem(syncItem)
    menu.addItem(openItem)
    menu.addItem(NSMenuItem.separator())
    menu.addItem(quitItem)
    statusItem.menu = menu

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setMenu":
      let args = call.arguments as? [String: Any] ?? [:]
      if let text = args["status"] as? String { statusLine.title = text }
      if let text = args["sync"] as? String { syncItem.title = text }
      if let text = args["open"] as? String { openItem.title = text }
      if let text = args["quit"] as? String { quitItem.title = text }
      if let busy = args["busy"] as? Bool { syncItem.isEnabled = !busy }
      result(nil)
    case "show":
      showWindow()
      result(nil)
    case "hide":
      window?.orderOut(nil)
      result(nil)
    case "quit":
      result(nil)
      quit()
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @objc private func syncNow() {
    channel.invokeMethod("syncNow", arguments: nil)
  }

  @objc private func showWindow() {
    NSApp.activate(ignoringOtherApps: true)
    window?.makeKeyAndOrderFront(nil)
  }

  @objc private func quit() {
    NSApp.terminate(nil)
  }
}

private struct BridgeFailure: Error {
  let code: String
  let message: String
}

/// The calendar store (EventKit). Channel `agendabrug/calendar`; the Dart side is
/// `lib/services/local/eventkit_gateway.dart`, which also documents the wire format.
final class CalendarBridge: NSObject {
  private let store = EKEventStore()
  private let channel: FlutterMethodChannel
  private let dayFormatter: DateFormatter

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "agendabrug/calendar", binaryMessenger: messenger)
    dayFormatter = DateFormatter()
    dayFormatter.calendar = Calendar(identifier: .gregorian)
    dayFormatter.locale = Locale(identifier: "en_US_POSIX")
    dayFormatter.dateFormat = "yyyy-MM-dd"
    super.init()

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(storeChanged), name: .EKEventStoreChanged, object: store)
  }

  @objc private func storeChanged() {
    DispatchQueue.main.async {
      self.channel.invokeMethod("storeChanged", arguments: nil)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    do {
      switch call.method {
      case "requestAccess":
        requestAccess(result)
      case "calendars":
        try requireAccess()
        result(calendars())
      case "events":
        try requireAccess()
        result(events(args))
      case "create":
        try requireAccess()
        result(try create(args))
      case "update":
        try requireAccess()
        try update(args)
        result(nil)
      case "delete":
        try requireAccess()
        try delete(args)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch let failure as BridgeFailure {
      result(FlutterError(code: failure.code, message: failure.message, details: nil))
    } catch {
      result(FlutterError(code: "failed", message: error.localizedDescription, details: nil))
    }
  }

  // MARK: access

  private func requestAccess(_ result: @escaping FlutterResult) {
    let done: (Bool, Error?) -> Void = { granted, _ in
      DispatchQueue.main.async { result(granted) }
    }
    if #available(macOS 14.0, *) {
      store.requestFullAccessToEvents(completion: done)
    } else {
      store.requestAccess(to: .event, completion: done)
    }
  }

  private func requireAccess() throws {
    let status = EKEventStore.authorizationStatus(for: .event)
    var granted = false
    if #available(macOS 14.0, *) {
      granted = status == .fullAccess
    } else {
      granted = status == .authorized
    }
    if !granted {
      throw BridgeFailure(code: "denied", message: "no access to the calendars")
    }
  }

  // MARK: reading

  private func calendars() -> [[String: Any]] {
    return store.calendars(for: .event).map { calendar in
      [
        "id": calendar.calendarIdentifier,
        "title": calendar.title,
        "source": opt(calendar.source)?.title ?? "",
        "writable": calendar.allowsContentModifications,
        "outOfOffice": calendar.supportedEventAvailabilities.contains(.unavailable),
        "color": hex(calendar.color),
      ]
    }
  }

  private func events(_ args: [String: Any]) -> [[String: Any]] {
    let ids = Set(args["calendarIds"] as? [String] ?? [])
    let calendars = store.calendars(for: .event).filter { ids.contains($0.calendarIdentifier) }
    guard !calendars.isEmpty, let from = number(args["from"]), let to = number(args["to"]) else {
      return []
    }
    let predicate = store.predicateForEvents(
      withStart: date(from), end: date(to), calendars: calendars)
    return store.events(matching: predicate).map(describe)
  }

  private func describe(_ event: EKEvent) -> [String: Any] {
    var myStatus = "none"
    if let me = event.attendees?.first(where: { $0.isCurrentUser }) {
      switch me.participantStatus {
      case .accepted: myStatus = "accepted"
      case .tentative: myStatus = "tentative"
      case .declined: myStatus = "declined"
      case .pending: myStatus = "pending"
      default: myStatus = "unknown"
      }
    }
    // "Show as": free, busy, tentative or, where the account has it, out of office.
    var availability = "busy"
    switch event.availability {
    case .free: availability = "free"
    case .tentative: availability = "tentative"
    case .unavailable: availability = "unavailable"
    default: availability = "busy"
    }
    let recurring = event.hasRecurrenceRules || event.isDetached
    let identifier: String = opt(event.eventIdentifier) ?? ""
    let externalIdentifier: String = opt(event.calendarItemExternalIdentifier) ?? identifier

    var map: [String: Any] = [
      "id": identifier,
      "externalId": externalIdentifier,
      "calendarId": opt(event.calendar)?.calendarIdentifier ?? "",
      "title": opt(event.title) ?? "",
      "start": ms(event.startDate),
      "end": ms(event.endDate),
      "allDay": event.isAllDay,
      "startDay": dayFormatter.string(from: event.startDate),
      "endDay": dayFormatter.string(from: event.endDate),
      "recurring": recurring,
      "hasAttendees": event.hasAttendees,
      "organizerIsMe": event.organizer?.isCurrentUser ?? false,
      "myStatus": myStatus,
      "writable": opt(event.calendar)?.allowsContentModifications ?? false,
      "cancelled": event.status == .canceled,
      "availability": availability,
    ]
    if let location = event.location { map["location"] = location }
    if let notes = event.notes { map["notes"] = notes }
    if let url = event.url { map["url"] = url.absoluteString }
    if recurring, let occurrence = opt(event.occurrenceDate) { map["occurrence"] = ms(occurrence) }
    return map
  }

  // MARK: writing

  private func create(_ args: [String: Any]) throws -> [String: Any] {
    guard let id = args["calendarId"] as? String, let calendar = store.calendar(withIdentifier: id)
    else {
      throw BridgeFailure(code: "notFound", message: "calendar")
    }
    let event = EKEvent(eventStore: store)
    event.calendar = calendar
    if calendar.supportedEventAvailabilities.contains(.busy) {
      event.availability = .busy
    }
    try apply(args, to: event)
    try store.save(event, span: .thisEvent, commit: true)
    let identifier: String = opt(event.eventIdentifier) ?? ""
    let externalIdentifier: String = opt(event.calendarItemExternalIdentifier) ?? identifier
    return ["id": identifier, "externalId": externalIdentifier]
  }

  private func update(_ args: [String: Any]) throws {
    guard let event = find(args) else { return }
    try apply(args, to: event)
    try store.save(event, span: .thisEvent, commit: true)
  }

  private func delete(_ args: [String: Any]) throws {
    guard let event = find(args) else { return }
    try store.remove(event, span: .thisEvent, commit: true)
  }

  private func apply(_ args: [String: Any], to event: EKEvent) throws {
    event.title = args["title"] as? String ?? ""
    let location = args["location"] as? String ?? ""
    event.location = location.isEmpty ? nil : location

    let allDay = args["allDay"] as? Bool ?? false
    event.isAllDay = allDay
    if allDay {
      guard let startDay = args["startDay"] as? String,
        let endDay = args["endDay"] as? String,
        let start = dayFormatter.date(from: startDay),
        let end = dayFormatter.date(from: endDay)
      else {
        throw BridgeFailure(code: "invalid", message: "all-day dates")
      }
      event.startDate = start
      event.endDate = end
    } else {
      guard let start = number(args["start"]), let end = number(args["end"]) else {
        throw BridgeFailure(code: "invalid", message: "start/end")
      }
      event.startDate = date(start)
      event.endDate = date(end)
    }
    if let notes = args["notes"] as? String {
      event.notes = notes
    }
    // "Unavailable" is what Exchange shows as out of office. Left alone when the caller
    // does not say, and when the calendar's account has no such state.
    if let outOfOffice = args["outOfOffice"] as? Bool {
      let wanted: EKEventAvailability = outOfOffice ? .unavailable : .busy
      let supported = opt(event.calendar)?.supportedEventAvailabilities ?? []
      if supported.contains(outOfOffice ? .unavailable : .busy) {
        event.availability = wanted
      }
    }
  }

  /// A single event is found by its identifier. One occurrence of a series shares that
  /// identifier with all the others, so it is looked up around where it was last seen and
  /// recognised by its original date.
  private func find(_ args: [String: Any]) -> EKEvent? {
    let id = args["id"] as? String ?? ""
    let externalId = args["externalId"] as? String ?? ""
    guard let occurrence = number(args["occurrence"]) else {
      if let event = store.event(withIdentifier: id) { return event }
      return store.calendarItems(withExternalIdentifier: externalId)
        .compactMap { $0 as? EKEvent }.first
    }
    let around = date(number(args["lastStart"]) ?? occurrence)
    let predicate = store.predicateForEvents(
      withStart: around.addingTimeInterval(-2 * 86400),
      end: around.addingTimeInterval(2 * 86400),
      calendars: nil)
    return store.events(matching: predicate).first { event in
      let sameSeries =
        event.calendarItemExternalIdentifier == externalId || event.eventIdentifier == id
      guard sameSeries, let original = opt(event.occurrenceDate) else { return false }
      return abs(ms(original) - occurrence) < 1000
    }
  }

  // MARK: helpers

  /// EventKit marks many properties as implicitly unwrapped. Going through an explicit
  /// optional reads them safely, whatever the SDK in use declares.
  private func opt<T>(_ value: T?) -> T? {
    return value
  }

  private func number(_ value: Any?) -> Int? {
    return (value as? NSNumber)?.intValue
  }

  private func date(_ milliseconds: Int) -> Date {
    return Date(timeIntervalSince1970: Double(milliseconds) / 1000)
  }

  private func ms(_ date: Date) -> Int {
    return Int((date.timeIntervalSince1970 * 1000).rounded())
  }

  private func hex(_ color: NSColor?) -> String {
    guard let rgb = color?.usingColorSpace(.sRGB) else { return "" }
    return String(
      format: "#%02X%02X%02X",
      Int((rgb.redComponent * 255).rounded()),
      Int((rgb.greenComponent * 255).rounded()),
      Int((rgb.blueComponent * 255).rounded()))
  }
}
