import SwiftUI
import StrandDesign

// MARK: - Sport Color System & Filter Bar (Build 598)

enum PFSportTagStyle598 {
    static func tag(for item: PFPlanWeekDoc.Item) -> String {
        if let raw = item.sportTag?.lowercased(), !raw.isEmpty { return raw }
        let name = (item.title ?? "").lowercased()
        if name.contains("ski") || name.contains("row") || name.contains("erg") { return "erg" }
        if name.contains("strength") || name.contains("lift") { return "strength" }
        if name.contains("hyrox") || name.contains("2 rounds") || name.contains("station") { return "hyrox" }
        if name.contains("bike") || name.contains("ride") || name.contains("cycl") { return "bike" }
        return "run"
    }

    static func label(for tag: String) -> String {
        switch tag {
        case "run": return "RUN"
        case "erg": return "ERG"
        case "hyrox": return "HYROX"
        case "strength": return "STRENGTH"
        case "bike": return "BIKE"
        default: return "OTHER"
        }
    }

    static func color(for tag: String) -> Color {
        switch tag {
        case "run": return Color(red: 0.345, green: 0.722, blue: 1.0)
        case "erg": return Color(red: 1.0, green: 0.420, blue: 0.341)
        case "hyrox": return Color(red: 1.0, green: 0.792, blue: 0.420)
        case "strength": return Color(red: 0.706, green: 0.549, blue: 1.0)
        case "bike": return Color(red: 0.369, green: 0.878, blue: 0.722)
        default: return Color(red: 0.616, green: 0.698, blue: 0.749)
        }
    }

    static func colorFromHex(_ hex: String?, fallback: Color) -> Color {
        guard let raw = hex?.trimmingCharacters(in: CharacterSet(charactersIn: "#")),
              raw.count == 6,
              let val = UInt64(raw, radix: 16) else { return fallback }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

struct PFSportTagPill598: View {
    let tag: String

    var body: some View {
        let col = PFSportTagStyle598.color(for: tag)
        Text(PFSportTagStyle598.label(for: tag))
            .font(.system(size: 10, weight: .heavy))
            .tracking(0.6)
            .foregroundStyle(col)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(col.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).stroke(col.opacity(0.38), lineWidth: 1))
    }
}

struct PFSportFilterBar598: View {
    @Binding var selected: String

    private let options: [(key: String, label: String, color: Color)] = [
        ("all", "All", Color(red: 0.62, green: 0.70, blue: 0.75)),
        ("run", "Running", PFSportTagStyle598.color(for: "run")),
        ("erg", "Ergs", PFSportTagStyle598.color(for: "erg")),
        ("hyrox", "HYROX", PFSportTagStyle598.color(for: "hyrox")),
        ("strength", "Strength", PFSportTagStyle598.color(for: "strength")),
        ("bike", "Bike", PFSportTagStyle598.color(for: "bike")),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options, id: \.key) { opt in
                    let on = selected == opt.key
                    Button {
                        selected = opt.key
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(opt.color).frame(width: 7, height: 7)
                            Text(opt.label)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(on ? NoopLook.textPrimary : NoopLook.textSecondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(on ? opt.color.opacity(0.20) : Color.white.opacity(0.05), in: Capsule())
                        .overlay(Capsule().stroke(on ? opt.color.opacity(0.65) : Color.white.opacity(0.12), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plan598-filter-\(opt.key)")
                }
            }
        }
    }
}

// MARK: - Garmin Status Badge & Mini Skyline

struct PFGarminBadge598: View {
    let watch: PFPlanWeekDoc.GarminWatch

    private var verdict: String { watch.verdict ?? "not_pushed" }

    private var text: String {
        switch verdict {
        case "verified", "full": return "Watch ✓"
        case "lap_guided": return "Lap-Guided ◐"
        case "mismatch": return "Watch Fix ⚠"
        case "missing_on_garmin": return "Missing ⚠"
        case "off_watch": return "Off-Watch"
        default: return "Not pushed"
        }
    }

    private var color: Color {
        switch verdict {
        case "verified", "full": return Color(red: 0.369, green: 0.878, blue: 0.722)
        case "lap_guided": return Color(red: 1.0, green: 0.792, blue: 0.420)
        case "mismatch", "missing_on_garmin": return Color(red: 1.0, green: 0.420, blue: 0.341)
        case "off_watch": return NoopLook.textSecondary
        default: return Color(red: 0.345, green: 0.722, blue: 1.0)
        }
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(color.opacity(0.12), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.45), lineWidth: 1))
    }
}

