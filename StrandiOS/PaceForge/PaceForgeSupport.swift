import SwiftUI
import MarkdownUI
import StrandDesign

// Shared formatting and small building blocks for the PaceForge tab.

// RelativeDateTimeFormatter is not in the Linux Foundation, so this one stays out of PaceForgeFormat.swift.
extension PFFormat {
    /// "5 min ago" for an ISO-8601 timestamp; the raw text when it cannot be parsed.
    static func relative(_ timestamp: String?) -> String? {
        guard let timestamp else { return nil }
        guard let when = isoWithFraction.date(from: timestamp) ?? isoPlain.date(from: timestamp)
                ?? isoLocalSeconds.date(from: timestamp) else { return timestamp }
        return RelativeDateTimeFormatter().localizedString(for: when, relativeTo: Date())
    }
}

enum PFColor {
    // Computed: the palette's status colours follow the user's chart-style preference.
    static var positive: Color { StrandPalette.statusPositive }
    static var warning: Color { StrandPalette.statusWarning }
    static var critical: Color { StrandPalette.statusCritical }
    static let violet = Color(hex: "#9B7BFF")
    static var sky: Color { StrandPalette.restColor }
    static let actionBlue = Color(light: "#005F94", dark: "#82CEFF")

    static func workout(_ kind: String?) -> Color {
        switch kind ?? "" {
        case "easy_run", "recovery_run", "easy_with_strides", "bike_recovery":
            return positive
        case "tempo", "threshold", "race_pace":
            return warning
        case "intervals", "speed", "vo2max", "fartlek", "hills", "strides":
            return critical
        case "cross_training", "hyrox_mixed", "hyrox_station_day", "hyrox_simulation",
             "class_session", "strength", "brick":
            return violet
        case "rest":
            return StrandPalette.textTertiary
        default:
            return sky
        }
    }

    static func status(_ status: String) -> Color {
        switch status {
        case "done": return positive
        case "partial": return warning
        case "missed": return critical
        default: return StrandPalette.textTertiary
        }
    }
}

/// A titled card, the one container every PaceForge screen is built from.
///
/// Not generic over its content or trailing view: a generic PFCard<...> carried every screen's whole nested view tree in
/// its type name, which the Swift runtime resolved on the main thread (the PaceForge tab freeze, build 472).
struct PFCard: View {
    let title: String
    var icon: String? = nil
    /// A metric-explainer id: the card then shows an (i) that opens "how it works" when the server has one.
    var info: String? = nil
    /// True inside a collapsed section that already carries the title: no card chrome, no title row; the (i) and the trailing view stay.
    var bare = false
    /// nil when the card has no trailing view, so the header lays out exactly as it did with an `EmptyView`.
    let trailing: (() -> AnyView)?
    let content: () -> AnyView

    init<Content: View, Trailing: View>(title: String, icon: String? = nil, info: String? = nil, bare: Bool = false,
                                        @ViewBuilder trailing: @escaping () -> Trailing,
                                        @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.icon = icon
        self.info = info
        self.bare = bare
        self.trailing = { AnyView(trailing()) }
        self.content = { AnyView(content()) }
    }

    private init(plainTitle title: String, icon: String?, info: String?, bare: Bool, content: @escaping () -> AnyView) {
        self.title = title
        self.icon = icon
        self.info = info
        self.bare = bare
        self.trailing = nil
        self.content = content
    }

    init<Content: View>(_ title: String, icon: String? = nil, info: String? = nil, bare: Bool = false,
                        @ViewBuilder content: @escaping () -> Content) {
        self.init(plainTitle: title, icon: icon, info: info, bare: bare, content: { AnyView(content()) })
    }

    /// The shared card uses the theme radius on the dark gradient, a small caps title, content below. Every PaceForge
    /// screen builds on it, so this is the one place its card style lives.
    var body: some View {
        if bare {
            VStack(alignment: .leading, spacing: 12) {
                if trailing != nil || info != nil {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Spacer(minLength: 8)
                        if let trailing { trailing() }
                        if let info { PFInfoButton(id: info) }
                    }
                }
                content()
            }
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                let _ = NoopDiag.body("PFCard")
                if let icon {
                    Image(systemName: icon)
                        .font(StrandFont.scaled(14, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                }
                Text(title)
                    .font(LookFont.text(17, weight: .bold))
                    .foregroundStyle(NoopLook.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let trailing { trailing() }
                if let info { PFInfoButton(id: info) }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
    }
}

/// A small coloured pill, e.g. "done", "31 days", "Readiness 81 . green".
struct PFChip: View {
    let text: String
    let color: Color
    private let hiding = PFHiding()

    var body: some View {
        Text(hiding.text(text))
            .lookCaps(11)
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(color.opacity(0.14)))
            .overlay(Capsule(style: .continuous).stroke(color.opacity(0.3), lineWidth: 1))
    }
}

/// A body-text paragraph in the secondary colour.
struct PFParagraph: View {
    let text: String
    private let hiding = PFHiding()
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(hiding.text(text))
            .font(LookFont.text(15, weight: .medium))
            .foregroundStyle(NoopLook.textSecondary)
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// An overline label above a block of text.
struct PFLabeled: View {
    let label: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).strandOverline()
            PFParagraph(text)
        }
    }
}

