import Foundation

struct HeartRateAlertLimits: Equatable, Codable {
    var high: Int
    var low: Int
    var minutes: Int

    init?(high: Int?, low: Int?, minutes: Int?) {
        guard let high, let low, let minutes,
              high > 0, low > 0, minutes > 0,
              low < high else { return nil }
        self.high = high
        self.low = low
        self.minutes = minutes
    }
}

enum HeartRateAlert: Equatable {
    case high(limit: Int, minutes: Int)
    case low(limit: Int, minutes: Int)

    var title: String {
        switch self {
        case .high(let limit, _): return "Heart rate above \(limit)"
        case .low(let limit, _): return "Heart rate below \(limit)"
        }
    }

    var body: String {
        let minutes: Int
        switch self {
        case .high(_, let m), .low(_, let m): minutes = m
        }
        let minuteText = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        return "For \(minuteText), with no workout being recorded in this app. Not a medical or emergency alarm."
    }
}

struct HeartRateAlertMonitor {
    /// What has been alerted, and the limits it was alerted under. Kept across launches, so a relaunch does not
    /// alert again. A side stays alerted until a reading inside the limits, or new limits.
    struct Alerted: Codable, Equatable {
        var limits: HeartRateAlertLimits
        var high = false
        var low = false
    }

    private(set) var alerted: Alerted?
    private var currentSide: Side?
    private var stretchStart: Date?
    private var previousReadingDate: Date?

    private enum Side { case high, low }

    init(alerted: Alerted? = nil) {
        self.alerted = alerted
    }

    mutating func feed(bpm: Int?, now: Date, eligible: Bool, limits: HeartRateAlertLimits?, maxGap: TimeInterval) -> HeartRateAlert? {
        guard let bpm, eligible, let limits else {
            stretchStart = nil
            previousReadingDate = now
            return nil
        }

        if alerted?.limits != limits {
            alerted = Alerted(limits: limits)
            currentSide = nil
            stretchStart = nil
            previousReadingDate = nil
        }

        if let prev = previousReadingDate, now.timeIntervalSince(prev) > maxGap {
            stretchStart = nil
        }
        previousReadingDate = now

        let side: Side
        if bpm > limits.high { side = .high }
        else if bpm < limits.low { side = .low }
        else {
            currentSide = nil
            stretchStart = nil
            alerted = Alerted(limits: limits)
            return nil
        }

        if currentSide != side {
            currentSide = side
            stretchStart = now
        } else if stretchStart == nil {
            stretchStart = now
        }

        guard let start = stretchStart,
              now.timeIntervalSince(start) >= TimeInterval(limits.minutes * 60) else { return nil }

        switch side {
        case .high:
            guard alerted?.high == false else { return nil }
            alerted?.high = true
            return .high(limit: limits.high, minutes: limits.minutes)
        case .low:
            guard alerted?.low == false else { return nil }
            alerted?.low = true
            return .low(limit: limits.low, minutes: limits.minutes)
        }
    }
}