struct PFMiniSkyline598: View {
    let blocks: [PFPlanWeekDoc.GarminProfileBlock]
    let fallbackColor: Color

    var body: some View {
        let total = max(1, blocks.reduce(0) { $0 + max(30, $1.sec ?? 60) })
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                    let frac = CGFloat(max(30, b.sec ?? 60)) / CGFloat(total)
                    let bw = max(2.5, frac * w - 1.5)
                    let bh = max(4, min(h - 2, CGFloat(b.h ?? 50) / 100.0 * (h - 2)))
                    let col = PFSportTagStyle598.colorFromHex(b.col, fallback: fallbackColor)
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(LinearGradient(colors: [col.opacity(0.42), col.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                        Rectangle().fill(col).frame(height: 2)
                    }
                    .frame(width: bw, height: bh)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        }
        .frame(width: 78, height: 24)
        .accessibilityHidden(true)
    }
}

// MARK: - Sculpted Intensity Skyline Card (Planned Session Detail)

struct PFIntensitySkylineCard598: View {
    let item: PFPlanWeekDoc.Item
    @State private var selectedIdx: Int?

    private var blocks: [PFPlanWeekDoc.GarminProfileBlock] {
        item.garminWatch?.profileBlocks ?? []
    }

    private func fmtTime(_ sec: Int) -> String {
        let m = sec / 60
        let s = sec % 60
        return "\(m):\(String(format: "%02d", s))"
    }

    var body: some View {
        if blocks.isEmpty {
            EmptyView()
        } else {
            let totalSec = max(1, blocks.reduce(0) { $0 + max(30, $1.sec ?? 60) })
            let fallback = PFSportTagStyle598.color(for: PFSportTagStyle598.tag(for: item))
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("STRUCTURED INTENSITY PROFILE")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(NoopLook.textSecondary)
                    Spacer()
                    Text("\(fmtTime(totalSec)) total")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                }

                GeometryReader { geo in
                    let plotW = geo.size.width
                    let plotH = geo.size.height
                    ZStack(alignment: .bottomLeading) {
                        // Subtle horizontal zone gridlines
                        VStack(spacing: 0) {
                            ForEach(0..<4, id: \.self) { idx in
                                Rectangle()
                                    .fill(Color.white.opacity(0.06))
                                    .frame(height: 1)
                                if idx < 3 { Spacer() }
                            }
                        }
                        // Dashed 75% threshold reference line
                        Path { path in
                            let y = plotH * 0.25
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: plotW, y: y))
                        }
                        .stroke(Color(red: 1.0, green: 0.79, blue: 0.42).opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

                        HStack(alignment: .bottom, spacing: 2) {
                            ForEach(Array(blocks.enumerated()), id: \.offset) { idx, b in
                                let frac = CGFloat(max(30, b.sec ?? 60)) / CGFloat(totalSec)
                                let bw = max(4, frac * plotW - 2)
                                let bh = max(10, min(plotH - 4, CGFloat(b.h ?? 55) / 100.0 * (plotH - 4)))
                                let col = PFSportTagStyle598.colorFromHex(b.col, fallback: fallback)
                                let isSel = selectedIdx == idx
                                ZStack(alignment: .top) {
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(LinearGradient(colors: [col.opacity(isSel ? 0.65 : 0.44), col.opacity(0.08)], startPoint: .top, endPoint: .bottom))
                                    Rectangle()
                                        .fill(col)
                                        .frame(height: isSel ? 3.5 : 2.5)
                                    if b.isLap == true && bw >= 18 {
                                        Text("LAP")
                                            .font(.system(size: 7.5, weight: .black))
                                            .foregroundStyle(.white)
                                            .padding(.top, 5)
                                    }
                                }
                                .frame(width: bw, height: bh)
                                .contentShape(Rectangle())
                                .onTapGesture { selectedIdx = idx }
                            }
                        }
                    }
                }
                .frame(height: 112)

