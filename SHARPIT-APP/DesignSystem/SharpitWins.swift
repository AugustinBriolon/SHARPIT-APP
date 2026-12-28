import SwiftUI

// What the app gives back when the athlete does something (the athlete's call, 2026-11-29): a seal
// when an answer is saved and a felt double tap with it. Figures show at once: counting them up
// read as a gimmick (2026-11-29).
// Motion stays short and settles without a bounce; Reduce Motion keeps the seal, drops the travel.

/// How long the seal stays before the sheet closes: long enough to be seen, short enough not to wait.
enum SharpitWinTiming {
    static let seal: Duration = .milliseconds(650)
}
