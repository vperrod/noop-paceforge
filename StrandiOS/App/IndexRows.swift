#if os(iOS)
import SwiftUI
import StrandDesign

// The list idiom of the More tab (an UPPERCASE overline over one grouped card of rows, each row a navigation link that pushes a VALUE,
// so a re-tap of the tab can pop it off the bound path, #135/#198) and the section chips the Insights and Data screens switch with.

/// One titled group: the overline, then the rows in a single grouped card with hairline dividers.
/// Shared by the tab roots. The controls stay within the safe area when scrolling.
struct NOOPCoachAction: View {
    @EnvironmentObject private var router: NavRouter
    @AppStorage("noop.coachEnabled") private var enabled = true
    var body: some View {
        if enabled {
            Button { router.openCoach() } label: {
                Image(systemName: "waveform")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(NoopLook.textPrimary)
                    .frame(width: 35, height: 35)
                    .background(Circle().fill(NoopLook.coachButtonRing.opacity(0.22)))
                    .overlay(Circle().stroke(NoopLook.coachButtonRing.opacity(0.38), lineWidth: 1))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ask Coach")
            .accessibilityIdentifier("look-coach")
        }
    }
}

struct NOOPPageHeader: View {
    let title: LocalizedStringKey
    let back: () -> Void
    var body: some View {
        ZStack {
            Text(title)
                .lookCaps(13)
                .foregroundStyle(NoopLook.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 52)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(NoopLook.textPrimary)
                .accessibilityLabel("Back to Today")
                .accessibilityIdentifier("noop-header-home")
                Spacer()
                NOOPCoachAction()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(NoopLook.screenTop.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Divider() }
        .containerIdentifier("noop-page-header")
    }
}

/// A section heading, distinct from the centred navigation title.
struct NOOPHeading: View {
    let kicker: String
    let title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kicker).lookCaps(11).foregroundStyle(Color(light: "#007768", dark: "#66E4C8"))
            Text(title).font(LookFont.text(29, weight: .bold))
                .foregroundStyle(NoopLook.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct NOOPDestinationTile: View {
    let title: String
    let detail: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).lookCaps(11)
                    Spacer(minLength: 0)
                    Image(systemName: icon).font(.system(size: 13))
                }
                .foregroundStyle(NoopLook.textSecondary)
                Text(detail).font(LookFont.text(16, weight: .bold))
                    .foregroundStyle(PFColor.sky)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .background(NoopLook.card, in: RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct IndexSection<Rows: View>: View {
    let title: LocalizedStringKey
    let rows: () -> Rows

    init(_ title: LocalizedStringKey, @ViewBuilder rows: @escaping () -> Rows) {
        self.title = title
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(StrandFont.headline)
                .foregroundStyle(NoopLook.textPrimary)
                .accessibilityAddTraits(.isHeader)
            // Zero internal padding so each row owns its own comfortable insets + height; the rows draw their own hairline
            // separators, and the clip trims the last one inside the card's rounded corners.
            NoopCard(padding: 0) {
                VStack(spacing: 0) { rows() }
                    .clipShape(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous))
            }
        }
    }
}

/// One tappable destination row: the SF Symbol in the accent, the title, a trailing chevron. ~44 pt minimum height.
struct IndexRow<Route: Hashable>: View {
    let title: LocalizedStringKey
    let icon: String
    let route: Route
    let identifier: String

    init(_ title: LocalizedStringKey, _ icon: String, _ route: Route, id: String) {
        self.title = title; self.icon = icon; self.route = route; self.identifier = id
    }

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 14) {
                // Pin the icon to the accent explicitly. A plain inherited tint gets re-resolved by iOS to its default blue a
                // beat after first render, so the icons flashed green to blue (#184).
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(StrandPalette.accent)
                    .frame(width: 26, alignment: .center)
                Text(title)
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(StrandPalette.hairline)
                    .frame(height: 1)
                    .padding(.leading, 16)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// The sections of a screen as one row of chips that scrolls sideways, one selected and kept in view. Each chip carries
/// `<prefix>-<id>` as its identifier.
struct SectionChips<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let idPrefix: String
    let id: (Option) -> String
    let title: (Option) -> String

    private static var fadeWidth: CGFloat { 28 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(options, id: \.self) { option in
                        let isOn = option == selection
                        Button { selection = option } label: {
                            Text(title(option))
                                .font(StrandFont.subhead.weight(isOn ? .bold : .medium))
                                .foregroundStyle(isOn ? NoopLook.textPrimary : NoopLook.textSecondary)
                                .lineLimit(1)
                                .padding(.horizontal, 6)
                                .frame(minHeight: 44)
                                .overlay(alignment: .bottom) {
                                    if isOn { Capsule().fill(StrandPalette.accent).frame(height: 2) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("\(idPrefix)-\(id(option))")
                        .id(option)
                    }
                }
                // Room for the fade at the end of the row, so the last chip is clear of it once scrolled all the way.
                .padding(.trailing, Self.fadeWidth)
            }
            // A trailing fade cue: chips that run past the edge dim out, and a row that fits is untouched. A mask, not a measured
            // overflow state, so nothing here reads a size.
            .mask(alignment: .trailing) {
                HStack(spacing: 0) {
                    Rectangle().fill(Color.black)
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.fadeWidth)
                }
            }
            // Deferred one runloop turn: the chips are not laid out yet when the row first appears, so an immediate scroll misses.
            .onAppear { DispatchQueue.main.async { proxy.scrollTo(selection, anchor: .center) } }
            .onChange(of: selection) { _, new in
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(new, anchor: .center) }
            }
        }
    }
}
#endif