                HStack {
                    if let idx = selectedIdx, idx < blocks.count {
                        let b = blocks[idx]
                        let prefix = (b.round != nil && b.rounds != nil) ? "R\(b.round!)/\(b.rounds!) · " : ""
                        Text("\(prefix)\(b.label ?? "Step") (\(b.end ?? ""))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NoopLook.textPrimary)
                        Spacer()
                        Text(b.target ?? "")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(PFSportTagStyle598.colorFromHex(b.col, fallback: fallback))
                    } else {
                        Text("Tap any block to inspect target")
                            .font(.system(size: 12))
                            .foregroundStyle(NoopLook.textSecondary)
                        Spacer()
                        Text(item.effortLabel ?? "")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(NoopLook.textPrimary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .padding(14)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
            .accessibilityIdentifier("plan598-skyline")
        }
    }
}

// MARK: - Garmin Watch Inspector & In-App Fix Card

struct PFGarminWatchInspector598: View {
    let item: PFPlanWeekDoc.Item
    let onUpdated: () async -> Void

    @State private var expanded = false
    @State private var busy = false
    @State private var statusMsg: String?
    @State private var editing = false
    @State private var sportChoice = "cardio_training"
    @State private var repeatCount = 1
    @State private var editableSteps: [EditableStep] = []

    struct EditableStep: Identifiable {
        let id = UUID()
        var desc: String
        var endMode: String
        var val: Int
        var stepType: String
    }

    var body: some View {
        if let gw = item.garminWatch, let sid = item.sessionId {
            let alerts = (gw.issues ?? []) + (gw.warnings ?? [])
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { expanded.toggle() }
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Garmin Watch")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(NoopLook.textPrimary)
                            let sub = gw.quickFix != nil ? "1 step needs fix · Tap to inspect" : (gw.garminWorkoutId != nil ? "Verified · \(gw.expandedStepCount ?? 0) steps" : "Tap to inspect watch steps")
                            Text(sub)
                                .font(.system(size: 12))
                                .foregroundStyle(NoopLook.textSecondary)
                        }
                        Spacer(minLength: 6)
                        PFGarminBadge598(watch: gw)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(NoopLook.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if expanded {
                    Divider().overlay(Color.white.opacity(0.08))
                    let idText = gw.garminWorkoutId.map { "ID #\($0)" } ?? "Not pushed yet"
                    let stepText = gw.expandedStepCount.map { " · \($0) steps" } ?? ""
                    Text("Sport: \(gw.sportKey ?? "-") · \(idText)\(stepText)")
                        .font(.system(size: 12))
                        .foregroundStyle(NoopLook.textSecondary)

                if !alerts.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(alerts.prefix(3).enumerated()), id: \.offset) { _, msg in
                            Text(msg)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Color(red: 1.0, green: 0.83, blue: 0.80))
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(red: 1.0, green: 0.42, blue: 0.34).opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                ForEach(Array((gw.stepsPreview ?? []).enumerated()), id: \.offset) { _, st in
                    if st.kind == "repeat" {
                        HStack {
                            Text("Repeat ×\(st.iterations ?? 1)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(NoopLook.textPrimary)
                            Spacer()
                            Text("\((st.children ?? []).count) steps")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color(red: 0.369, green: 0.878, blue: 0.722))
                        }
                        ForEach(Array((st.children ?? []).enumerated()), id: \.offset) { idx, ch in
                            stepRow(prefix: "\(idx + 1). ", step: ch)
                        }
                    } else {
                        stepRow(prefix: "", step: st)
                    }
                }

                    VStack(spacing: 8) {
                        if let qf = gw.quickFix, let lbl = qf.label {
                            Button {
                                Task { await sendFix(sid: sid, body: ["session_id": sid, "action": "quick_fix"]) }
                            } label: {
                                Text("⚡ \(lbl)")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 10)
                                    .background(Color(red: 0.369, green: 0.878, blue: 0.722), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(Color.black)
                            }
                            .disabled(busy)
                        }
                        HStack(spacing: 8) {
                            Button {
                                if !editing { seedEditor(from: gw) }
                                editing.toggle()
                            } label: {
                                Text(editing ? "Close Editor" : "✏️ Edit Steps")
                                    .font(.system(size: 13, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(NoopLook.textPrimary)
                            }
                            .disabled(busy)

                            if gw.verdict != "off_watch" {
                                Button {
                                    Task { await sendFix(sid: sid, body: ["session_id": sid, "action": "skip_watch"]) }
                                } label: {
                                    Text("Free-Record")
                                        .font(.system(size: 13, weight: .semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .foregroundStyle(NoopLook.textSecondary)
                                }
                                .disabled(busy)
                            }
                        }
                    }

                    if editing {
                        editorView(sid: sid)
                    }

                    if let statusMsg {
                        Text(statusMsg)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(red: 0.369, green: 0.878, blue: 0.722))
                    }
                }
            }
            .padding(14)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
            .accessibilityIdentifier("plan598-garmin-inspector")
        }
    }

    private func stepRow(prefix: String, step: PFPlanWeekDoc.GarminStepPreview) -> some View {
        HStack {
            Text("\(prefix)\(step.description?.isEmpty == false ? step.description! : (step.stepType ?? "Step"))")
                .font(.system(size: 12.5))
                .foregroundStyle(NoopLook.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Text("\(step.end ?? "") · \(step.target ?? "")")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(step.isLap == true ? Color(red: 1.0, green: 0.79, blue: 0.42) : Color(red: 0.369, green: 0.878, blue: 0.722))
        }
        .padding(.top, 4)
    }

    private func seedEditor(from gw: PFPlanWeekDoc.GarminWatch) {
        sportChoice = gw.sportKey == "running" ? "running" : "cardio_training"
        let firstRep = (gw.stepsPreview ?? []).first(where: { $0.kind == "repeat" })
        repeatCount = max(1, firstRep?.iterations ?? 1)
        let list = firstRep?.children ?? (gw.stepsPreview ?? []).filter { $0.kind != "repeat" }
        editableSteps = list.map { ch in
            let end = ch.end ?? ""
            let mode = ch.isLap == true ? "lap" : (end.hasSuffix("m") ? "distance" : "time")
            var val = 120
            if mode == "time", end.contains(":") {
                let p = end.split(separator: ":")
                if p.count == 2, let m = Int(p[0]), let s = Int(p[1]) { val = m * 60 + s }
            } else if mode == "distance" {
                let digits = end.filter { $0.isNumber || $0 == "." }
                if let d = Double(digits) { val = end.contains("km") ? Int(d * 1000) : Int(d) }
            }
            return EditableStep(desc: ch.description ?? (ch.stepType ?? "Work"), endMode: mode, val: val, stepType: ch.stepType ?? "interval")
        }
        if editableSteps.isEmpty {
            editableSteps = [EditableStep(desc: item.title ?? "Work", endMode: "time", val: 120, stepType: "interval")]
        }
    }

    private func editorView(sid: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("Sport", selection: $sportChoice) {
                    Text("Cardio / Fitness").tag("cardio_training")
                    Text("Running").tag("running")
                    Text("Indoor Rowing").tag("indoor_rowing")
                    Text("Free-Record").tag("off_watch")
                }
                .pickerStyle(.menu)
                Spacer()
                Stepper("×\(repeatCount)", value: $repeatCount, in: 1...20)
                    .fixedSize()
            }
            ForEach($editableSteps) { $st in
                VStack(alignment: .leading, spacing: 4) {
                    TextField("Step label", text: $st.desc)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Picker("End", selection: $st.endMode) {
                            Text("Timer (s)").tag("time")
                            Text("Dist (m)").tag("distance")
                            Text("Press Lap").tag("lap")
                        }
                        .pickerStyle(.segmented)
                        if st.endMode != "lap" {
                            TextField("Val", value: $st.val, format: .number)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 68)
                        }
                    }
                }
                .padding(8)
                .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Button {
                let stepsPayload: [[String: Any]] = editableSteps.map {
                    ["description": $0.desc, "end_mode": $0.endMode, "value": $0.val, "step_type": $0.stepType, "target_mode": "open"]
                }
                Task {
                    await sendFix(sid: sid, body: [
                        "session_id": sid,
                        "action": "save_steps",
                        "sport": sportChoice,
                        "repeat_count": repeatCount,
                        "steps": stepsPayload,
                    ])
                }
            } label: {
                Text(busy ? "Syncing to Garmin…" : "✓ Save & Re-sync to Garmin")
                    .font(.system(size: 13, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color(red: 0.369, green: 0.878, blue: 0.722), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .foregroundStyle(Color.black)
            }
            .disabled(busy)
        }
        .padding(10)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color(red: 0.369, green: 0.878, blue: 0.722).opacity(0.6), lineWidth: 1))
    }

    private func sendFix(sid: String, body: [String: Any]) async {
        busy = true
        statusMsg = "Updating Garmin watch workout…"
        defer { busy = false }
        do {
            let reply = try await PFAPI.postGarminWatchFix(body)
            if (200...299).contains(reply.status) {
                editing = false
                statusMsg = "✓ Saved and verified on Garmin Connect."
                await onUpdated()
            } else {
                statusMsg = "Garmin update failed (HTTP \(reply.status))."
            }
        } catch {
            statusMsg = "Error: \(error.localizedDescription)"
        }
    }
}

// MARK: - Planned Workout Hero Card, Grouped Session & Visible Coach Cues (v3 Parity)

struct PFPlannedHeroCard598: View {
    let dateLabel: String
    let item: PFPlanWeekDoc.Item

