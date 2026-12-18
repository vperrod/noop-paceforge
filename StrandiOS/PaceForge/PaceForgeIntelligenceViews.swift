#if os(iOS)
import SwiftUI
import StrandDesign

// MARK: - Formatting Helpers

private func pfFmtClock(_ sec: Int?) -> String {
    guard let sec else { return "—" }
    let s = max(0, sec)
    return String(format: "%d:%02d", s / 60, s % 60)
}

private func pfFmtHms(_ sec: Int?) -> String {
    guard let sec else { return "—" }
    let s = max(0, sec)
    let h = s / 3600
    let m = (s % 3600) / 60
    let r = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, r) : String(format: "%d:%02d", m, r)
}

private func pfFmtPace(_ secPerKm: Double) -> String {
    let s = max(0, Int(secPerKm.rounded()))
    return String(format: "%d:%02d/km", s / 60, s % 60)
}

// MARK: - 1. Today: Calm Symptom Radar + Bilateral Fatigue (M03, M08)

struct PFSymptomAndBilateralCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            VStack(alignment: .leading, spacing: 12) {
            if let calm = store.doc?.raceWeekCalmMode, calm.active {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PFColor.sky)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Race Week Calm Mode\(calm.daysOut != nil ? " · \(calm.daysOut!)d to \(calm.raceName ?? "Race")" : "")")
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(PFColor.sky)
                        if let note = calm.note {
                            Text(note)
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
                .accessibilityIdentifier("pf-race-week-calm")
            }
            if let radar = store.doc?.symptomRadar, radar.available {
                let status = radar.status ?? "normal"
                let tint: Color = status == "alert" ? PFColor.critical : (status == "watch" ? PFColor.warning : PFColor.positive)
                let badge = status == "normal" ? "Vitals Normal" : (status == "watch" ? "Vitals · Watch" : "Vitals · Alert")
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(tint).frame(width: 9, height: 9).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(badge)
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(tint)
                        if let headline = radar.headline, !headline.isEmpty {
                            Text(headline)
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    if let inR = radar.inRangeCount, let tot = radar.totalCount {
                        Text("\(inR)/\(tot)")
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
                .accessibilityIdentifier("pf-symptom-radar")
            }

            if let bilat = store.doc?.bilateralFatigue {
                PFCard("Recovery & muscles", icon: "figure.strengthtraining.traditional") {
                    VStack(alignment: .leading, spacing: 10) {
                        if !bilat.systemic.isEmpty {
                            HStack(spacing: 8) {
                                ForEach(bilat.systemic) { item in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.source)
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textTertiary)
                                        Text(item.value)
                                            .font(StrandFont.headline)
                                            .foregroundStyle(StrandPalette.textPrimary)
                                        if let lbl = item.label {
                                            Text(lbl)
                                                .font(StrandFont.caption)
                                                .foregroundStyle(StrandPalette.textSecondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.35)))
                                }
                            }
                        }
                        if let local = bilat.local {
                            HStack(spacing: 8) {
                                muscleRecoveryTile("Lower Body", pct: local.lowerBodyRecoveryPct)
                                muscleRecoveryTile("Upper Body", pct: local.upperBodyRecoveryPct)
                            }
                            if !local.mostFatigued.isEmpty {
                                Text("Most fatigued: " + local.mostFatigued.map { "\($0.label) \(Int($0.fatiguePct.rounded()))%" }.joined(separator: " · "))
                                    .font(StrandFont.caption)
                                    .foregroundStyle(PFColor.warning)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-bilateral-fatigue")
            }
        }
        }
    }

    private func muscleRecoveryTile(_ title: String, pct: Double?) -> some View {
        let val = pct ?? 100
        let col: Color = val < 40 ? PFColor.critical : (val < 70 ? PFColor.warning : PFColor.positive)
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
            Text(pct != nil ? "\(Int(val.rounded()))% rec" : "—")
                .font(StrandFont.headline)
                .foregroundStyle(col)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.35)))
    }
}

// MARK: - 2. Plan: Concurrent Training Conflict Warnings (M03)

struct PFPlanConflictsBanner: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let conflicts = store.doc?.conflicts, !conflicts.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(conflicts) { c in
                        let isHigh = c.severity == "high"
                        let tint = isHigh ? PFColor.critical : PFColor.warning
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(tint)
                                Text("Conflict · \(c.session ?? "Upcoming session")")
                                    .font(StrandFont.subhead.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                if !c.muscles.isEmpty {
                                    Text(c.muscles.joined(separator: " · "))
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(tint)
                                }
                            }
                            if let msg = c.message {
                                Text(msg)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if let sug = c.suggestion {
                                Text("Coach: \(sug)")
                                    .font(StrandFont.caption.weight(.medium))
                                    .foregroundStyle(PFColor.positive)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous)
                                .fill(tint.opacity(0.10))
                                .overlay(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))
                        )
                    }
                }
                .accessibilityIdentifier("pf-plan-conflicts")
            }
        }
    }
}

// MARK: - 3. Journal: Event-Driven Dynamic AI Journal (M02)

