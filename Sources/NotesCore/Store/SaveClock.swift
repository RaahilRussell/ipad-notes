import Foundation

public enum SaveState: Hashable, Sendable { case saved, waiting, saving, failed(String) }

/// Decides when to save. It holds no timers: ask `due` and set your own.
/// A save starts 0.4 s after the last change, and never later than 1 s after the first.
public struct SaveClock: Sendable {
    public var quiet = 0.4, limit = 1.0
    public private(set) var state = SaveState.saved
    private var first: TimeInterval?, last: TimeInterval?
    private var firstBeingSaved: TimeInterval?
    private var failures = 0, retry: TimeInterval?
    public init() {}

    public mutating func changed(at t: TimeInterval) {
        first = first ?? t
        last = t
        if state == .saved { state = .waiting }
    }
    /// When the next save should start. Nil if there is nothing to save, or a save is running.
    public var due: TimeInterval? {
        guard state != .saving, let first, let last else { return nil }
        return max(min(last + quiet, first + limit), retry ?? -.infinity)
    }
    /// True if closing now would lose something.
    public var hasUnsaved: Bool { first != nil || firstBeingSaved != nil }

    /// Call at `due`, or sooner when leaving the page or the app. False means no save is needed now.
    public mutating func begin() -> Bool {
        guard state != .saving, let first else { return false }
        firstBeingSaved = first
        self.first = nil
        last = nil
        state = .saving
        return true
    }
    public mutating func succeeded() {
        firstBeingSaved = nil
        failures = 0
        retry = nil
        state = first == nil ? .saved : .waiting
    }
    /// The changes stay unsaved, and are tried again after 2, 4, 8, 16, then 30 seconds.
    public mutating func failed(_ reason: String, at t: TimeInterval) {
        first = firstBeingSaved ?? first
        last = last ?? t
        firstBeingSaved = nil
        failures += 1
        retry = t + min(30, pow(2, Double(min(failures, 5))))
        state = .failed(reason)
    }
}