    private var tag: String { PFSportTagStyle598.tag(for: item) }
    private var accent: Color { PFSportTagStyle598.color(for: tag) }

    private var primaryTarget: String {
        if let blocks = item.garminWatch?.profileBlocks,
           let work = blocks.first(where: { ($0.target ?? "").isEmpty == false && $0.target != "Open (no alert)" && $0.isLap != true }),
           let tgt = work.target {
            return tgt
        }
        return item.effortLabel ?? item.title ?? "Planned session"
    }

    private var subtitle: String {
        var parts: [String] = []
        if let m = item.minutes, m > 0 { parts.append("\(m) min") }
        if let km = item.km, km > 0 { parts.append(String(format: "%.1f km", km)) }
        if let e = item.effortLabel, !e.isEmpty, e != primaryTarget { parts.append(e) }
        if let src = item.sourceLabel, !src.isEmpty { parts.append(src) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                PFSportTagPill598(tag: tag)
                Text(dateLabel)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(NoopLook.textSecondary)
                Spacer()
                if let gw = item.garminWatch {
                    PFGarminBadge598(watch: gw)
                }
            }
            Text(primaryTarget)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(NoopLook.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(NoopLook.textSecondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [accent.opacity(0.18), Color.white.opacity(0.03)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(accent.opacity(0.38), lineWidth: 1))
        .accessibilityIdentifier("plan598-hero")
    }
}

struct PFGroupedSessionCard598: View {
    let steps: [PFPlanWeekDoc.GarminStepPreview]

    private func blockTitle(_ st: PFPlanWeekDoc.GarminStepPreview) -> String {
        if st.kind == "repeat" { return "MAIN SET · REPEAT" }
        switch (st.stepType ?? "").lowercased() {
        case "warmup": return "WARM-UP"
        case "cooldown": return "COOL-DOWN"
        case "recovery", "rest": return "RECOVERY"
        default: return "WORK"
        }
    }

    private func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }

    private func parsed(_ row: PFPlanWeekDoc.GarminStepPreview) -> (name: String, dur: String, t1: String, t1Col: Color, t2: String, t3: String) {
        let raw = (row.description?.isEmpty == false ? row.description! : (row.stepType ?? "Work")).trimmingCharacters(in: .whitespacesAndNewlines)
        let low = raw.lowercased()
        let isEasy = low.contains("easy") || low.contains("recover") || row.stepType == "recovery" || row.stepType == "rest"
        var dur = (row.isLap == true) ? "" : (row.end ?? "")
        if dur.isEmpty, let mt = firstMatch("\\b(\\d{1,2}:\\d{2})\\b", in: raw) { dur = mt }
        if dur.isEmpty, let md = firstMatch("\\b(\\d{3,5}\\s*m|\\d+(?:\\.\\d+)?\\s*km)\\b", in: raw) { dur = md }
        let mW = firstMatch("(\\d{2,3}[–-]\\d{2,3}\\s*W)", in: raw)
        let mSplit = firstMatch("(\\d:\\d{2}[–-]\\d:\\d{2}\\s*/500\\s*m)", in: raw)
        let mSpm = firstMatch("(\\d{2}[–-]\\d{2}\\s*SPM)", in: raw)
        let mPace = firstMatch("(\\d:\\d{2}[–-]\\d:\\d{2}\\s*/km)", in: raw)
        let cleanTgt = (row.target != nil && row.target != "Open (no alert)") ? row.target! : ""
        let t1 = mW ?? mPace ?? (!cleanTgt.isEmpty ? cleanTgt : (isEasy ? "Easy" : ""))
        let t2 = mSplit ?? ""
        let t3 = mSpm ?? ""
        var name = raw
        if let r = name.range(of: " - ") { name = String(name[..<r.lowerBound]) }
        if let r = name.range(of: " · ") { name = String(name[..<r.lowerBound]) }
        if let r = name.range(of: "^\\d{1,2}:\\d{2}\\s*(?:at\\s+)?", options: [.regularExpression, .caseInsensitive]) {
            name.removeSubrange(r)
        }
        if let r = name.range(of: ":\\s*\\d{1,2}:\\d{2}$", options: .regularExpression) {
            name.removeSubrange(r)
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = isEasy ? "Easy" : (row.stepType ?? "Work").capitalized }
        else { name = name.prefix(1).uppercased() + name.dropFirst() }
        let col: Color = isEasy ? NoopLook.textSecondary : ((row.stepType == "warmup" || row.stepType == "cooldown") ? Color(red: 0.345, green: 0.722, blue: 1.0) : Color(red: 1.0, green: 0.420, blue: 0.341))
        return (name, dur.isEmpty ? "—" : dur, t1, col, t2, t3)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THE SESSION")
                .font(.system(size: 11.5, weight: .heavy))
                .tracking(1.0)
                .foregroundStyle(NoopLook.textSecondary)
            ForEach(Array(steps.enumerated()), id: \.offset) { _, st in
                VStack(spacing: 0) {
                    HStack {
                        Text(blockTitle(st))
                            .font(.system(size: 11.5, weight: .heavy))
                            .tracking(0.9)
                            .foregroundStyle(NoopLook.textSecondary)
                        Spacer()
                        Text(st.kind == "repeat" ? "×\(st.iterations ?? 1)" : (st.end ?? ""))
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(NoopLook.textPrimary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.white.opacity(0.06))

                    let rows = st.kind == "repeat" ? (st.children ?? []) : [st]
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        let d = parsed(row)
                        Divider().overlay(Color.white.opacity(0.08))
                        HStack(alignment: .center, spacing: 14) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(d.name)
                                    .font(.system(size: 15.5, weight: .bold))
                                    .foregroundStyle(NoopLook.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(d.dur)
                                    .font(.system(size: 21, weight: .heavy))
                                    .foregroundStyle(NoopLook.textPrimary)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 2) {
                                if !d.t1.isEmpty {
                                    Text(d.t1)
                                        .font(.system(size: 17, weight: .heavy))
                                        .foregroundStyle(d.t1Col)
                                }
                                if !d.t2.isEmpty {
                                    Text(d.t2)
                                        .font(.system(size: 13))
                                        .foregroundStyle(NoopLook.textPrimary)
                                }
                                if !d.t3.isEmpty {
                                    Text(d.t3)
                                        .font(.system(size: 12))
                                        .foregroundStyle(NoopLook.textSecondary)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                    }
                }
                .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .accessibilityIdentifier("plan598-grouped-session")
    }
}

struct PFCoachCues598: View {
    let why: String?
    let ifRed: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let why, !why.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !why.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("booked by your coach"),
               !why.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("it is a booked class") {
                VStack(alignment: .leading, spacing: 3) {
                    Text("COACH'S FOCUS")
                        .font(.system(size: 10.5, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(Color(red: 0.369, green: 0.878, blue: 0.722))
                    Text(why)
                        .font(.system(size: 13.5))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.369, green: 0.878, blue: 0.722).opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            if let ifRed, !ifRed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("IF YOU WAKE UP RED")
                        .font(.system(size: 10.5, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(Color(red: 1.0, green: 0.792, blue: 0.420))
                    Text(ifRed)
                        .font(.system(size: 13.5))
                        .foregroundStyle(NoopLook.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 1.0, green: 0.792, blue: 0.420).opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
}


struct PFCollapsedEffortCard599: View {
    let item: PFPlanWeekDoc.Item
    let sessionID: String
    @State private var expanded = false

    private var summaryText: String {
        var parts: [String] = []
        if let e = item.effortLabel, !e.isEmpty { parts.append(e) }
        else if let e = item.effort, !e.isEmpty { parts.append(e.capitalized) }
        if let m = item.minutes, m > 0 { parts.append("\(m) min") }
        return parts.isEmpty ? "Tap to adjust" : parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expanded.toggle() }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("How hard")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(NoopLook.textPrimary)
                        Text(summaryText)
                            .font(.system(size: 12))
                            .foregroundStyle(NoopLook.textSecondary)
                    }
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NoopLook.textSecondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                PFSessionEffortCard544(item: item, sessionID: sessionID)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }
}