/// Compact Today card showing the next unanswered dynamic question (one-tap chips) or Today's takeaway.
struct PFDynamicJournalTodayCard: View {
    @ObservedObject private var store = PFDynamicJournalStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let doc = store.doc {
                let nextPrompt = doc.prompts.first(where: { $0.answer == nil })
                PFCard(nextPrompt != nil ? "Today's check-in" : "Today's takeaway", icon: "sparkles") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let item = nextPrompt {
                            if let title = item.title, !title.isEmpty {
                                Text(title)
                                    .font(StrandFont.subhead.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                            }
                            if let q = item.prompt, !q.isEmpty {
                                Text(q)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if !item.options.isEmpty {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 6) {
                                    ForEach(item.options, id: \.self) { opt in
                                        Button {
                                            Task { await store.saveAnswer(id: item.id, answer: opt) }
                                        } label: {
                                            Text(opt)
                                                .font(StrandFont.caption.weight(.medium))
                                                .foregroundStyle(StrandPalette.textPrimary)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                        .fill(StrandPalette.hairline.opacity(0.35))
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                            let remaining = doc.prompts.filter { $0.answer == nil }.count
                            if remaining > 1 {
                                Text("\(remaining - 1) more question\(remaining - 1 == 1 ? "" : "s") in the Journal tab")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                            }
                        } else if let synth = doc.dailySynthesis {
                            Text(synth.headline ?? "Check-in logged")
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                            if let text = synth.text, !text.isEmpty {
                                Text(text)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-today-dynamic-journal")
            }
        }
    }
}

struct PFDynamicJournalSection: View {
    @ObservedObject private var store = PFDynamicJournalStore.shared
    @State private var noteDrafts: [String: String] = [:]
    @State private var showCustomize = false
    @State private var showRetired = false
    @State private var customHabitDraft = ""
    @State private var impactMetric: String = "recovery" // recovery | hrv | sleep

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let doc = store.doc {
                // 1. Today's Cause -> Effect Habit Insight
                if let synth = doc.dailySynthesis {
                    PFCard("Today's habit insight", icon: "sparkles") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(synth.headline ?? "Log yesterday's habits (15 sec)")
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                            if let text = synth.text, !text.isEmpty {
                                Text(text)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-dynamic-journal-synthesis")
                }

                // 2. Daily 1-Tap Yes/No Habit Check-In (WHOOP-style, explicitly dated to Yesterday)
                if !doc.whoopHabits.isEmpty {
                    let loggedCount = doc.whoopHabits.filter { $0.answer == "yes" || $0.answer == "no" }.count
                    let dayTitle = doc.dateContext?.habitDateLabel ?? "Yesterday"
                    PFCard("Log \(dayTitle) (\(loggedCount)/\(doc.whoopHabits.count))", icon: "checkmark.circle.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            if let sub = doc.dateContext?.subtitle, !sub.isEmpty {
                                Text(sub)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(PFColor.sky)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            ForEach(doc.whoopHabits) { h in
                                HStack(alignment: .center, spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(h.label)
                                                .font(StrandFont.subhead.weight(.semibold))
                                                .foregroundStyle(StrandPalette.textPrimary)
                                            if let badge = h.statusBadge, !badge.isEmpty {
                                                Text(badge)
                                                    .font(StrandFont.caption.weight(.bold))
                                                    .foregroundStyle(h.unlocked ? ((h.recoveryDiff ?? 0) <= -3 ? PFColor.critical : ((h.recoveryDiff ?? 0) >= 3 ? PFColor.positive : StrandPalette.textSecondary)) : PFColor.sky)
                                            }
                                        }
                                        Text(h.question)
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                            .lineLimit(2)
                                    }
                                    Spacer(minLength: 6)
                                    HStack(spacing: 6) {
                                        habitToggleButton(title: "Yes", selected: h.answer == "yes") {
                                            Task { await store.saveAnswer(id: h.id, answer: h.answer == "yes" ? "" : "yes") }
                                        }
                                        habitToggleButton(title: "No", selected: h.answer == "no") {
                                            Task { await store.saveAnswer(id: h.id, answer: h.answer == "no" ? "" : "no") }
                                        }
                                    }
                                }
                                if h.id != doc.whoopHabits.last?.id {
                                    Divider().overlay(StrandPalette.hairline)
                                }
                            }

                            DisclosureGroup("Customize habits or add custom", isExpanded: $showCustomize) {
                                VStack(alignment: .leading, spacing: 10) {
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        HStack(spacing: 6) {
                                            ForEach(doc.habitCatalog) { item in
                                                Button {
                                                    Task { await store.toggleHabit(key: item.key) }
                                                } label: {
                                                    Text((item.active ? "✓ " : "+ ") + item.label)
                                                        .font(StrandFont.caption.weight(.semibold))
                                                        .padding(.horizontal, 10)
                                                        .padding(.vertical, 6)
                                                        .background(Capsule().fill(item.active ? PFColor.positive : StrandPalette.hairline.opacity(0.5)))
                                                        .foregroundStyle(item.active ? Color.black : StrandPalette.textPrimary)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                    }
                                    HStack(spacing: 8) {
                                        TextField("Add custom habit (e.g. Creatine 5g)…", text: $customHabitDraft)
                                            .textFieldStyle(.roundedBorder)
                                        Button("Add") {
                                            let val = customHabitDraft
                                            customHabitDraft = ""
                                            Task { await store.addCustomHabit(label: val) }
                                        }
                                        .buttonStyle(.borderedProminent)
                                    }
                                }
                                .padding(.top, 8)
                            }
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(PFColor.sky)
                        }
                    }
                    .accessibilityIdentifier("pf-whoop-habit-checkin")
                }

                // 3. Visual Impact Dashboard (Green/Red Bars + Metric Switcher + 5Y/5N Unlocking)
                if let dash = doc.impactDashboard {
                    PFCard("Behavior impact dashboard", icon: "chart.bar.xaxis") {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                metricChip("Rec %", key: "recovery")
                                metricChip("HRV ms", key: "hrv")
                                metricChip("Sleep", key: "sleep")
                                Spacer()
                                Text("5+ Yes & No")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textTertiary)
                            }

                            let rows: [(PFDynamicJournalDoc.ImpactItem, Double)] = dash.unlocked.compactMap { item in
                                let v: Double? = impactMetric == "hrv" ? item.hrvDiff : (impactMetric == "sleep" ? item.sleepDiff : item.recoveryDiff)
                                guard let val = v else { return nil }
                                return (item, val)
                            }.sorted { abs($0.1) > abs($1.1) }

                            let unit = impactMetric == "hrv" ? " ms" : (impactMetric == "sleep" ? " pts" : "%")
                            let maxAbs = max(impactMetric == "recovery" ? 15.0 : 6.0, rows.map { abs($0.1) }.max() ?? 15.0)

                            if rows.isEmpty {
                                Text("Log 5 Yes and 5 No days to unlock personal \(impactMetric.uppercased()) impact bars.")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            } else {
                                ForEach(rows.prefix(8), id: \.0.id) { item, val in
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(item.label)
                                                .font(StrandFont.caption.weight(.semibold))
                                                .foregroundStyle(StrandPalette.textPrimary)
                                            Text("\(item.nYes)Y / \(item.nNo)N")
                                                .font(StrandFont.caption)
                                                .foregroundStyle(StrandPalette.textTertiary)
                                            Spacer()
                                            Text(String(format: "%+.1f%@", val, unit))
                                                .font(StrandFont.caption.weight(.bold))
                                                .foregroundStyle(val >= 0 ? PFColor.positive : PFColor.critical)
                                        }
                                        GeometryReader { geo in
                                            let half = geo.size.width / 2.0
                                            let barW = max(4.0, min(half, (abs(val) / maxAbs) * half))
                                            ZStack(alignment: .center) {
                                                RoundedRectangle(cornerRadius: 4).fill(StrandPalette.hairline.opacity(0.35))
                                                HStack(spacing: 0) {
                                                    if val < 0 {
                                                        Spacer(minLength: 0)
                                                        RoundedRectangle(cornerRadius: 4).fill(PFColor.critical).frame(width: barW)
                                                        Rectangle().fill(StrandPalette.textTertiary.opacity(0.5)).frame(width: 1)
                                                        Spacer().frame(width: half)
                                                    } else {
                                                        Spacer().frame(width: half)
                                                        Rectangle().fill(StrandPalette.textTertiary.opacity(0.5)).frame(width: 1)
                                                        RoundedRectangle(cornerRadius: 4).fill(PFColor.positive).frame(width: barW)
                                                        Spacer(minLength: 0)
                                                    }
                                                }
                                            }
                                        }
                                        .frame(height: 8)
                                    }
                                }
                            }

                            if !dash.unlocking.isEmpty {
                                Divider().overlay(StrandPalette.hairline)
                                Text("Unlocking soon (need 5 Yes & 5 No)")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textSecondary)
                                ForEach(dash.unlocking.prefix(4)) { u in
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(u.label).font(StrandFont.caption.weight(.medium)).foregroundStyle(StrandPalette.textPrimary)
                                            Spacer()
                                            Text("\(u.progressPct)%").font(StrandFont.caption).foregroundStyle(PFColor.sky)
                                        }
                                        ProgressView(value: Double(u.progressPct) / 100.0)
                                            .tint(PFColor.sky)
                                        if let st = u.statusText {
                                            Text(st).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-whoop-impact-dashboard")
                }

                // 4. Optional Contextual Check-In & Daily Note
                if !doc.prompts.isEmpty {
                    PFCard("Coach check-in & note", icon: "text.bubble.fill") {
                        VStack(alignment: .leading, spacing: 12) {
                            ForEach(doc.prompts) { item in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(item.title ?? "Note")
                                            .font(StrandFont.subhead.weight(.semibold))
                                            .foregroundStyle(StrandPalette.textPrimary)
                                        Spacer()
                                        Text(item.answer != nil ? "Logged ✓" : "Optional")
                                            .font(StrandFont.caption.weight(.semibold))
                                            .foregroundStyle(item.answer != nil ? PFColor.positive : StrandPalette.textTertiary)
                                    }
                                    if let q = item.prompt {
                                        Text(q)
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    if item.kind == "free_text" {
                                        HStack(spacing: 8) {
                                            TextField("Travel, pain, fueling, or anything unusual…", text: Binding(
                                                get: { noteDrafts[item.id] ?? item.answer ?? "" },
                                                set: { noteDrafts[item.id] = $0 }
                                            ))
                                            .textFieldStyle(.roundedBorder)
                                            Button("Save") {
                                                let val = (noteDrafts[item.id] ?? item.answer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                                Task { await store.saveAnswer(id: item.id, answer: val) }
                                            }
                                            .buttonStyle(.borderedProminent)
                                        }
                                    } else {
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 8) {
                                                ForEach(item.options, id: \.self) { opt in
                                                    let selected = item.answer == opt
                                                    Button {
                                                        Task { await store.saveAnswer(id: item.id, answer: selected ? "" : opt) }
                                                    } label: {
                                                        Text(opt)
                                                            .font(StrandFont.caption.weight(.semibold))
                                                            .padding(.horizontal, 12)
                                                            .padding(.vertical, 7)
                                                            .background(Capsule().fill(selected ? PFColor.positive : StrandPalette.hairline.opacity(0.5)))
                                                            .foregroundStyle(selected ? Color.black : StrandPalette.textPrimary)
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        }
                                    }
                                }
                                if item.id != doc.prompts.last?.id {
                                    Divider().overlay(StrandPalette.hairline)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-dynamic-journal-prompts")
                }

                // 5. Auto-Retired Constant Habits
                if !doc.retiredHabits.isEmpty {
                    DisclosureGroup("Paused constant habits (\(doc.retiredHabits.count))", isExpanded: $showRetired) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(doc.retiredHabits) { h in
                                HStack {
                                    Text(h.label ?? h.rawId ?? "Habit")
                                        .font(StrandFont.caption.weight(.medium))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                    Spacer()
                                    Text(h.reason ?? "\(h.yes ?? 0) Yes / \(h.no ?? 0) No")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textTertiary)
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
                }
            } else if store.isLoading {
                ProgressView("Loading journal…")
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding()
            } else if let err = store.errorMessage {
                Text(err).font(StrandFont.caption).foregroundStyle(PFColor.warning)
            }
        }
        .task {
            if store.doc == nil { await store.refresh() }
        }
    }

    private func habitToggleButton(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(StrandFont.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(selected ? (title == "Yes" ? PFColor.positive : PFColor.sky) : StrandPalette.hairline.opacity(0.45)))
                .foregroundStyle(selected ? Color.black : StrandPalette.textPrimary)
        }
        .buttonStyle(.plain)
    }

    private func metricChip(_ title: String, key: String) -> some View {
        let active = impactMetric == key
        return Button {
            impactMetric = key
        } label: {
            Text(title)
                .font(StrandFont.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(active ? PFColor.positive : StrandPalette.hairline.opacity(0.45)))
                .foregroundStyle(active ? Color.black : StrandPalette.textPrimary)
        }
        .buttonStyle(.plain)
    }

    private func insightRowView(_ row: PFDynamicJournalDoc.InsightRow, tag: String) -> some View {
        let val = row.pct ?? row.diff ?? 0
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.label ?? row.behaviour ?? "Factor")
                    .font(StrandFont.caption.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                Text(row.note ?? row.detail ?? "\(row.device ?? "") \(row.measure ?? "")")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .lineLimit(2)
            }
            Spacer()
            Text(row.pct != nil || row.diff != nil ? String(format: "%+.1f%%", val) : tag)
                .font(StrandFont.caption.weight(.bold))
                .foregroundStyle(val >= 0 ? PFColor.positive : PFColor.warning)
        }
    }
}

// MARK: - 4. Health: Healthspan, Pace of Aging & Unified PR Hub (M07, M12)

struct PFHealthspanAndPRsCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            VStack(alignment: .leading, spacing: 12) {
            if let hs = store.doc?.healthspan, hs.available {
                PFCard("Healthspan & pace of aging", icon: "hourglass") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("PaceForge Age").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                Text(hs.bioAge != nil ? String(format: "%.1f yrs", hs.bioAge!) : "—")
                                    .font(StrandFont.headline)
                                    .foregroundStyle(PFColor.positive)
                            }
                            if let delta = hs.deltaYears {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("vs Chronological").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                    Text(String(format: "%+.1f yrs", delta))
                                        .font(StrandFont.subhead.weight(.bold))
                                        .foregroundStyle(delta <= 0 ? PFColor.positive : PFColor.warning)
                                }
                            }
                            Spacer()
                            if let poa = hs.paceOfAging {
                                Text(String(format: "%.2f×", poa))
                                    .font(StrandFont.subhead.weight(.bold))
                                    .foregroundStyle(PFColor.positive)
                            }
                        }
                        ForEach(hs.levers) { lv in
                            HStack {
                                Text("\(lv.label) (\(lv.value))")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text(String(format: "%+.1f yrs", lv.impactYears))
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(lv.impactYears < 0 ? PFColor.positive : (lv.impactYears > 0 ? PFColor.warning : StrandPalette.textSecondary))
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-healthspan-card")
            }

            if let pr = store.doc?.prHub, pr.available {
                PFCard("PRs, best efforts & streak", icon: "trophy.fill") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("🔥 \(pr.streakWeeks ?? 0)-week streak")
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                            Spacer()
                            Text("\(pr.totalActivities ?? 0) workouts")
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        if !pr.runBests90d.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(pr.runBests90d) { b in
                                        VStack(spacing: 2) {
                                            Text(b.label).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                            Text(pfFmtPace(b.paceSPerKm)).font(StrandFont.caption.weight(.bold)).foregroundStyle(StrandPalette.textPrimary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.35)))
                                    }
                                }
                            }
                        }
                        if let bm = pr.benchmarks {
                            HStack {
                                Text("HM \(pfFmtHms(pr.hmPrognosisSec))")
                                Spacer()
                                Text("Row 500m \(pfFmtClock(bm.row500mSec)) · Ski \(pfFmtClock(bm.ski500mSec))")
                            }
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
                .accessibilityIdentifier("pf-pr-hub-card")
            }
        }
        }
    }
}

