import Accelerate
import AVFoundation
import Observation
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
    /// The microphone's level as the composer's dots read it, oldest first (0 = a dot).
    private(set) var levels: [Double] = DictationLevelMeter().bars
    @ObservationIgnored private var meter = DictationLevelMeter()
    @ObservationIgnored private var levelTask: Task<Void, Never>?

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
    /// fed through the same meter and transcript as the microphone's.
    func startDemo(onText: @escaping @MainActor (String) -> Void) {
        isListening = true
        let words = "Je suis un peu fatigué aujourd'hui, tu peux alléger ma séance de ce soir ?".split(separator: " ")
        levelTask = Task { [weak self] in
            var said = 0
            for buffer in 0..<1_400 {
                try? await Task.sleep(for: .milliseconds(21))
                guard let self, !Task.isCancelled else { return }
                let speaking = (buffer / 40) % 3 != 2 && buffer > 60
                let decibels = speaking ? -24 + 8 * sin(Double(buffer) / 3) : -50 + Double.random(in: -2...2)
                if self.meter.hear(decibels: decibels) { self.levels = self.meter.bars }
                if speaking, buffer % 14 == 0, said < words.count {
                    said += 1
                    onText(words.prefix(said).joined(separator: " "))
                }
            }
        }
    }
    #endif

    func stop() {
        listeningTask?.cancel()
        listeningTask = nil
        levelTask?.cancel()
        levelTask = nil
        meter = DictationLevelMeter()
        levels = meter.bars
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
        let (loudness, loudnessFeed) = AsyncStream.makeStream(of: Double.self, bufferingPolicy: .bufferingNewest(8))
        Self.installAudioTap(on: input, feeding: request, loudness: loudnessFeed)
        hasTap = true
        levelTask = Task { [weak self] in
            for await decibels in loudness {
                guard let self else { break }
                // Only a new dot is published: the view redraws at ~23 Hz, not at each buffer.
                if self.meter.hear(decibels: decibels) { self.levels = self.meter.bars }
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
        loudness: AsyncStream<Double>.Continuation
    ) {
        // nil → node's bus format; never pass a guessed AVAudioFormat across a session change.
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            request.append(buffer)
            loudness.yield(decibels(of: buffer))
        }
    }

    /// A buffer's loudness in dBFS: the RMS of its first channel; -160 for silence or no data.
    nonisolated static func decibels(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return -160 }
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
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
