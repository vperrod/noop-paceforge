import SwiftUI
import StrandDesign

// The pieces of the redesigned week, calendar and session screens (30 Nov drawings), in the app's own look: one row per session, the
// seven-day strip with a dot per session, the title block of a screen and the quote box.

enum PFPlanDays529 {
    /// "Mon" of a `yyyy-MM-dd` day.
    static func weekday(_ date: String) -> String { String(PFFormat.dayTitle(date).prefix(3)) }

    static func number(_ date: String) -> String { String(Int(date.suffix(2)) ?? 0) }

    /// "Mon 30".
    static func short(_ date: String) -> String { weekday(date) + " " + number(date) }
}

/// A screen's own heading and the line under it.
struct PFScreenTitle529: View {
    let title: String
    var sub: String? = nil
    let identifier: String
    var subIdentifier: String? = nil

    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(PFPlanFont543.text(22, weight: .bold))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            if let sub, !sub.isEmpty {
                Text(hiding.text(sub))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(subIdentifier ?? "\(identifier)-sub")
            }
        }
    }
}

/// The date at the left of a row; today is boxed.
struct PFRowDate529: View {
    /// nil on the second session of a day: the column stays, empty.
    let date: String?
    var isToday = false

    var body: some View {
        VStack(spacing: 0) {
            if let date {
                Text(PFPlanDays529.weekday(date))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(isToday ? Color.white : NoopLook.textSecondary)
                Text(PFPlanDays529.number(date))
                    .font(PFPlanFont543.text(17, weight: .bold))
                    .foregroundStyle(isToday ? Color.white : NoopLook.coachBlueLink)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(width: 46)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isToday && date != nil ? NoopLook.effort : Color.clear))
        .accessibilityHidden(true)
    }
}

/// The inside of one row: the date column (when the list has one), the title, one line, the words of an unusual state and the done tick.
struct PFPlanRowBody529: View {
    var showsDateColumn = true
    var date: String? = nil
    var isToday = false
    let title: String
    var line: String? = nil
    var lineIdentifier: String? = nil
    var badges: [PFPlanBadge543] = []
    var isDone = false
    var opens = true

    private let hiding = PFHiding()

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if showsDateColumn { PFRowDate529(date: date, isToday: isToday) }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(PFPlanFont543.text(17, weight: .bold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let line, !line.isEmpty {
                    Text(hiding.text(line))
                        .font(PFPlanFont543.text(15, weight: .regular))
                        .foregroundStyle(NoopLook.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier(lineIdentifier ?? "")
                }
                if !badges.isEmpty { PFPlanBadgeRow543(badges: badges) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isDone {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(PFWeekColor529.teal)
                    .accessibilityLabel("Done")
            } else if opens {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NoopLook.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: NoopLook.Metric.rowRadius, style: .continuous).fill(NoopLook.card))
        .contentShape(Rectangle())
    }
}

/// The seven days of the week: the day's letter and a dot per session; today is boxed.
struct PFWeekDots529: View {
    let days: [PFPlanWeekDoc.StripDay]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                let isToday = day.today == true
                let count = (day.bars ?? []).count
                VStack(spacing: 4) {
                    HStack(spacing: 3) {
                        ForEach(0..<count, id: \.self) { _ in
                            Circle().fill(isToday ? Color.white : NoopLook.textPrimary).frame(width: 6, height: 6)
                        }
                    }
                    .frame(height: 8)
                    Text(String((day.dow ?? "").prefix(1)))
                        .font(PFPlanFont543.text(15, weight: .semibold))
                        .foregroundStyle(isToday ? Color.white : NoopLook.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isToday ? NoopLook.effort : NoopLook.card))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.dow ?? ""), \(count) \(count == 1 ? "session" : "sessions")" + (isToday ? ", today" : ""))
                .accessibilityIdentifier("plan529-dots-\(day.date ?? "")")
            }
        }
        .containerIdentifier("plan529-dots")
    }
}

/// A small heading over the server's words: "Coach says", "Cue", "Note".
struct PFQuoteBox529: View {
    let label: String
    let text: String
    let identifier: String

    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !label.isEmpty {
                Text(label).font(PFPlanFont543.text(15, weight: .semibold)).foregroundStyle(NoopLook.textSecondary)
            }
            Text(hiding.text(text))
                .font(PFPlanFont543.text(16, weight: .regular))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .pfWeekCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}

/// "Coach's original text \u{203A}": a link that opens the text under itself.
struct PFTextLink529: View {
    let title: String
    let text: String
    let identifier: String

    @State private var isOpen = false
    private let hiding = PFHiding()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PFLinkButton529(title: title, isOpen: isOpen, identifier: identifier) { isOpen.toggle() }
            if isOpen {
                Text(hiding.text(text))
                    .font(PFPlanFont543.text(15, weight: .regular))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .pfWeekCard()
                    .accessibilityIdentifier("\(identifier)-text")
            }
        }
    }
}

struct PFLinkButton529: View {
    let title: String
    var isOpen = false
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title).font(PFPlanFont543.text(16, weight: .semibold)).multilineTextAlignment(.leading)
                Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(NoopLook.coachBlueLink)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
        .accessibilityIdentifier(identifier)
    }
}

extension NoopLook {
    /// The blue of a link in the plan.
    static var coachBlueLink: Color { Color(hex: Hex.coachBlue) }
}
