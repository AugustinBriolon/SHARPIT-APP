import Accelerate
import AVFoundation
import Observation
import QuartzCore
import Speech

/// What the composer's one round button does, from what the athlete has on hand.
///
/// One control, four meanings, never two buttons: an empty field offers the microphone, words
/// offer to send, listening offers to stop, and while the coach answers the button waits.
enum CoachComposerAction: Equatable {
    case dictate
    case stopDictation
    case send
    case waiting

    init(isReplying: Bool, isDictating: Bool, draft: String) {
        if isReplying {
            self = .waiting
        } else if isDictating {
            self = .stopDictation
        } else if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self = .dictate
        } else {
            self = .send
        }
    }

    var symbol: String {
        switch self {
        case .dictate: "mic"
        case .stopDictation: "waveform"
        case .send: "arrow.up"
        case .waiting: "stop.fill"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .dictate: String(localized: "Dicter un message")
        case .stopDictation: String(localized: "Arrêter la dictée")
        case .send: String(localized: "Envoyer")
        case .waiting: String(localized: "Arrêter la réponse")
        }
    }

    /// Filled with the brand colour when it is the way forward: sending, listening, or stopping.
    var isProminent: Bool { self == .send || self == .stopDictation || self == .waiting }
}

/// Return sends; a paste that brings newlines stays in the field for editing.
enum CoachComposerDraft {
    /// True only when the athlete pressed Return at the end of a line with no prior newlines
    /// (not when a paste or edit inserted `\n` inside the draft).
    static func shouldSendOnNewline(old: String, new: String) -> Bool {
        guard new.hasSuffix("\n"), !old.contains("\n") else { return false }
        return String(new.dropLast()) == old
    }
}

/// Dictation into the coach's composer, in French, on the device when it can.
///
/// The words heard are written into the draft as they come, after what was already typed, and
/// the athlete sends them as they would typed ones. Nothing is recorded or kept.
@MainActor
@Observable
final class CoachDictation {
    private(set) var isListening = false
    /// Why dictation cannot start, in words the athlete can act on.
    private(set) var failure: String?
    /// The microphone's level as the composer's dots read it.
    private(set) var meter = DictationLevelMeter()
    @ObservationIgnored private var levelTask: Task<Void, Never>?
    /// What the field held before this dictation: what a cancel gives back.
    @ObservationIgnored private var typedBefore: String?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "fr-FR"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var listeningTask: Task<Void, Never>?
    private var hasTap = false

