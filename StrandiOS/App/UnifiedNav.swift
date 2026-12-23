#if os(iOS)
import SwiftUI
import StrandDesign

/// Five navigation stacks back the floating bar. My Day and Sleep target Health sections.
/// Train houses both the calendar and workout history. Reports has its own stack.
enum UnifiedNav {
    static let todayTab = 0
    static let reportsTab = 1
    static let trainTab = 2
    static let healthTab = 3
    static let journalTab = 4

    /// Called from the app's init. The tabs keep their chips between launches, so there is nothing to reset: only the keys of the two
    /// switches that are gone are removed, so a stored value does not outlive the code that read it.
    static func captureAtLaunch() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "unifiedNav")
        defaults.removeObject(forKey: "unifiedDay")
        NoopDiag.crumb("nav.unified enabled")
    }

    /// The bar, in tag order. The ids are the lower-cased titles, which is what the UI tests look for (`look-tab-<id>`).
    static let tabs: [LookTabItem] = [
        LookTabItem(id: "today", title: "Today", symbol: "square.grid.2x2"),
        LookTabItem(id: "reports", title: "Reports", symbol: "doc.text"),
        LookTabItem(id: "train", title: "Train", symbol: "dumbbell"),
        LookTabItem(id: "health", title: "Health", symbol: "heart.text.square"),
        LookTabItem(id: "journal", title: "Journal", symbol: "book.pages"),
    ]

    /// Where an old PaceForge link (widget, notification, `noop://paceforge/...`, the Home Screen menu) lands.
    enum Landing: Equatable {
        case today
        case calendar(CalendarChip)
        case health(HealthChip)
        /// The Coach sheet, which also holds the insights and the reports.
        case coach
    }

    static func landing(for segment: PFSegment) -> Landing {
        switch segment {
        case .today: return .today
        case .coach: return .coach
        case .week: return .calendar(.week)
        case .insights: return .coach
        case .body: return .health(.body)
        }
    }
}

/// One chip's content with its mount time in the breadcrumbs: the time from the moment the chip was chosen (this view is built then)
/// to its first appearance, and to the first pass after it, so a report shows which chip is heavy.
struct UnifiedChipMount: View {
    let host: String
    let name: String
    let content: AnyView
    @State private var born = DispatchTime.now().uptimeNanoseconds

    var body: some View {
        content
            .onAppear {
                let label = "\(host).\(name)"
                let started = born
                NoopDiag.screen("nav.\(label)")
                let first = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
                NoopDiag.crumb("nav.chip.mount \(label)", ["ms": first.rounded()])
                NoopPerfStats.shared.section("nav.chip.mount.\(label)", ms: first, onMain: true)
                DispatchQueue.main.async {
                    let settled = Double(DispatchTime.now().uptimeNanoseconds - started) / 1e6
                    NoopDiag.crumb("nav.chip.settled \(label)", ["ms": settled.rounded()])
                }
            }
    }
}

/// The one PaceForge model the tabs share. A plain static, created on first use.
@MainActor
enum PFUnified {
    static let model = PFModel()
}
#endif