// MARK: - 5. Health: 14-Muscle Fatigue & Recovery Map (M04)

struct PFMuscleFatigueOverviewCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.muscleMap == nil { await store.refresh() }
            }
            if let map = store.muscleMap, !map.muscles.isEmpty {
                let sorted = map.muscles.values.sorted { ($0.fatiguePct ?? 0) > ($1.fatiguePct ?? 0) }
                let intensities = Dictionary(uniqueKeysWithValues: map.muscles.map { ($0.key, $0.value.fatiguePct ?? 0) })
                PFCard("14-muscle fatigue & recovery", icon: "figure.stand") {
                    VStack(alignment: .leading, spacing: 10) {
                        PFAnatomicalBodyFigureView(intensities: intensities)
                        Divider().overlay(StrandPalette.hairline)
                        ForEach(sorted.prefix(8)) { m in
                            let fat = m.fatiguePct ?? 0
                            let col: Color = fat >= 70 ? PFColor.critical : (fat >= 40 ? PFColor.warning : PFColor.positive)
                            HStack(spacing: 8) {
                                Text(m.label ?? m.id)
                                    .font(StrandFont.caption.weight(.medium))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                    .frame(width: 96, alignment: .leading)
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(StrandPalette.hairline)
                                        Capsule().fill(col).frame(width: max(4, geo.size.width * CGFloat(min(1, fat / 100))))
                                    }
                                }
                                .frame(height: 7)
                                Text("\(Int(fat.rounded()))%")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(col)
                                    .frame(width: 36, alignment: .trailing)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-muscle-fatigue-card")
            }
        }
    }
}

