import AVFoundation
import CoreLocation
import EventKit
import Flutter
import MediaPlayer
import Speech
import UIKit
import UserNotifications
import WatchConnectivity

final class FridayNativePlugin: NSObject,
  FlutterPlugin,
  FlutterStreamHandler,
  SFSpeechRecognizerDelegate,
  AVSpeechSynthesizerDelegate,
  AVAudioPlayerDelegate,
  CLLocationManagerDelegate,
  WCSessionDelegate {

  private var eventSink: FlutterEventSink?
  private let audioEngine = AVAudioEngine()
  private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
  private let speechSynthesizer = AVSpeechSynthesizer()
  private var cloudAudioPlayer: AVAudioPlayer?
  private let locationManager = CLLocationManager()
  private let eventStore = EKEventStore()
  private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
  private var recognitionTask: SFSpeechRecognitionTask?
  private var restartWorkItem: DispatchWorkItem?
  private var pendingLocationResult: FlutterResult?
  private var pendingCoordinateResult: FlutterResult?
  private var monitoring = false
  private var manualListening = false
  private var isSpeaking = false
  private var vadSensitivity: Float = 0.56

  static func register(with registrar: FlutterPluginRegistrar) {
    let methodChannel = FlutterMethodChannel(
      name: "airport_ledger/friday",
      binaryMessenger: registrar.messenger()
    )
    let eventChannel = FlutterEventChannel(
      name: "airport_ledger/friday_events",
      binaryMessenger: registrar.messenger()
    )
    let instance = FridayNativePlugin()
    registrar.addMethodCallDelegate(instance, channel: methodChannel)
    eventChannel.setStreamHandler(instance)
  }

  override init() {
    super.init()
    speechRecognizer?.delegate = self
    speechSynthesizer.delegate = self
    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    if WCSession.isSupported() {
      WCSession.default.delegate = self
      WCSession.default.activate()
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    eventSink = events
    sendEvent(["type": "ready"])
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    eventSink = nil
    return nil
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "permissionStatus":
      result(permissionStatus())
    case "requestPermission":
      requestPermission(arguments["permission"] as? String ?? "", result: result)
    case "currentLocation":
      requestCurrentLocation(result: result)
    case "appIsForeground":
      DispatchQueue.main.async {
        result(UIApplication.shared.applicationState == .active)
      }
    case "startMonitoring":
      vadSensitivity = Float(arguments["sensitivity"] as? Double ?? 0.56)
      let input = arguments["inputSource"] as? String ?? "automatic"
      let output = arguments["outputSource"] as? String ?? "automatic"
      result(startMonitoring(inputSource: input, outputSource: output))
    case "stopMonitoring":
      stopMonitoring()
      result(nil)
    case "startManualListening":
      result(startManualListening())
    case "speak":
      speak(
        arguments["text"] as? String ?? "",
        style: arguments["style"] as? String ?? "britishButler"
      )
      result(nil)
    case "playBase64Audio":
      playBase64Audio(
        arguments["audioBase64"] as? String ?? "",
        result: result
      )
    case "stopSpeaking":
      stopSpeaking()
      result(nil)
    case "musicCommand":
      musicCommand(
        arguments["command"] as? String ?? "",
        query: arguments["query"] as? String ?? ""
      ) { success in
        DispatchQueue.main.async { result(success) }
      }
    case "readTodayEvents":
      result(readTodayEvents())
    case "createCalendarEvent":
      createCalendarEvent(
        title: arguments["title"] as? String ?? "",
        startMillis: arguments["startMillis"] as? Double ?? 0,
        endMillis: arguments["endMillis"] as? Double ?? 0,
        result: result
      )
    case "watchStatus":
      result(watchStatus())
    case "sendWatchMessage":
      sendWatchMessage(arguments)
      result(nil)
    case "openAppSettings":
      guard let url = URL(string: UIApplication.openSettingsURLString) else {
        result(false)
        return
      }
      UIApplication.shared.open(url, options: [:]) { opened in
        DispatchQueue.main.async { result(opened) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func permissionStatus() -> [String: Bool] {
    let microphone: Bool
    if #available(iOS 17.0, *) {
      microphone = AVAudioApplication.shared.recordPermission == .granted
    } else {
      microphone = AVAudioSession.sharedInstance().recordPermission == .granted
    }
    let calendar: Bool
    if #available(iOS 17.0, *) {
      calendar = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    } else {
      calendar = EKEventStore.authorizationStatus(for: .event) == .authorized
    }
    return [
      "microphone": microphone,
      "speech": SFSpeechRecognizer.authorizationStatus() == .authorized,
      "calendar": calendar,
      "location": locationManager.authorizationStatus == .authorizedWhenInUse ||
        locationManager.authorizationStatus == .authorizedAlways,
      "notifications": false,
    ]
  }

  private func requestPermission(_ permission: String, result: @escaping FlutterResult) {
    switch permission {
    case "microphone":
      if #available(iOS 17.0, *) {
        AVAudioApplication.requestRecordPermission { granted in
          DispatchQueue.main.async { result(granted) }
        }
      } else {
        AVAudioSession.sharedInstance().requestRecordPermission { granted in
          DispatchQueue.main.async { result(granted) }
        }
      }
    case "speech":
      SFSpeechRecognizer.requestAuthorization { status in
        DispatchQueue.main.async { result(status == .authorized) }
      }
    case "calendar":
      if #available(iOS 17.0, *) {
        eventStore.requestFullAccessToEvents { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      } else {
        eventStore.requestAccess(to: .event) { granted, _ in
          DispatchQueue.main.async { result(granted) }
        }
      }
    case "location":
      pendingLocationResult = result
      locationManager.requestWhenInUseAuthorization()
    case "notifications":
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
        DispatchQueue.main.async { result(granted) }
      }
    default:
      result(false)
    }
  }

  private func requestCurrentLocation(result: @escaping FlutterResult) {
    let status = locationManager.authorizationStatus
    if status == .authorizedWhenInUse || status == .authorizedAlways {
      pendingCoordinateResult = result
      locationManager.requestLocation()
    } else if status == .notDetermined {
      pendingCoordinateResult = result
      locationManager.requestWhenInUseAuthorization()
    } else {
      result(nil)
    }
  }

  private func startMonitoring(inputSource: String, outputSource: String) -> Bool {
    guard permissionStatus()["microphone"] == true,
          permissionStatus()["speech"] == true,
          speechRecognizer?.isAvailable == true else {
      sendEvent([
        "type": "notice",
        "message": "请先允许麦克风和语音识别权限，再开启 Friday 值班监听",
      ])
      return false
    }
    do {
      monitoring = true
      manualListening = false
      try configureAudioSession(
        monitor: true,
        inputSource: inputSource,
        outputSource: outputSource,
        duckOthers: false
      )
      try beginRecognition(manual: false)
      sendEvent(["type": "state", "message": "monitoring_started"])
      return true
    } catch {
      monitoring = false
      sendEvent([
        "type": "notice",
        "message": "Friday 监听启动失败：\(error.localizedDescription)",
      ])
      return false
    }
  }

  private func startManualListening() -> Bool {
    guard permissionStatus()["microphone"] == true,
          permissionStatus()["speech"] == true,
          speechRecognizer?.isAvailable == true else {
      sendEvent([
        "type": "notice",
        "message": "需要麦克风和语音识别权限才能手动说话",
      ])
      return false
    }
    do {
      manualListening = true
      try configureAudioSession(
        monitor: monitoring,
        inputSource: "automatic",
        outputSource: "automatic",
        duckOthers: false
      )
      try beginRecognition(manual: true)
      return true
    } catch {
      manualListening = false
      sendEvent([
        "type": "notice",
        "message": "无法开始收音：\(error.localizedDescription)",
      ])
      return false
    }
  }

  private func stopMonitoring() {
    monitoring = false
    manualListening = false
    stopRecognition()
    if !isSpeaking {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    sendEvent(["type": "level", "level": 0.0])
  }

  private func beginRecognition(manual: Bool) throws {
    restartWorkItem?.cancel()
    restartWorkItem = nil
    recognitionTask?.cancel()
    recognitionTask = nil
    recognitionRequest = nil

    guard let speechRecognizer = speechRecognizer, speechRecognizer.isAvailable else {
      throw NSError(
        domain: "FridayNativePlugin",
        code: 1001,
        userInfo: [NSLocalizedDescriptionKey: "系统语音识别暂不可用"]
      )
    }

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = false
    if speechRecognizer.supportsOnDeviceRecognition {
      request.requiresOnDeviceRecognition = true
    }
    recognitionRequest = request

    let inputNode = audioEngine.inputNode
    inputNode.removeTap(onBus: 0)
    let format = inputNode.inputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else {
      throw NSError(
        domain: "FridayNativePlugin",
        code: 1002,
        userInfo: [NSLocalizedDescriptionKey: "没有可用的麦克风输入"]
      )
    }
    inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      guard let self = self else { return }
      if self.isSpeaking {
        self.sendEvent(["type": "level", "level": 0.0])
        return
      }
      request.append(buffer)
      let level = self.normalizedLevel(buffer: buffer)
      self.sendEvent(["type": "level", "level": Double(level)])
    }

    audioEngine.prepare()
    try audioEngine.start()
    recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
      guard let self = self else { return }
      if self.isSpeaking {
        return
      }
      if let result = result, result.isFinal {
        let transcript = result.bestTranscription.formattedString
        if !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          self.sendEvent([
            "type": manual ? "manual_transcript" : "transcript",
            "text": transcript,
          ])
        }
        if manual {
          self.manualListening = false
          if !self.monitoring {
            self.stopRecognition()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
          } else {
            self.scheduleRecognitionRestart()
          }
        } else {
          self.scheduleRecognitionRestart()
        }
      } else if error != nil {
        let nsError = error as NSError?
        if nsError?.code == 216 || nsError?.code == 301 {
          return
        }
        if self.monitoring || self.manualListening {
          self.scheduleRecognitionRestart()
        }
      }
    }
  }

  private func scheduleRecognitionRestart() {
    restartWorkItem?.cancel()
    let item = DispatchWorkItem { [weak self] in
      guard let self = self, (self.monitoring || self.manualListening), !self.isSpeaking else {
        return
      }
      do {
        try self.beginRecognition(manual: self.manualListening)
      } catch {
        self.sendEvent([
          "type": "notice",
          "message": "后台监听已中断，请重新开启：\(error.localizedDescription)",
        ])
        self.monitoring = false
        self.manualListening = false
      }
    }
    restartWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
  }

  private func stopRecognition() {
    restartWorkItem?.cancel()
    restartWorkItem = nil
    if audioEngine.isRunning {
      audioEngine.stop()
    }
    audioEngine.inputNode.removeTap(onBus: 0)
    recognitionRequest?.endAudio()
    recognitionTask?.cancel()
    recognitionRequest = nil
    recognitionTask = nil
  }

  private func normalizedLevel(buffer: AVAudioPCMBuffer) -> Float {
    guard let channel = buffer.floatChannelData?[0] else { return 0 }
    let count = Int(buffer.frameLength)
    guard count > 0 else { return 0 }
    var sum: Float = 0
    for index in 0..<count {
      let sample = channel[index]
      sum += sample * sample
    }
    let rms = sqrt(sum / Float(count))
    let db = 20 * log10(max(rms, 0.000_001))
    return max(0, min(1, (db + 55) / 45))
  }

  private func configureAudioSession(
    monitor: Bool,
    inputSource: String,
    outputSource: String,
    duckOthers: Bool
  ) throws {
    let session = AVAudioSession.sharedInstance()
    var options: AVAudioSession.CategoryOptions = [.allowBluetooth, .allowBluetoothA2DP]
    if monitor {
      options.insert(.defaultToSpeaker)
    }
    if duckOthers {
      options.insert(.duckOthers)
    }
    try session.setCategory(
      .playAndRecord,
      mode: monitor ? .measurement : .spokenAudio,
      options: options
    )
    try session.setActive(true)

    if monitor {
      if let inputs = session.availableInputs {
        let preferred: AVAudioSession.Port?
        switch inputSource {
        case "builtInMicrophone":
          preferred = .builtInMic
        case "bluetoothHeadsetMicrophone", "externalBluetoothAdapter":
          preferred = .bluetoothHFP
        default:
          preferred = nil
        }
        if let preferred = preferred,
           let port = inputs.first(where: { $0.portType == preferred }) {
          try? session.setPreferredInput(port)
        }
      }
      if outputSource == "phoneSpeaker" {
        try? session.overrideOutputAudioPort(.speaker)
      } else {
        try? session.overrideOutputAudioPort(.none)
      }
    }
  }

  private func speak(_ text: String, style: String) {
    let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleaned.isEmpty else { return }
    isSpeaking = true
    sendEvent(["type": "speech_start"])
    do {
      try configureAudioSession(
        monitor: monitoring,
        inputSource: "automatic",
        outputSource: "automatic",
        duckOthers: true
      )
    } catch {
      // AVSpeechSynthesizer can still use the default session as a fallback.
    }
    if speechSynthesizer.isSpeaking {
      speechSynthesizer.stopSpeaking(at: .immediate)
    }
    let utterance = AVSpeechUtterance(string: cleaned)
    let containsChinese = cleaned.range(of: "\\p{Han}", options: .regularExpression) != nil
    utterance.voice = AVSpeechSynthesisVoice(language: containsChinese ? "zh-CN" : "en-GB")
    utterance.pitchMultiplier = style == "calmOperations" ? 0.88 : 0.8
    switch style {
    case "concise":
      utterance.rate = containsChinese ? 0.52 : 0.54
    case "calmOperations":
      utterance.rate = containsChinese ? 0.47 : 0.5
    default:
      utterance.rate = containsChinese ? 0.45 : 0.47
    }
    utterance.volume = 0.96
    speechSynthesizer.speak(utterance)
  }

  private func playBase64Audio(_ encoded: String, result: @escaping FlutterResult) {
    guard let data = Data(base64Encoded: encoded) else {
      result(false)
      return
    }
    do {
      try configureAudioSession(
        monitor: monitoring,
        inputSource: "automatic",
        outputSource: "automatic",
        duckOthers: true
      )
      cloudAudioPlayer?.stop()
      let player = try AVAudioPlayer(data: data)
      player.delegate = self
      cloudAudioPlayer = player
      isSpeaking = true
      sendEvent(["type": "speech_start"])
      guard player.prepareToPlay(), player.play() else {
        isSpeaking = false
        cloudAudioPlayer = nil
        sendEvent(["type": "speech_end"])
        result(false)
        return
      }
      result(true)
    } catch {
      isSpeaking = false
      cloudAudioPlayer = nil
      sendEvent(["type": "speech_end"])
      result(false)
    }
  }

  private func stopSpeaking() {
    speechSynthesizer.stopSpeaking(at: .immediate)
    if let player = cloudAudioPlayer, player.isPlaying {
      player.stop()
      finishSpeaking()
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    finishSpeaking()
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    finishSpeaking()
  }

  func audioPlayerDidFinishPlaying(
    _ player: AVAudioPlayer,
    successfully flag: Bool
  ) {
    if player === cloudAudioPlayer {
      finishSpeaking()
    }
  }

  func audioPlayerDecodeErrorDidOccur(
    _ player: AVAudioPlayer,
    error: Error?
  ) {
    if player === cloudAudioPlayer {
      finishSpeaking()
    }
  }

  private func finishSpeaking() {
    guard isSpeaking else { return }
    isSpeaking = false
    cloudAudioPlayer = nil
    if monitoring {
      try? configureAudioSession(
        monitor: true,
        inputSource: "automatic",
        outputSource: "automatic",
        duckOthers: false
      )
    } else {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    sendEvent(["type": "speech_end"])
  }

  private func musicCommand(
    _ command: String,
    query: String,
    completion: @escaping (Bool) -> Void
  ) {
    DispatchQueue.main.async {
      let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
      let url: URL?
      switch command {
      case "play-query":
        url = URL(string: "orpheus://search?keyword=\(encoded)") ??
          URL(string: "music://")
      case "play":
        url = URL(string: "music://")
      default:
        self.sendEvent([
          "type": "notice",
          "message": "iOS 不允许其他 App 静默发送暂停、上一首或下一首，请打开音乐 App 手动确认",
        ])
        completion(false)
        return
      }
      guard let target = url else {
        completion(false)
        return
      }
      UIApplication.shared.open(target, options: [:]) { opened in
        completion(opened)
      }
    }
  }

  private func calendarAccessGranted() -> Bool {
    if #available(iOS 17.0, *) {
      return EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }
    return EKEventStore.authorizationStatus(for: .event) == .authorized
  }

  private func readTodayEvents() -> [[String: Any]] {
    guard calendarAccessGranted() else {
      sendEvent([
        "type": "notice",
        "message": "未获得日历读取权限，可在 Friday 设置中请求权限",
      ])
      return []
    }
    let calendar = Calendar.current
    let start = calendar.startOfDay(for: Date())
    guard let end = calendar.date(byAdding: .day, value: 1, to: start) else {
      return []
    }
    let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
    let events = eventStore.events(matching: predicate).sorted { $0.startDate < $1.startDate }
    return events.prefix(20).map { event in
      [
        "title": event.title ?? "未命名日程",
        "startMillis": event.startDate.timeIntervalSince1970 * 1000,
        "endMillis": event.endDate.timeIntervalSince1970 * 1000,
      ]
    }
  }

  private func createCalendarEvent(
    title: String,
    startMillis: Double,
    endMillis: Double,
    result: @escaping FlutterResult
  ) {
    guard calendarAccessGranted(),
          let calendar = eventStore.defaultCalendarForNewEvents else {
      result(false)
      return
    }
    let event = EKEvent(eventStore: eventStore)
    event.calendar = calendar
    event.title = title
    event.startDate = Date(timeIntervalSince1970: startMillis / 1000)
    event.endDate = Date(timeIntervalSince1970: endMillis / 1000)
    do {
      try eventStore.save(event, span: .thisEvent)
      result(true)
    } catch {
      result(false)
    }
  }

  private func watchStatus() -> [String: Bool] {
    guard WCSession.isSupported() else {
      return ["supported": false, "activated": false, "reachable": false]
    }
    return [
      "supported": true,
      "activated": WCSession.default.activationState == .activated,
      "reachable": WCSession.default.isReachable,
    ]
  }

  private func sendWatchMessage(_ message: [String: Any]) {
    guard WCSession.isSupported(),
          WCSession.default.activationState == .activated,
          WCSession.default.isReachable else {
      return
    }
    WCSession.default.sendMessage(message, replyHandler: nil)
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    let status = manager.authorizationStatus
    guard status != .notDetermined else { return }
    if let result = pendingLocationResult {
      pendingLocationResult = nil
      DispatchQueue.main.async {
        result(status == .authorizedWhenInUse || status == .authorizedAlways)
      }
    }
    if let result = pendingCoordinateResult {
      if status == .authorizedWhenInUse || status == .authorizedAlways {
        manager.requestLocation()
      } else {
        pendingCoordinateResult = nil
        DispatchQueue.main.async { result(nil) }
      }
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let result = pendingCoordinateResult, let location = locations.last else {
      return
    }
    pendingCoordinateResult = nil
    DispatchQueue.main.async {
      result([
        "latitude": location.coordinate.latitude,
        "longitude": location.coordinate.longitude,
      ])
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard let result = pendingCoordinateResult else { return }
    pendingCoordinateResult = nil
    DispatchQueue.main.async { result(nil) }
  }

  func session(
    _ session: WCSession,
    activationDidCompleteWith activationState: WCSessionActivationState,
    error: Error?
  ) {
    sendEvent([
      "type": "watch_state",
      "text": activationState == .activated ? "activated" : "inactive",
    ])
  }

  func sessionDidBecomeInactive(_ session: WCSession) {}

  func sessionDidDeactivate(_ session: WCSession) {
    WCSession.default.activate()
  }

  func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
    if let text = message["text"] as? String {
      sendEvent(["type": "watch_message", "text": text])
    }
  }

  private func sendEvent(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.eventSink?(payload)
    }
  }
}