/// A key figure with a caption underneath.
struct PFFigure: View {
    let value: String
    let unit: String?
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(LookFont.numeral(24))
                    .foregroundStyle(NoopLook.textPrimary)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if let unit {
                    Text(unit)
                        .font(LookFont.text(12, weight: .semibold))
                        .foregroundStyle(NoopLook.textTertiary)
                }
            }
            Text(label)
                .font(LookFont.text(12, weight: .medium))
                .foregroundStyle(NoopLook.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Load states

struct PFLoadingView: View {
    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Loading PaceForge")
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .accessibilityIdentifier("pf-loading")
    }
}

struct PFNotSetUpView: View {
    var body: some View {
        PFCard("PaceForge sync not set up", icon: "link.badge.plus") {
            VStack(alignment: .leading, spacing: 10) {
                PFParagraph("Add your PaceForge endpoint and bearer token in Settings \u{203A} Data \u{203A} PaceForge sync, then come back here. NOOP reads your plan, briefing, body scale and session results straight from your PaceForge server.")
            }
        }
        .accessibilityIdentifier("pf-not-set-up")
    }
}

struct PFFailedView: View {
    let message: String
    let detail: String?
    let isRetrying: Bool
    let retry: () -> Void

    var body: some View {
        PFCard(message, icon: "wifi.exclamationmark") {
            VStack(alignment: .leading, spacing: 12) {
                PFParagraph("Check that you are online and that your PaceForge server is running, then try again.")
                if let detail {
                    Text(detail)
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("pf-failed-detail")
                }
                Button(action: retry) {
                    Text(isRetrying ? "Trying" : "Retry")
                        .font(StrandFont.subhead.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(StrandPalette.accent)
                .disabled(isRetrying)
                .accessibilityIdentifier("pf-retry")
            }
        }
        .accessibilityIdentifier("pf-failed")
    }
}

/// Shown above a screen that is displaying saved data because the last refresh failed.
struct PFOfflineBanner: View {
    let text: String
    let detail: String?
    let isRetrying: Bool
    let retry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(PFColor.warning)
            PFOfflineBannerText(text: text, detail: detail)
            Spacer(minLength: 6)
            Button(isRetrying ? "Trying" : "Retry", action: retry)
                .font(StrandFont.caption.weight(.semibold))
                .disabled(isRetrying)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(PFColor.warning.opacity(0.12)))
        .accessibilityIdentifier("pf-offline-banner")
    }
}

/// The banner's message and, under it, the failure detail.
private struct PFOfflineBannerText: View {
    let text: String
    let detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let detail {
                Text(detail)
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A small dimmed label above content that is not from today.
struct PFStaleLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(StrandFont.caption)
            .foregroundStyle(StrandPalette.textTertiary)
    }
}

/// One line under the offline banner: which optional documents could not be refreshed, or, when the whole refresh failed, that saved
/// data is on screen. Either way it says when that copy was saved ("Showing the copy saved 3 h ago.").
struct PFStaleDocsLine: View {
    let paths: [String]
    /// The snapshot's `generatedAt`, the moment the copy on screen was made.
    var generatedAt: String? = nil
    /// The whole refresh failed and the banner above is showing.
    var isOffline = false

    private var text: String? {
        if !paths.isEmpty { return PFSavedCopy.staleLine(names: paths.map(PFAPI.documentName), generatedAt: generatedAt) }
        if isOffline { return PFSavedCopy.savedCopy(generatedAt: generatedAt) }
        return nil
    }

    var body: some View {
        if let text {
            PFStaleLabel(text: text)
                .accessibilityIdentifier("pf-stale-docs")
        }
    }
}

/// Renders markdown text (the coach's analysis, the briefing sections) in the app's look.
struct PFMarkdown: View {
    let text: String
    private let hiding = PFHiding()

    var body: some View {
        Markdown(hiding.text(text))
            .markdownTheme(.strand)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