// MARK: - 6. Train → HYROX: Race Pacing Simulator (M09)

struct PFHyroxPacingCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared
    private let divisions = ["open", "pro", "doubles"]

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let hp = store.doc?.hyroxPacing, hp.available {
                PFCard("HYROX pacing simulator", icon: "stopwatch.fill") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            ForEach(divisions, id: \.self) { div in
                                let active = store.division == div
                                Button {
                                    Task { await store.refresh(division: div) }
                                } label: {
                                    Text(div.uppercased())
                                        .font(StrandFont.caption.weight(.bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(active ? PFColor.positive : StrandPalette.hairline.opacity(0.5)))
                                        .foregroundStyle(active ? Color.black : StrandPalette.textPrimary)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Text("Goal \(hp.goalTimeStr ?? "—")")
                                .font(StrandFont.caption.weight(.semibold))
                                .foregroundStyle(PFColor.positive)
                        }

                        Text("Past \(pfFmtHms(hp.pastTotalSec)) · Isolated RoxZone \(pfFmtClock(hp.roxzonePastSec)) → \(pfFmtClock(hp.roxzoneTargetSec))")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)

                        if let ag = hp.adrenalineGuard, let adv = ag.advice, !adv.isEmpty {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "flame.fill")
                                    .font(.caption)
                                    .foregroundStyle(PFColor.warning)
                                Text(adv)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textPrimary)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PFColor.warning.opacity(0.12)))
                        }

                        Divider().overlay(StrandPalette.hairline)

                        ForEach(hp.stationSplits.prefix(8)) { s in
                            HStack {
                                Text(s.label).font(StrandFont.caption).foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                Text("\(pfFmtClock(s.pastSec)) → \(pfFmtClock(s.targetSec))")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(PFColor.positive)
                            }
                        }

                        if let hc = store.doc?.proSport?.hyroxCompromised, hc.available, !hc.penalties.isEmpty {
                            Divider().overlay(StrandPalette.hairline)
                            Text("Station-to-run compromised penalty (\(hc.racesAnalysed ?? 0) races)")
                                .font(StrandFont.caption.weight(.semibold))
                                .foregroundStyle(StrandPalette.textSecondary)
                            ForEach(hc.penalties.prefix(5)) { p in
                                HStack {
                                    Text(p.station).font(StrandFont.caption).foregroundStyle(StrandPalette.textPrimary)
                                    Spacer()
                                    Text(String(format: "+%.1fs/km", p.avgPenaltyS))
                                        .font(StrandFont.caption.weight(.bold))
                                        .foregroundStyle(p.avgPenaltyS >= 40 ? PFColor.warning : PFColor.sky)
                                }
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-hyrox-pacing-card")
            }
        }
    }
}

// MARK: - 7. Train → Strength: Quick Set / Weight / RPE Logger + 1-Tap Swaps (M06)

struct PFQuickStrengthLoggerCard: View {
    @ObservedObject private var store = PFStrengthLogStore.shared
    @State private var exercise = "Trap Bar Deadlift"
    @State private var setsText = "3"
    @State private var repsText = "8"
    @State private var weightText = "80"
    @State private var rpeText = "8"

