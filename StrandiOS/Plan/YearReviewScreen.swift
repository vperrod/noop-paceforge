import SwiftUI
import StrandDesign
import WhoopStore

// The current calendar year in review, from every strap day in the store (one row per day, as every strap screen reads
// them): days with a Charge, the average, green and red days, the longest green run, and the average of each month.

struct YearReviewScreen: View {
    private enum Reading: Equatable {
        case loading
        case failed
        case ready(YearReview)
    }

    @EnvironmentObject private var repo: Repository
    @State private var reading = Reading.loading

    private let year = Int(Repository.localDayKey(Date()).prefix(4)) ?? 2000

    private static let monthNames: [String] = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        return formatter.standaloneMonthSymbols
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch reading {
                case .loading:
                    note("Counting \(String(year))")
                case .failed:
                    note("The history on this phone could not be read. Go back and open the page again.")
                case .ready(let review):
                    if review.scoredDays == 0 {
                        note("No day of \(String(year)) has a Charge score yet. The page fills as nights are scored.")
                    } else {
                        content(review)
                            .hiddenWhenPrivate(.scores, name: "Year in review")
                    }
                }
            }
            .padding(.horizontal, NoopLook.Metric.screenInset)
            .padding(.top, 8)
            .padding(.bottom, NoopMetrics.tabBarClearance)
        }
        .lookScreenBackground()
        .navigationTitle("\(String(year)) so far")
        .navigationBarTitleDisplayMode(.inline)
        .containerIdentifier("year-review")
        .task(id: repo.refreshSeq) { await load() }
    }

    private func load() async {
        guard let rows = await repo.fullStrapDays() else {
            reading = .failed
            return
        }
        let review = YearReview.make(year: year, days: rows.map { (day: $0.day, charge: $0.recovery) },
                                     today: Repository.localDayKey(Date()))
        guard !Task.isCancelled else { return }
        reading = .ready(review)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(LookFont.text(15, weight: .medium))
            .foregroundStyle(NoopLook.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func content(_ review: YearReview) -> some View {
        summaryCard(review)
        greenRedCard(review)
        PFRuleLabel("AVERAGE CHARGE BY MONTH")
            .padding(.top, 8)
        monthsCard(review)
        Text("Green is a Charge of 67 or higher, red is 33 or lower. A day with no score ends a green run. A month with fewer than \(YearReview.thinMonthDays) scored days shows as thin data, with no average.")
            .font(LookFont.text(12.5, weight: .medium))
            .foregroundStyle(NoopLook.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func summaryCard(_ review: YearReview) -> some View {
        let average = review.average ?? 0
        return VStack(spacing: 14) {
            RingDial(fraction: average / 100, color: NoopLook.chargeColor(average), valueText: String(format: "%.1f", average),
                     unitText: "%", diameter: 168, accessibilityName: "Average Charge")
            VStack(spacing: 6) {
                Text("Average Charge").lookCaps(12).foregroundStyle(NoopLook.textPrimary)
                PFSourceTag(source: "WHOOP")
            }
            Rectangle().fill(NoopLook.divider).frame(height: 1)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(review.scoredDays)")
                    .lookNumeral(40)
                    .foregroundStyle(NoopLook.textPrimary)
                Text(verbatim: "days with a Charge score" + (review.lastDay.map { ", to \(WeeklyGoalEngine.shortDate($0))" } ?? ""))
                    .font(LookFont.text(14, weight: .medium))
                    .foregroundStyle(NoopLook.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("year-review-days")
        }
        .frame(maxWidth: .infinity)
        .planCard529(padding: 16)
    }

    private func greenRedCard(_ review: YearReview) -> some View {
        HStack(alignment: .top, spacing: 8) {
            figure("\(review.greenDays)", "Green days", NoopLook.chargeHigh)
            figure("\(review.redDays)", "Red days", NoopLook.chargeLow)
            figure("\(review.longestGreenRun)", "Longest green run, days", NoopLook.textPrimary)
        }
        .planCard529(padding: 16)
        .accessibilityIdentifier("year-review-green-red")
    }

    private func figure(_ value: String, _ title: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value).lookNumeral(40).foregroundStyle(color)
            Text(verbatim: title)
                .font(LookFont.text(12.5, weight: .medium))
                .foregroundStyle(NoopLook.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func monthsCard(_ review: YearReview) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(review.months.enumerated()), id: \.element.id) { index, month in
                if index > 0 { PFDivider529() }
                monthRow(month)
            }
        }
        .planCard529(padding: 14)
        .containerIdentifier("year-review-months")
    }

    private func monthRow(_ month: YearReview.Month) -> some View {
        let name = Self.monthNames.indices.contains(month.number - 1) ? Self.monthNames[month.number - 1] : "\(month.number)"
        let days = "\(month.scoredDays) \(month.scoredDays == 1 ? "day" : "days")"
        return HStack(spacing: 10) {
            Text(verbatim: name)
                .font(LookFont.text(14.5, weight: .semibold))
                .foregroundStyle(month.isEmpty ? NoopLook.textTertiary : NoopLook.textPrimary)
                .frame(width: 88, alignment: .leading)
            if let average = month.average {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(NoopLook.track)
                        Capsule().fill(StrandPalette.accent)
                            .frame(width: max(6, proxy.size.width * CGFloat(min(max(average / 100, 0), 1))))
                    }
                }
                .frame(height: 6)
                Text(verbatim: "\(Int(average.rounded()))%")
                    .lookNumeral(20)
                    .foregroundStyle(NoopLook.textPrimary)
                    .frame(width: 46, alignment: .trailing)
                Text(verbatim: days)
                    .font(LookFont.text(12, weight: .medium))
                    .foregroundStyle(NoopLook.textTertiary)
                    .frame(width: 56, alignment: .trailing)
            } else {
                Spacer(minLength: 0)
                Text(verbatim: month.isThin ? "Thin data: \(days)" : "No data")
                    .font(LookFont.text(13, weight: month.isThin ? .semibold : .medium))
                    .foregroundStyle(month.isThin ? NoopLook.chargeMedium : NoopLook.textTertiary)
            }
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: month.average.map { "\(name): average \(Int($0.rounded())) percent over \(days)" }
            ?? "\(name): \(month.isThin ? "thin data, \(days)" : "no data")"))
        .accessibilityIdentifier("year-review-month-\(month.number)")
    }
}
