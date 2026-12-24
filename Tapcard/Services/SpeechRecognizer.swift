import Foundation
import Speech
import AVFoundation
import Observation

/// Live dictation for hands-free capture: on-device speech recognition that
/// stops by itself when the speaker pauses. Contact names and tags are given
/// as contextual strings so "Natalie Oh" or "Copilot" are heard right.
///
/// The audio tap and the recognition callback run off the main actor; they
/// are built in `nonisolated` helpers so Swift 6 doesn't infer main-actor
/// isolation for them (which traps at runtime on the audio thread).
@MainActor
@Observable
final class SpeechRecognizer {
    enum Phase: Equatable {
        case idle
        case listening
        case finished
        case unavailable(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var transcript = ""
    var contextualStrings: [String] = []

    private let recognizer = SFSpeechRecognizer(locale: Locale.current)
        ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var stopTimer: Task<Void, Never>?

    /// Waits this long for the first word, then this long after each word.
    private let firstWordTimeout: Duration = .seconds(7)
    private let pauseTimeout: Duration = .seconds(1.6)

    var isListening: Bool { phase == .listening }

    func start() async {
        cancel()
        transcript = ""
        guard await Self.authorize() else {
            phase = .unavailable("Allow Microphone and Speech Recognition for LahLah Card in Settings to speak instead of typing.")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            phase = .unavailable("Speech recognition isn't available right now.")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            request.contextualStrings = Array(contextualStrings.prefix(100))
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }

            let engine = AVAudioEngine()
            Self.installTap(on: engine.inputNode, feeding: request)
            engine.prepare()
            try engine.start()

            self.engine = engine
            self.request = request
            phase = .listening
            task = Self.recognize(with: recognizer, request: request) { [weak self] text, isFinal, failed in
                Task { @MainActor in self?.handle(text: text, isFinal: isFinal, failed: failed) }
            }
            scheduleStop(after: firstWordTimeout)
        } catch {
            stopAudio()
            phase = .unavailable("Couldn't start the microphone: \(error.localizedDescription)")
        }
    }

    /// Stop now and keep what was heard.
    func finish() {
        guard phase == .listening else { return }
        stopAudio()
        phase = .finished
    }

    /// Stop and forget.
    func cancel() {
        stopAudio()
        phase = .idle
    }

    /// Stops and forgets what was heard (a wrong dictation, cleared with ✕).
    func clear() {
        cancel()
        transcript = ""
    }

    private func handle(text: String?, isFinal: Bool, failed: Bool) {
        guard phase == .listening else { return }
        if let text, !text.isEmpty {
            transcript = text
            scheduleStop(after: pauseTimeout)
        }
        if isFinal || failed { finish() }
    }

    private func scheduleStop(after delay: Duration) {
        stopTimer?.cancel()
        stopTimer = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    private func stopAudio() {
        stopTimer?.cancel()
        stopTimer = nil
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        task?.cancel()
        engine = nil
        request = nil
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Off the main actor

    private nonisolated static func authorize() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    private nonisolated static func installTap(on input: AVAudioInputNode,
                                               feeding request: SFSpeechAudioBufferRecognitionRequest) {
        nonisolated(unsafe) let request = request
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    private nonisolated static func recognize(
        with recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        onResult: @escaping @Sendable (String?, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            onResult(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }
}