    /// The draft once dictation has added `heard` after what was typed before it.
    nonisolated static func merged(typed: String, heard: String) -> String {
        let base = typed.trimmingCharacters(in: .whitespaces)
        let words = heard.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return typed }
        return base.isEmpty ? words : "\(base) \(words)"
    }

    /// Hardware that can feed a tap (simulator without a mic reports a zero rate).
    nonisolated static func canTap(_ format: AVAudioFormat) -> Bool {
        format.sampleRate > 0 && format.channelCount > 0
    }

    /// Starts listening; `onText` receives the draft rewritten with what has been heard so far.
    func start(typed: String, onText: @escaping @MainActor (String) -> Void) async {
        guard !isListening else { return }
        typedBefore = typed
        failure = nil
        guard await Self.authorized() else {
            failure = String(localized: "Autorise le micro et la reconnaissance vocale dans Réglages pour dicter.")
            return
        }
        guard let recognizer, recognizer.isAvailable else {
            failure = String(localized: "La dictée n'est pas disponible pour le moment.")
            return
        }
        do {
            try begin(with: recognizer, typed: typed, onText: onText)
            isListening = true
        } catch {
            stop()
            failure = String(localized: "La dictée n'a pas pu démarrer.")
        }
    }

    #if DEBUG
    /// The screen demo's dictation: a room at -50 dB, a sentence spoken over it word by word,
    /// handed over in 100 ms packets as the iPhone does, through the same meter as the microphone's.
    func startDemo(typed: String = "", onText: @escaping @MainActor (String) -> Void) {
        typedBefore = typed
        isListening = true
        let words = "Je suis un peu fatigué aujourd'hui, tu peux alléger ma séance de ce soir ?".split(separator: " ")
        levelTask = Task { [weak self] in
            var window = 0
            var said = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self else { return }
                let now = CACurrentMediaTime()
                var meter = self.meter
                for back in (0..<10).reversed() {
                    window += 1
                    let speaking = window > 150 && (window / 120) % 3 != 2
                    let syllable = 0.5 + 0.5 * sin(Double(window) / 4)
                    let decibels = speaking ? -40 + 22 * syllable : -50 + Double.random(in: -2...2)
                    meter.hear(decibels: decibels, at: now - Double(back) * 0.01, arrivedAt: now)
                }
                self.meter = meter
                if window > 150, window % 40 == 0, said < words.count {
                    said += 1
                    onText(words.prefix(said).joined(separator: " "))
                }
            }
        }
    }
    #endif

    /// Stops and drops what was heard: the field as it was before the microphone opened.
    func cancel() -> String? {
        let typed = typedBefore
        stop()
        return typed
    }

    func stop() {
        listeningTask?.cancel()
        listeningTask = nil
        levelTask?.cancel()
        levelTask = nil
        meter = DictationLevelMeter()
        resetEngine()
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Drops tap/engine/task without touching the shared audio session (begin reactivates it).
    private func resetEngine() {
        audioEngine.stop()
        if hasTap {
            audioEngine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
    }

    private func begin(
        with recognizer: SFSpeechRecognizer,
        typed: String,
        onText: @escaping @MainActor (String) -> Void
    ) throws {
        // A previous attempt may have left a tap or a running engine; clear before reinstalling.
        resetEngine()

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request

        let input = audioEngine.inputNode
        // inputFormat matches the hardware graph; outputFormat can still report 44.1 kHz Float32
        // while the node is 48 kHz, and installTap then raises (APPLE-IOS-3).
        let format = input.inputFormat(forBus: 0)
        guard Self.canTap(format) else { throw DictationUnavailable() }
        let (loudness, loudnessFeed) = AsyncStream.makeStream(of: [Loudness].self, bufferingPolicy: .bufferingNewest(8))
        Self.installAudioTap(on: input, feeding: request, loudness: loudnessFeed)
        hasTap = true
        levelTask = Task { [weak self] in
            for await packet in loudness {
                guard let self else { break }
                let arrival = CACurrentMediaTime()
                // One change per packet: the dots read it at the screen's rate.
                var meter = self.meter
                for window in packet { meter.hear(decibels: window.decibels, at: window.time, arrivedAt: arrival) }
                self.meter = meter
            }
        }
        audioEngine.prepare()
        try audioEngine.start()

        // Decouple speech recognition callbacks from MainActor using an AsyncStream.
        // The stream yields transcriptions from the Speech background queue, which are
        // consumed cleanly here on MainActor without queue assertions.
        let (stream, recognitionTask) = Self.makeSpeechStream(with: recognizer, request: request)
        self.task = recognitionTask

        listeningTask = Task { [weak self] in
            var transcript = DictationTranscript()
            for await heard in stream {
                guard let self, self.isListening else { break }
                transcript.hear(heard.partial, closesUtterance: heard.closesUtterance)
                onText(Self.merged(typed: typed, heard: transcript.text))
            }
            self?.stop()
        }
    }

    private struct DictationUnavailable: Error {}

    /// One recognizer callback: the utterance so far, and whether the recognizer ended it there.
    private struct Heard: Sendable {
        let partial: String
        let closesUtterance: Bool
    }

    // MARK: - Non-isolated Audio & Speech Bridges

    nonisolated private static func installAudioTap(
        on input: AVAudioInputNode,
        feeding request: SFSpeechAudioBufferRecognitionRequest,
        loudness: AsyncStream<[Loudness]>.Continuation
    ) {
        // nil → node's bus format; never pass a guessed AVAudioFormat across a session change.
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, when in
            request.append(buffer)
            let start = when.isHostTimeValid
                ? AVAudioTime.seconds(forHostTime: when.hostTime)
                : CACurrentMediaTime() - Double(buffer.frameLength) / buffer.format.sampleRate
            loudness.yield(windows(of: buffer, startingAt: start))
        }
    }

    /// One window of the microphone: its loudness in dBFS and when it was heard (host clock).
    struct Loudness: Sendable, Equatable {
        let decibels: Double
        let time: Double
    }

    /// A buffer cut into 10 ms windows, each timed from the buffer's start: the iPhone delivers
    /// up to ~100 ms at once, and one reading for all of it flattened a word into a block.
    nonisolated static func windows(of buffer: AVAudioPCMBuffer, startingAt start: Double) -> [Loudness] {
        let rate = buffer.format.sampleRate
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0, rate > 0 else { return [] }
        let length = Int(buffer.frameLength)
        let step = max(Int(rate * DictationLevelMeter.window), 1)
        return stride(from: 0, to: length, by: step).map { offset in
            let count = min(step, length - offset)
            return Loudness(decibels: decibels(of: samples + offset, count: count), time: start + Double(offset) / rate)
        }
    }

    /// The RMS of `count` samples in dBFS; -160 for silence.
    nonisolated static func decibels(of samples: UnsafePointer<Float>, count: Int) -> Double {
        guard count > 0 else { return -160 }
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(count))
        return rms > 0 ? 20 * log10(Double(rms)) : -160
    }

    nonisolated private static func makeSpeechStream(
        with recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest
    ) -> (AsyncStream<Heard>, SFSpeechRecognitionTask) {
        let (stream, continuation) = AsyncStream.makeStream(of: Heard.self)
        let task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                // Metadata comes only with the result that ends an utterance; the next partial
                // starts from nothing.
                continuation.yield(Heard(
                    partial: result.bestTranscription.formattedString,
                    closesUtterance: result.speechRecognitionMetadata != nil
                ))
            }
            if error != nil || (result?.isFinal ?? false) {
                continuation.finish()
            }
        }
        return (stream, task)
    }

    nonisolated private static func authorized() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}

/// The held microphone's one threshold.
enum CoachHoldToTalk {
    /// How far left the held finger slides to drop what it said.
    static let cancelDistance: CGFloat = 72
}
