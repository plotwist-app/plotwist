//
//  SpeechDictation.swift
//  Plotwist
//
//  Turns speech into text live, in the app's language. Used by Together's
//  "in your own words" so a group can say what they want instead of typing.
//

import AVFoundation
import Observation
import Speech

@MainActor
@Observable
final class SpeechDictation {
  enum State: Equatable {
    case idle
    case listening
    case denied
    case unavailable
  }

  private(set) var state: State = .idle
  /// What has been heard so far in the current session.
  private(set) var transcript = ""

  private let audioEngine = AVAudioEngine()
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var silenceTimer: Timer?

  var isListening: Bool { state == .listening }

  func toggle(language: Language) async {
    if isListening {
      stop()
    } else {
      await start(language: language)
    }
  }

  func start(language: Language) async {
    guard !isListening else { return }
    transcript = ""

    guard await Self.requestPermissions() else {
      state = .denied
      return
    }
    guard
      let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language.rawValue)),
      recognizer.isAvailable
    else {
      state = .unavailable
      return
    }

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode: .measurement, options: .duckOthers)
      try session.setActive(true, options: .notifyOthersOnDeactivation)

      let request = SFSpeechAudioBufferRecognitionRequest()
      request.shouldReportPartialResults = true
      request.addsPunctuation = true
      self.request = request

      let input = audioEngine.inputNode
      let format = input.outputFormat(forBus: 0)
      input.removeTap(onBus: 0)
      input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
        request.append(buffer)
      }
      audioEngine.prepare()
      try audioEngine.start()

      task = recognizer.recognitionTask(with: request) { [weak self] result, error in
        let text = result?.bestTranscription.formattedString
        let isFinal = result?.isFinal ?? false
        Task { @MainActor in
          guard let self else { return }
          if let text {
            self.transcript = text
            self.restartSilenceTimer()
          }
          if error != nil || isFinal { self.stop() }
        }
      }
      state = .listening
      restartSilenceTimer()
    } catch {
      stop()
      state = .unavailable
    }
  }

  func stop() {
    silenceTimer?.invalidate()
    silenceTimer = nil
    if audioEngine.isRunning {
      audioEngine.stop()
      audioEngine.inputNode.removeTap(onBus: 0)
    }
    request?.endAudio()
    request = nil
    task?.finish()
    task = nil
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    if state == .listening { state = .idle }
  }

  /// Stops on its own after a few seconds without new words.
  private func restartSilenceTimer() {
    silenceTimer?.invalidate()
    silenceTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: false) { [weak self] _ in
      Task { @MainActor in self?.stop() }
    }
  }

  private static func requestPermissions() async -> Bool {
    let speech = await withCheckedContinuation { continuation in
      SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
    }
    guard speech == .authorized else { return false }
    return await AVAudioApplication.requestRecordPermission()
  }
}
