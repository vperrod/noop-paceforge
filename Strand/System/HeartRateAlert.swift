import Foundation

struct HeartRateAlertLimits: Equatable {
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
    private var currentSide: Side?
    private var stretchStart: Date?
    private var previousReadingDate: Date?
    private var hasAlerted: Bool = false
    private var lastLimits: HeartRateAlertLimits?

    private enum Side { case high, low }

    mutating func feed(bpm: Int?, now: Date, eligible: Bool, limits: HeartRateAlertLimits?, maxGap: TimeInterval) -> HeartRateAlert? {
        if bpm == nil || !eligible || limits == nil {
            stretchStart = nil
            previousReadingDate = now
            return nil
        }

        let limits = limits!

        if lastLimits != limits {
            currentSide = nil
            stretchStart = nil
            previousReadingDate = nil
            hasAlerted = false
            lastLimits = limits
        }

        if let prev = previousReadingDate, now.timeIntervalSince(prev) > maxGap {
            stretchStart = nil
        }
        previousReadingDate = now

        let side: Side?
        if bpm! > limits.high { side = .high }
        else if bpm! < limits.low { side = .low }
        else { side = nil }

        if side == nil {
            currentSide = nil
            stretchStart = nil
            hasAlerted = false
            return nil
        }

        if currentSide != side {
            currentSide = side
            stretchStart = now
            hasAlerted = false
        } else if stretchStart == nil {
            stretchStart = now
        }

        guard let start = stretchStart, !hasAlerted else { return nil }

        let required = TimeInterval(limits.minutes * 60)
        if now.timeIntervalSince(start) >= required {
            hasAlerted = true
            switch side {
            case .high: return .high(limit: limits.high, minutes: limits.minutes)
            case .low: return .low(limit: limits.low, minutes: limits.minutes)
            case nil: break
            }
        }

        return nil
    }
}