    var body: some View {
        PFCard("Strength log & swaps", icon: "dumbbell.fill") {
            VStack(alignment: .leading, spacing: 10) {
                TextField("Exercise", text: $exercise)
                    .textFieldStyle(.roundedBorder)

                if let alts = matchedSwaps, !alts.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text("Swap:").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                            ForEach(alts, id: \.self) { alt in
                                Button {
                                    exercise = alt
                                } label: {
                                    Text(alt)
                                        .font(StrandFont.caption)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(StrandPalette.hairline.opacity(0.5)))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    labeledField("Sets", text: $setsText)
                    labeledField("Reps", text: $repsText)
                    labeledField("kg", text: $weightText)
                    labeledField("RPE", text: $rpeText)
                }

                HStack {
                    Button {
                        let ex = exercise.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !ex.isEmpty else { return }
                        Task {
                            await store.logSet(
                                exercise: ex,
                                sets: Int(setsText) ?? 3,
                                reps: Int(repsText) ?? 8,
                                weightKg: Double(weightText) ?? 0,
                                rpe: Double(rpeText)
                            )
                        }
                    } label: {
                        Text(store.isSaving ? "Saving…" : "Log set")
                            .font(StrandFont.caption.weight(.bold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isSaving)
                }

                if let msg = store.statusMessage {
                    Text(msg).font(StrandFont.caption).foregroundStyle(PFColor.positive)
                }

                if let entries = store.doc?.entries, !entries.isEmpty {
                    Divider().overlay(StrandPalette.hairline)
                    ForEach(entries.prefix(4)) { e in
                        HStack {
                            Text(e.exercise).font(StrandFont.caption.weight(.medium)).foregroundStyle(StrandPalette.textPrimary)
                            Spacer()
                            Text("\(e.sets)×\(e.reps) @ \(String(format: "%.1f", e.weightKg))kg" + (e.est1rmKg != nil ? " · e1RM \(String(format: "%.0f", e.est1rmKg!))" : ""))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("pf-strength-logger-card")
        .task {
            if store.doc == nil { await store.refresh() }
        }
    }

    private var matchedSwaps: [String]? {
        guard let swaps = store.doc?.swaps else { return nil }
        let key = exercise.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return swaps.first(where: { $0.key.lowercased() == key })?.value
    }

    private func labeledField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            TextField(title, text: text)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: - 8. Train → Bike: Coggan % FTP Zones (M13)

struct PFCyclingZonesCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let cz = store.doc?.cyclingZones, cz.available {
                PFCard("Coggan % FTP zones", icon: "bolt.fill") {
                    VStack(alignment: .leading, spacing: 6) {
                        if let ftp = cz.ftpW {
                            Text("FTP \(ftp) W").font(StrandFont.caption.weight(.semibold)).foregroundStyle(PFColor.sky)
                        }
                        ForEach(cz.zones) { z in
                            HStack {
                                Text("\(z.zone) · \(z.name)")
                                    .font(StrandFont.caption.weight(.medium))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                Text("\(z.pct) · \(z.lo)–\(z.hi != nil ? "\(z.hi!) W" : "max")")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(PFColor.sky)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-cycling-zones-card")
            }
        }
    }
}

// MARK: - 9. Coach → Ask: Equipment-Aware Workout Builder (M10)

struct PFEquipmentWorkoutBuilderCard: View {
    private let kit = ["Sled", "SkiErg", "RowErg", "Assault Bike", "Treadmill", "Barbell", "DBs", "Wall Ball"]
    private let durations = [30, 45, 60]
    @State private var selectedKit: Set<String> = ["RowErg", "DBs"]
    @State private var duration = 45

    var body: some View {
        PFCard("Equipment-aware workout builder", icon: "wand.and.stars") {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(kit, id: \.self) { item in
                            let on = selectedKit.contains(item)
                            Button {
                                if on { selectedKit.remove(item) } else { selectedKit.insert(item) }
                            } label: {
                                Text(item)
                                    .font(StrandFont.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(on ? PFColor.positive : StrandPalette.hairline.opacity(0.5)))
                                    .foregroundStyle(on ? Color.black : StrandPalette.textPrimary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 8) {
                    ForEach(durations, id: \.self) { d in
                        let on = duration == d
                        Button {
                            duration = d
                        } label: {
                            Text("\(d)m")
                                .font(StrandFont.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(on ? PFColor.sky : StrandPalette.hairline.opacity(0.5)))
                                .foregroundStyle(on ? Color.black : StrandPalette.textPrimary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Button("Fill prompt") {
                        let eq = selectedKit.isEmpty ? "bodyweight only" : selectedKit.sorted().joined(separator: ", ")
                        PFChatPrefill.shared.text = "Build me a \(duration)-minute workout for today using \(eq), respecting my current recovery and local muscle fatigue."
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .accessibilityIdentifier("pf-equipment-builder-card")
    }
}
// MARK: - 10. Health: WHOOP R-R Autonomic Engine & Training Load Focus (Phase C + D)

struct PFWhoopAutonomicAndLoadFocusCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            VStack(alignment: .leading, spacing: 12) {
                if let wa = store.doc?.whoopAutonomic, wa.available {
                    PFCard("WHOOP R-R autonomic & recovery tail", icon: "waveform.path.ecg") {
                        VStack(alignment: .leading, spacing: 8) {
                            if let ov = wa.overnight, ov.available {
                                HStack(spacing: 8) {
                                    if let peak = ov.peak5mHrvRmssd {
                                        autonomicTile("Peak 5m HRV", value: String(format: "%.0f ms", peak), sub: ov.avgHrvRmssd != nil ? String(format: "avg %.0f ms", ov.avgHrvRmssd!) : nil, color: PFColor.positive)
                                    }
                                    if let nadir = ov.nadirBpm {
                                        autonomicTile("RHR Nadir", value: "\(Int(nadir.rounded())) bpm", sub: ov.nadirUtc, color: PFColor.sky)
                                    }
                                    if let sdnn = ov.avgSdnn {
                                        autonomicTile("SDNN", value: "\(Int(sdnn.rounded())) ms", sub: ov.sdnnToRmssdRatio != nil ? String(format: "%.1f× rMSSD", ov.sdnnToRmssdRatio!) : nil, color: StrandPalette.textPrimary)
                                    }
                                }
                            }
                            if let rt = wa.recoveryTail, rt.available {
                                HStack {
                                    Text("Post-workout recovery tail")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    if let h = rt.settledHours {
                                        Text(String(format: "%.1f h to baseline", h))
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(h <= 3.0 ? PFColor.positive : PFColor.warning)
                                    } else if let h1 = rt.hrAt1hBpm {
                                        Text("1h post: \(Int(h1.rounded())) bpm")
                                            .font(StrandFont.caption.weight(.semibold))
                                            .foregroundStyle(StrandPalette.textPrimary)
                                    }
                                }
                            }
                            if let pi = wa.perfusionIndex, pi.available, let ratio = pi.latestRedIrRatio {
                                HStack {
                                    Text("Nocturnal perfusion index")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    let dp = pi.deltaPct ?? 0
                                    Text(String(format: "%.2f (%+.0f%% vs 30d)", ratio, dp))
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-whoop-autonomic")
                }

                if let lf = store.doc?.loadFocus, lf.available,
                   let low = lf.lowAerobicPct, let high = lf.highAerobicPct, let anaerobic = lf.anaerobicPct {
                    PFCard("PaceForge load estimate · 28 days", icon: "chart.bar.fill") {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                autonomicTile("Low Aerobic", value: "\(Int(low.rounded()))%", sub: "Z1–Z2 base", color: PFColor.positive)
                                autonomicTile("High Aerobic", value: "\(Int(high.rounded()))%", sub: "Threshold", color: PFColor.warning)
                                autonomicTile("Anaerobic", value: "\(Int(anaerobic.rounded()))%", sub: "Stations/VO2", color: PFColor.sky)
                            }
                            if let v = lf.verdict, !v.isEmpty {
                                Text(v)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-load-focus")
                }

                if let fr = store.doc?.frontier, fr.available {
                    if let hs = fr.hrvStability, hs.available {
                        PFCard("Autonomic stability & clinical CDC", icon: "heart.text.square.fill") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    if let cv = hs.hrvCv7dPct {
                                        autonomicTile("7d HRV-CV", value: String(format: "%.1f%%", cv), sub: hs.hrvCvBand, color: PFColor.positive)
                                    }
                                    if let ca = fr.cdcArousals, ca.available, let cdc = ca.cdcMs {
                                        autonomicTile("Clinical CDC", value: String(format: "%.1f ms", cdc), sub: ca.cdcBand, color: PFColor.sky)
                                    }
                                    if let ca = fr.cdcArousals, ca.available, let ar = ca.microArousalsPerHr {
                                        autonomicTile("Arousals", value: String(format: "%.1f/hr", ar), sub: ca.fragmentationBand, color: ar <= 2.5 ? PFColor.positive : PFColor.warning)
                                    }
                                }
                                if let q = hs.quadrantLabel {
                                    HStack {
                                        Text("HRV × RHR quadrant")
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                        Spacer()
                                        Text(q)
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(PFColor.positive)
                                    }
                                }
                                if let sc = fr.sriCircadian, sc.available {
                                    HStack {
                                        Text("Sleep regularity (SRI)")
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                        Spacer()
                                        let sri = Int((sc.sriScore ?? 0).rounded())
                                        let peak = sc.circadianPeakWindow ?? "—"
                                        Text("\(sri)/100 · Peak \(peak) UTC")
                                            .font(StrandFont.caption.weight(.semibold))
                                            .foregroundStyle(StrandPalette.textPrimary)
                                    }
                                }
                            }
                        }
                        .accessibilityIdentifier("pf-frontier-autonomic-cdc")
                    }

                    if let dr = fr.daytimeResilience, dr.available {
                        PFCard("Daytime restorative & 14d resilience", icon: "sun.max.fill") {
                            VStack(alignment: .leading, spacing: 8) {
                                let rMin = max(0, dr.restoredMin ?? 0)
                                let eMin = max(0, dr.engagedMin ?? 0)
                                let sMin = max(0, dr.stressedMin ?? 0)
                                let tMin = max(0, dr.trainingMin ?? 0)
                                let tot = Double(max(1, rMin + eMin + sMin + tMin))
                                GeometryReader { geo in
                                    HStack(spacing: 2) {
                                        RoundedRectangle(cornerRadius: 4).fill(PFColor.positive)
                                            .frame(width: max(4, geo.size.width * Double(rMin) / tot))
                                        RoundedRectangle(cornerRadius: 4).fill(PFColor.sky)
                                            .frame(width: max(4, geo.size.width * Double(eMin) / tot))
                                        RoundedRectangle(cornerRadius: 4).fill(PFColor.warning)
                                            .frame(width: max(4, geo.size.width * Double(sMin) / tot))
                                        RoundedRectangle(cornerRadius: 4).fill(Color.purple)
                                            .frame(width: max(4, geo.size.width * Double(tMin) / tot))
                                    }
                                }
                                .frame(height: 10)
                                HStack(spacing: 8) {
                                    autonomicTile("Restored", value: "\(rMin)m", sub: "Restorative", color: PFColor.positive)
                                    autonomicTile("Stressed", value: "\(sMin)m", sub: "High load", color: PFColor.warning)
                                    autonomicTile("Resilience", value: "\(Int((dr.resilienceScore ?? 0).rounded()))", sub: dr.resilienceTier, color: PFColor.sky)
                                }
                            }
                        }
                        .accessibilityIdentifier("pf-frontier-resilience")
                    }

                    if let ev = fr.eveningReport, ev.available {
                        PFCard("Evening report & session cost", icon: "moon.stars.fill") {
                            VStack(alignment: .leading, spacing: 6) {
                                if let hl = ev.headline, !hl.isEmpty {
                                    Text(hl)
                                        .font(StrandFont.subhead.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                                if let hx = ev.sessionCostHyrox, let rd = hx.recoveryDelta {
                                    HStack {
                                        Text("HYROX next-day cost (n=\(hx.n ?? 0))")
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                        Spacer()
                                        Text(String(format: "%+.1f rec", rd))
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(PFColor.warning)
                                    }
                                }
                                if let rn = ev.sessionCostRun, let rd = rn.recoveryDelta {
                                    HStack {
                                        Text("Run next-day cost (n=\(rn.n ?? 0))")
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textSecondary)
                                        Spacer()
                                        Text(String(format: "%+.1f rec", rd))
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(PFColor.sky)
                                    }
                                }
                            }
                        }
                        .accessibilityIdentifier("pf-frontier-evening-report")
                    }
                }
            }
        }
    }

    private func autonomicTile(_ title: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary).lineLimit(1)
            Text(value).font(StrandFont.subhead.weight(.bold)).foregroundStyle(color).lineLimit(1)
            if let sub, !sub.isEmpty {
                Text(sub).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.3)))
    }
}

// MARK: - 11. Health → Vitals: Hume Segmental Symmetry & Performance Anchors

struct PFHumeSymmetryCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let fr = store.doc?.frontier, fr.available, let sym = fr.humeSymmetry, sym.available {
                PFCard("Hume L/R symmetry & anchors", icon: "figure.stand") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            symmetryTile("Legs L/R", value: String(format: "%.1f%%", sym.legSymmetryPct ?? 0), sub: sym.powerWPerKgLegMuscle != nil ? String(format: "%.1f W/kg", sym.powerWPerKgLegMuscle!) : nil, color: PFColor.positive)
                            symmetryTile("Arms L/R", value: String(format: "%.1f%%", sym.armSymmetryPct ?? 0), sub: sym.asOf, color: PFColor.sky)
                            if let pa = fr.performanceAnchors, let spd = pa.speedAt140bpmKmh {
                                symmetryTile("Spd @140", value: String(format: "%.1f", spd), sub: "km/h", color: StrandPalette.textPrimary)
                            }
                        }
                        if let pa = fr.performanceAnchors {
                            if let cs = pa.criticalSpeedPaceS {
                                let m = Int(cs) / 60
                                let s = Int(cs.rounded()) % 60
                                HStack {
                                    Text("Critical speed / D'")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    Text(String(format: "%d:%02d/km · %.0f m", m, s, pa.dPrimeM ?? 0))
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                            }
                            if let rIdx = pa.hybridRunIndex, let sIdx = pa.hybridStrengthIndex {
                                HStack {
                                    Text("Hybrid balance (Run / Strength)")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    Text(String(format: "%.1f / %.1f", rIdx, sIdx))
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(PFColor.positive)
                                }
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-hume-symmetry-card")
            }
        }
    }

    private func symmetryTile(_ title: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary).lineLimit(1)
            Text(value).font(StrandFont.subhead.weight(.bold)).foregroundStyle(color).lineLimit(1)
            if let sub, !sub.isEmpty {
                Text(sub).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.3)))
    }
}

// MARK: - 12. Health → Vitals: Pro Sport Tracking (Durability, W'/D', HRR-60/120, Surface Matrix)

struct PFProSportAnalyticsCard: View {
    @ObservedObject private var store = PFIntelligenceStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let ps = store.doc?.proSport, ps.available {
                PFCard("Pro sport tracking · Durability & HRR", icon: "gauge.with.needle.fill") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            if let dur = ps.durability, dur.available, let sc = dur.durabilityScore {
                                proTile("Durability", value: "\(Int(sc.rounded()))", sub: dur.tier, color: PFColor.positive)
                            }
                            if let hrr = ps.hrr, hrr.available, let h60 = hrr.medianHrr60Bpm {
                                proTile("HRR-60", value: "\(Int(h60.rounded())) bpm", sub: hrr.medianHrr120Bpm != nil ? "120s: \(Int(hrr.medianHrr120Bpm!.rounded()))" : hrr.tier, color: PFColor.sky)
                            }
                            if let wp = ps.wPrime, wp.available, let mt = wp.minTankPct {
                                proTile("W' Tank", value: "\(Int(mt.rounded()))%", sub: wp.peakSpeedKmh != nil ? String(format: "%.1f km/h", wp.peakSpeedKmh!) : nil, color: mt <= 20 ? PFColor.warning : PFColor.positive)
                            }
                        }
                        if let sd = ps.symmetryDrift, sd.available {
                            HStack {
                                Text("Symmetry & GCT drift")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text("\(sd.status ?? "Balanced") · \(sd.avgGctDriftMs != nil ? String(format: "%.1f ms", sd.avgGctDriftMs!) : "—")")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                            }
                        }
                        if let hef = ps.heatEf, hef.available, let adj = hef.avgHeatAdjEf {
                            HStack {
                                Text("Heat-adjusted EF")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text(String(format: "%.2f @ %.0f°C", adj, hef.avgTempC ?? 0))
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                            }
                        }
                        if let sm = ps.shoeSurfaceMatrix, sm.available, !sm.surfaces.isEmpty {
                            Divider().overlay(StrandPalette.hairline)
                            ForEach(sm.surfaces.prefix(3)) { s in
                                HStack {
                                    Text("\(s.label) (\(s.runs))")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                    Spacer()
                                    Text(String(format: "EF %.2f · %.0f spm · %.0fW", s.avgEf ?? 0, s.avgCadence ?? 0, s.avgPowerW ?? 0))
                                        .font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-pro-sport-analytics-card")
            }
        }
    }

    private func proTile(_ title: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary).lineLimit(1)
            Text(value).font(StrandFont.subhead.weight(.bold)).foregroundStyle(color).lineLimit(1)
            if let sub, !sub.isEmpty {
                Text(sub).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.3)))
    }
}

// MARK: - 13. Today: Proactive Morning Journal Card (auto-hides once Yesterday is logged)

struct PFProactiveJournalBannerCard: View {
    @ObservedObject private var store = PFDynamicJournalStore.shared

    var body: some View {
        ZStack {
            Color.clear.frame(width: 0, height: 0).task {
                if store.doc == nil { await store.refresh() }
            }
            if let doc = store.doc,
               let banner = doc.proactiveBanner,
               banner.show {
                let unlogged = doc.whoopHabits.filter { $0.answer != "yes" && $0.answer != "no" }
                if let nextHabit = unlogged.first {
                    let total = max(1, doc.whoopHabits.count)
                    let done = total - unlogged.count
                    PFCard(banner.title ?? "Morning Journal", icon: "sun.horizon.fill") {
                        VStack(alignment: .leading, spacing: 10) {
                            if let sub = banner.subtitle, !sub.isEmpty {
                                Text(sub)
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(nextHabit.label)
                                        .font(StrandFont.subhead.weight(.bold))
                                        .foregroundStyle(StrandPalette.textPrimary)
                                    Text(nextHabit.question)
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 6)
                                HStack(spacing: 6) {
                                    Button {
                                        Task { await store.saveAnswer(id: nextHabit.id, answer: "yes") }
                                    } label: {
                                        Text("Yes")
                                            .font(StrandFont.caption.weight(.bold))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(PFColor.positive))
                                            .foregroundStyle(Color.black)
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        Task { await store.saveAnswer(id: nextHabit.id, answer: "no") }
                                    } label: {
                                        Text("No")
                                            .font(StrandFont.caption.weight(.bold))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 7)
                                            .background(Capsule().fill(StrandPalette.hairline.opacity(0.6)))
                                            .foregroundStyle(StrandPalette.textPrimary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            HStack {
                                ProgressView(value: Double(done) / Double(total))
                                    .tint(PFColor.positive)
                                Text("\(done)/\(total)")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textTertiary)
                                Button {
                                    NotificationCenter.default.post(name: .pfSelectTab, object: 4)
                                } label: {
                                    Text("Impacts →")
                                        .font(StrandFont.caption.weight(.bold))
                                        .foregroundStyle(PFColor.sky)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .accessibilityIdentifier("pf-today-proactive-journal")
                }
            }
        }
    }
}

// MARK: - 14. Today: Actionable Cockpit (Garmin Strip + Morning Brief + Sport Performance Pulse + Tonight Levers)

private struct PFStrapStepCheck: View {
    @EnvironmentObject private var repo: Repository
    let day: String
    let received: Bool
    @State private var checking = false
    @State private var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Strap steps · \(day)").fontWeight(.semibold)
            Text(received ? "Server · Daily total received" : "Server · No daily total on file")
            Text(repo.strapDay(day)?.steps == nil ? "iPhone · No strap total on file" : "iPhone · Strap total available")
            if let result { Text(result) }
            Button(checking ? "Checking…" : "Check motion data on iPhone") {
                checking = true
                Task { @MainActor in
                    defer { checking = false }
                    let calendar = Calendar.current
                    let end = calendar.startOfDay(for: Date())
                    guard let start = calendar.date(byAdding: .day, value: -1, to: end),
                          Repository.localDayKey(start) == day else {
                        result = "Dates differ. Refresh Today before comparing."
                        return
                    }
                    let ticks = await repo.strapStepTicks(from: Int(start.timeIntervalSince1970),
                                                         to: Int(end.timeIntervalSince1970) - 1)
                    result = ticks == nil ? "No usable counter data found on this phone."
                        : "Motion counter available. The daily total is calculated separately."
                }
            }
            .disabled(checking)
            .frame(minHeight: 44)
        }
    }
}

struct PFActionableTodayCockpitSection: View {
    private let hiding = PFHiding()
    @ObservedObject private var store = PFTodayCockpitStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(width: 0, height: 0).task {
                await store.refresh()
            }
            if store.unavailable {
                Button("Today’s details could not refresh · Retry") { Task { await store.refresh() } }
                    .font(StrandFont.subhead)
            }
            if let doc = store.doc, doc.asOf == PFAPI.todayISO {
                VStack(alignment: .leading, spacing: 12) {
                    // Keep the dated call visible before the detailed measurements.
                    if let mb = doc.morningBrief {
                        PFCard("Today’s call", icon: "sparkles") {
                            VStack(alignment: .leading, spacing: 6) {
                                if let verdict = mb.verdict, !verdict.isEmpty {
                                    Text(hiding.text(verdict))
                                        .font(LookFont.text(17, weight: .semibold))
                                        .foregroundStyle(NoopLook.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("pf-today-call-verdict")
                                }
                                if let source = mb.sourceLabel {
                                    Text("Source · \(source)")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                }
                                if let w = mb.why, !w.isEmpty, w != mb.verdict {
                                    Text(hiding.text(w))
                                        .font(LookFont.text(14, weight: .medium))
                                        .foregroundStyle(StrandPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if let pk = mb.circadianPeak {
                                    HStack {
                                        Text("Estimated window")
                                            .font(StrandFont.caption)
                                            .foregroundStyle(StrandPalette.textTertiary)
                                        Spacer()
                                        Text(pk)
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(PFColor.sky)
                                    }
                                }
                            }
                        }
                        .accessibilityIdentifier("pf-today-morning-brief")
                    }

                    DisclosureGroup("Performance evidence and recovery") {
                        evidence(doc)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: NoopLook.Metric.tileRadius, style: .continuous).fill(NoopLook.card))
                    .accessibilityIdentifier("pf-today-evidence")
                }
            }
        }
    }

    private func evidence(_ doc: PFTodayCockpitDoc) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // These are watch readings, separate from PaceForge recovery.
            if let gs = doc.garminStrip, gs.readiness != nil || gs.bodyBatteryPeak != nil || gs.daysToRace != nil {
                HStack(spacing: 8) {
                    Text("Garmin")
                        .font(StrandFont.caption.weight(.bold))
                        .foregroundStyle(PFColor.sky)
                    if let r = gs.readiness {
                        Text("Readiness \(r)")
                            .font(StrandFont.caption.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    if let bb = gs.bodyBatteryPeak {
                        Text("Body Battery \(Int(bb.rounded()))")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    Spacer()
                    if let d = gs.daysToRace, d >= 0 {
                        Text("\(d)d to race")
                            .font(StrandFont.caption.weight(.bold))
                            .foregroundStyle(PFColor.warning)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NoopLook.card))
                .accessibilityIdentifier("pf-today-garmin-strip")
            }

            if let coverage = doc.deviceCoverage, !coverage.rows.isEmpty {
                DisclosureGroup("Device coverage · 30 days") {
                    VStack(alignment: .leading, spacing: 12) {
                        Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 10) {
                            GridRow {
                                Text("Days").gridColumnAlignment(.leading)
                                Text("Strap")
                                Text("Garmin")
                            }
                            .foregroundStyle(StrandPalette.textSecondary)
                            ForEach(coverage.rows, id: \.label) { row in
                                GridRow {
                                    Text(row.label)
                                    Text(String(row.strap))
                                    Text(String(row.garmin))
                                }
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("\(row.label), strap \(row.strap) days, Garmin \(row.garmin) days")
                            }
                        }
                        .monospacedDigit()
                        Text(coverage.note).foregroundStyle(StrandPalette.textSecondary)
                        ForEach(coverage.groups ?? [], id: \.title) { group in
                            DisclosureGroup(group.title) {
                                ForEach(group.readings, id: \.label) { item in
                                    VStack(alignment: .leading) {
                                        Text(item.label)
                                        Text("\(item.days) days · Last on file \(item.last ?? "—")")
                                            .foregroundStyle(StrandPalette.textSecondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                        if let end = coverage.end, let received = coverage.strapStepsReceived {
                            PFStrapStepCheck(day: end, received: received).id(end)
                        }
                    }
                    .font(StrandFont.caption)
                    .padding(.vertical, 8)
                }
                .accessibilityIdentifier("pf-device-coverage")
            }

            // Performance measures stay separate from the recommendation.
            if let sp = doc.sportPulse, sp.available {
                PFCard("Sport performance pulse", icon: "figure.run") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            if let d = sp.durabilityScore {
                                cockpitTile("Durability", value: "\(Int(d.rounded()))", sub: sp.durabilityTier, color: PFColor.positive)
                            }
                            if let cs = sp.criticalSpeed, cs != "—" {
                                cockpitTile("Crit Speed", value: cs, sub: sp.speedAt140Kmh != nil ? String(format: "%.1f @140", sp.speedAt140Kmh!) : nil, color: PFColor.sky)
                            }
                            if let h60 = sp.hrr60Bpm {
                                cockpitTile("HRR-60", value: "\(Int(h60.rounded()))", sub: sp.hrr120Bpm != nil ? "120s: \(Int(sp.hrr120Bpm!.rounded()))" : "bpm", color: PFColor.positive)
                            }
                        }
                        if let lf = sp.loadFocusSummary {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("PaceForge estimate · 28 days")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Text(lf)
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                            }
                        }
                        if let ml = sp.topMuscleLoad {
                            HStack {
                                Text("Local muscle load")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text(ml)
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(PFColor.warning)
                            }
                        }
                        if let rf = sp.raceFocus, rf.active {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("\(rf.raceName ?? "Race") · \(rf.daysOut ?? 0)d out (Goal \(rf.goalTime ?? "—"))")
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(PFColor.warning)
                                if !rf.topLeaks.isEmpty {
                                    Text("Compromised leaks: \(rf.topLeaks.joined(separator: " · "))")
                                        .font(StrandFont.caption)
                                        .foregroundStyle(StrandPalette.textPrimary)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(PFColor.warning.opacity(0.12)))
                        }
                    }
                }
                .accessibilityIdentifier("pf-today-sport-pulse")
            }

            // Journal associations are observational.
            if let tp = doc.tonightPlan, tp.headline != nil || !tp.levers.isEmpty || doc.daytimeStatus?.available == true {
                PFCard("Tonight and journal patterns", icon: "moon.stars.fill") {
                    VStack(alignment: .leading, spacing: 6) {
                        if let hl = tp.headline {
                            Text(hl)
                                .font(StrandFont.subhead.weight(.semibold))
                                .foregroundStyle(StrandPalette.textPrimary)
                        }
                        ForEach(tp.levers) { lv in
                            HStack {
                                Text(lv.action + (lv.evidence.map { " · " + $0 } ?? ""))
                                    .font(StrandFont.caption.weight(.medium))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                Text("\(lv.impact ?? "")")
                                    .font(StrandFont.caption.weight(.bold))
                                    .foregroundStyle(PFColor.critical)
                            }
                        }
                        if let ds = doc.daytimeStatus, ds.available, let restored = ds.restoredMin, let score = ds.resilienceScore {
                            Divider().overlay(StrandPalette.hairline)
                            HStack {
                                Text("Daytime restorative · 14d resilience")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                Spacer()
                                Text("\(restored)m · \(Int(score.rounded()))/100")
                                    .font(StrandFont.caption.weight(.semibold))
                                    .foregroundStyle(PFColor.positive)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("pf-today-tonight-plan")
            }
        }
        .hiddenWhenPrivate(.scores, name: String(localized: "Performance evidence"))
    }

    private func cockpitTile(_ title: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary).lineLimit(1)
            Text(value).font(StrandFont.subhead.weight(.bold)).foregroundStyle(color).lineLimit(1)
            if let sub, !sub.isEmpty {
                Text(sub).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.3)))
    }
}

// MARK: - 15. Plan → Reports: Complete 4-Pillar WHOOP Weekly & Monthly Assessments

struct PFPeriodAssessmentsCard: View {
    @ObservedObject private var store = PFPeriodAssessmentStore.shared
    @State private var mode: String = "weekly"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(width: 0, height: 0).task {
                await store.refresh()
            }
            HStack {
                periodChip("Weekly", key: "weekly")
                periodChip("Last 30 days", key: "monthly")
            }
            if store.failed {
                Button("Some reports could not refresh · Retry") { Task { await store.refresh() } }
                    .font(StrandFont.subhead)
            }
            let active = mode == "monthly" ? store.monthly : store.weekly
            if let doc = active {
                PFCard(doc.periodLabel ?? "Training review", icon: "chart.bar.doc.horizontal.fill") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(doc.pillar3?.coverage ?? "Recovery coverage unavailable")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                        if let p1 = doc.pillar1 {
                            HStack(spacing: 8) {
                                pTile("Sessions", value: "\(p1.sessionsCount ?? 0)", sub: String(format: "%.1fh", p1.totalHours ?? 0), color: PFColor.positive)
                                pTile("Avg Mech", value: p1.avgMechanicalLoad != nil ? "\(Int(p1.avgMechanicalLoad!.rounded()))" : "—", sub: p1.avgEpoc != nil ? "EPOC \(Int(p1.avgEpoc!.rounded()))" : nil, color: PFColor.warning)
                                pTile("CTL / TSB", value: p1.ctl != nil ? "\(Int(p1.ctl!.rounded()))" : "—", sub: p1.tsb != nil ? String(format: "%+.1f TSB", p1.tsb!) : nil, color: PFColor.sky)
                            }
                        }
                        if let p4 = doc.pillar4, !p4.nextPeriodPriorities.isEmpty {
                            Divider().overlay(StrandPalette.hairline)
                            Text("What to review")
                                .font(StrandFont.caption.weight(.bold))
                                .foregroundStyle(StrandPalette.textSecondary)
                            ForEach(Array(p4.nextPeriodPriorities.enumerated()), id: \.offset) { _, pr in
                                Text("• \(pr)")
                                    .font(StrandFont.caption)
                                    .foregroundStyle(StrandPalette.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        if let p2 = doc.pillar2, !p2.sessions.isEmpty {
                            Divider().overlay(StrandPalette.hairline)
                            DisclosureGroup("All workouts (\(p2.sessions.count))") {
                                ForEach(p2.sessions) { s in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(s.name).font(StrandFont.caption.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary).lineLimit(1)
                                            Text("\(s.date) · \(Int((s.durationMin ?? 0).rounded()))m").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                                        }
                                        Spacer()
                                        let mech = s.mechanicalLoad != nil ? "M:\(Int(s.mechanicalLoad!.rounded()))" : ""
                                        let ep = s.epoc != nil ? " E:\(Int(s.epoc!.rounded()))" : ""
                                        let h60 = s.hrr60Bpm != nil ? " HRR:\(Int(s.hrr60Bpm!.rounded()))" : ""
                                        Text((mech + ep + h60).trimmingCharacters(in: .whitespaces))
                                            .font(StrandFont.caption.weight(.bold))
                                            .foregroundStyle(PFColor.sky)
                                    }
                                }
                            }
                            .font(StrandFont.subhead)
                        }
                    }
                }
                .accessibilityIdentifier("pf-period-assessments-card")
            }
        }
    }

    private func periodChip(_ title: String, key: String) -> some View {
        let on = mode == key
        return Button { mode = key } label: {
            Text(title)
                .font(StrandFont.caption.weight(.bold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(on ? PFColor.positive : StrandPalette.hairline.opacity(0.45)))
                .foregroundStyle(on ? Color.black : StrandPalette.textPrimary)
        }
        .buttonStyle(.plain)
    }

    private func pTile(_ title: String, value: String, sub: String?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary).lineLimit(1)
            Text(value).font(StrandFont.subhead.weight(.bold)).foregroundStyle(color).lineLimit(1)
            if let sub, !sub.isEmpty {
                Text(sub).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(StrandPalette.hairline.opacity(0.3)))
    }
}

#endif
