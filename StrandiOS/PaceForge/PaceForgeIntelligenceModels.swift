#if os(iOS)
import Foundation
import Combine

// MARK: - Canonical v2.0 Contract Models (docs/CLIENT-CONTRACT.md)

struct PFDynamicJournalDoc: Decodable, Equatable {
    let version: Int?
    let asOf: String?
    let mode: String?
    let dateContext: DateContext?
    let proactiveBanner: ProactiveBanner?
    let whoopHabits: [WhoopHabit]
    let impactDashboard: ImpactDashboard?
    let habitCatalog: [CatalogHabit]
    let prompts: [PromptItem]
    let dailySynthesis: Synthesis?
    let insights: InsightsBlock?
    let retiredHabits: [RetiredHabit]

    enum CodingKeys: String, CodingKey {
        case version
        case asOf = "as_of"
        case mode
        case dateContext = "date_context"
        case proactiveBanner = "proactive_banner"
        case whoopHabits = "whoop_habits"
        case impactDashboard = "impact_dashboard"
        case habitCatalog = "habit_catalog"
        case prompts
        case dailySynthesis = "daily_synthesis"
        case insights
        case retiredHabits = "retired_habits"
    }

    struct DateContext: Decodable, Equatable {
        let habitDate: String?
        let habitDateLabel: String?
        let habitWeekday: String?
        let recoveryDate: String?
        let recoveryDateLabel: String?
        let subtitle: String?

        enum CodingKeys: String, CodingKey {
            case subtitle
            case habitDate = "habit_date"
            case habitDateLabel = "habit_date_label"
            case habitWeekday = "habit_weekday"
            case recoveryDate = "recovery_date"
            case recoveryDateLabel = "recovery_date_label"
        }
    }

    struct ProactiveBanner: Decodable, Equatable {
        let show: Bool
        let unloggedCount: Int?
        let totalCount: Int?
        let habitDate: String?
        let title: String?
        let subtitle: String?
        let cta: String?

        enum CodingKeys: String, CodingKey {
            case show, title, subtitle, cta
            case unloggedCount = "unlogged_count"
            case totalCount = "total_count"
            case habitDate = "habit_date"
        }
    }

    struct WhoopHabit: Decodable, Identifiable, Equatable {
        let id: String
        let key: String
        let label: String
        let question: String
        let category: String?
        let answer: String?
        let nYes: Int
        let nNo: Int
        let unlocked: Bool
        let progressPct: Int
        let recoveryDiff: Double?
        let hrvDiff: Double?
        let sleepDiff: Double?
        let statusBadge: String?

        enum CodingKeys: String, CodingKey {
            case id, key, label, question, category, answer, unlocked
            case nYes = "n_yes"
            case nNo = "n_no"
            case progressPct = "progress_pct"
            case recoveryDiff = "recovery_diff"
            case hrvDiff = "hrv_diff"
            case sleepDiff = "sleep_diff"
            case statusBadge = "status_badge"
        }
    }

    struct ImpactItem: Decodable, Identifiable, Equatable {
        var id: String { key }
        let key: String
        let label: String
        let category: String?
        let nYes: Int
        let nNo: Int
        let recoveryDiff: Double?
        let hrvDiff: Double?
        let sleepDiff: Double?
        let direction: String?
        let summary: String?

        enum CodingKeys: String, CodingKey {
            case key, label, category, direction, summary
            case nYes = "n_yes"
            case nNo = "n_no"
            case recoveryDiff = "recovery_diff"
            case hrvDiff = "hrv_diff"
            case sleepDiff = "sleep_diff"
        }
    }

    struct UnlockingItem: Decodable, Identifiable, Equatable {
        var id: String { key }
        let key: String
        let label: String
        let category: String?
        let nYes: Int
        let nNo: Int
        let progressPct: Int
        let statusText: String?

        enum CodingKeys: String, CodingKey {
            case key, label, category
            case nYes = "n_yes"
            case nNo = "n_no"
            case progressPct = "progress_pct"
            case statusText = "status_text"
        }
    }

    struct ImpactDashboard: Decodable, Equatable {
        let minEach: Int?
        let unlocked: [ImpactItem]
        let unlocking: [UnlockingItem]

        enum CodingKeys: String, CodingKey {
            case minEach = "min_each"
            case unlocked, unlocking
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            minEach = try? c.decodeIfPresent(Int.self, forKey: .minEach)
            unlocked = (try? c.decode([ImpactItem].self, forKey: .unlocked)) ?? []
            unlocking = (try? c.decode([UnlockingItem].self, forKey: .unlocking)) ?? []
        }
    }

    struct CatalogHabit: Decodable, Identifiable, Equatable {
        var id: String { key }
        let key: String
        let label: String
        let category: String?
        let active: Bool
    }

    struct PromptItem: Decodable, Identifiable, Equatable {
        let id: String
        let signal: String?
        let title: String?
        let prompt: String?
        let whyAsked: String?
        let kind: String?
        let options: [String]
        let answer: String?

        enum CodingKeys: String, CodingKey {
            case id, signal, title, prompt, kind, options, answer
            case whyAsked = "why_asked"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            signal = try c.decodeIfPresent(String.self, forKey: .signal)
            title = try c.decodeIfPresent(String.self, forKey: .title)
            prompt = try c.decodeIfPresent(String.self, forKey: .prompt)
            whyAsked = try c.decodeIfPresent(String.self, forKey: .whyAsked)
            kind = try c.decodeIfPresent(String.self, forKey: .kind)
            options = (try? c.decode([String].self, forKey: .options)) ?? []
            answer = try c.decodeIfPresent(String.self, forKey: .answer)
        }
    }

    struct Synthesis: Decodable, Equatable {
        let ready: Bool
        let headline: String?
        let text: String?
    }

    struct InsightRow: Decodable, Identifiable, Equatable {
        var id: String { "\(label ?? behaviour ?? "")-\(device ?? "")-\(measure ?? "")" }
        let label: String?
        let behaviour: String?
        let device: String?
        let measure: String?
        let pct: Double?
        let diff: Double?
        let note: String?
        let detail: String?
        let badge: String?
    }

    struct InsightsBlock: Decodable, Equatable {
        let confirmed: [InsightRow]
        let earlySignals: [InsightRow]

        enum CodingKeys: String, CodingKey {
            case confirmed
            case earlySignals = "early_signals"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            confirmed = (try? c.decode([InsightRow].self, forKey: .confirmed)) ?? []
            earlySignals = (try? c.decode([InsightRow].self, forKey: .earlySignals)) ?? []
        }
    }

    struct RetiredHabit: Decodable, Identifiable, Equatable {
        var id: String { label ?? rawId ?? UUID().uuidString }
        let rawId: String?
        let label: String?
        let reason: String?
        let yes: Int?
        let no: Int?

        enum CodingKeys: String, CodingKey {
            case rawId = "id"
            case label, reason, yes, no
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version)
        asOf = try c.decodeIfPresent(String.self, forKey: .asOf)
        mode = try c.decodeIfPresent(String.self, forKey: .mode)
        dateContext = try? c.decodeIfPresent(DateContext.self, forKey: .dateContext)
        proactiveBanner = try? c.decodeIfPresent(ProactiveBanner.self, forKey: .proactiveBanner)
        whoopHabits = (try? c.decode([WhoopHabit].self, forKey: .whoopHabits)) ?? []
        impactDashboard = try? c.decodeIfPresent(ImpactDashboard.self, forKey: .impactDashboard)
        habitCatalog = (try? c.decode([CatalogHabit].self, forKey: .habitCatalog)) ?? []
        prompts = (try? c.decode([PromptItem].self, forKey: .prompts)) ?? []
        dailySynthesis = try c.decodeIfPresent(Synthesis.self, forKey: .dailySynthesis)
        insights = try c.decodeIfPresent(InsightsBlock.self, forKey: .insights)
        retiredHabits = (try? c.decode([RetiredHabit].self, forKey: .retiredHabits)) ?? []
    }
}

struct PFIntelligenceDoc: Decodable, Equatable {
    let version: Int?
    let asOf: String?
    let bilateralFatigue: BilateralFatigue?
    let conflicts: [ConflictItem]
    let healthspan: Healthspan?
    let symptomRadar: SymptomRadar?
    let hyroxPacing: HyroxPacing?
    let prHub: PRHub?
    let cyclingZones: CyclingZones?
    let whoopAutonomic: WhoopAutonomic?
    let loadFocus: LoadFocus?
    let raceWeekCalmMode: RaceWeekCalmMode?
    let frontier: FrontierIntel?
    let proSport: ProSportIntel?

    enum CodingKeys: String, CodingKey {
        case version
        case asOf = "as_of"
        case bilateralFatigue = "bilateral_fatigue"
        case conflicts
        case healthspan
        case symptomRadar = "symptom_radar"
        case hyroxPacing = "hyrox_pacing"
        case prHub = "pr_hub"
        case cyclingZones = "cycling_zones"
        case whoopAutonomic = "whoop_autonomic"
        case loadFocus = "load_focus"
        case raceWeekCalmMode = "race_week_calm_mode"
        case frontier
        case proSport = "pro_sport"
    }

    struct SystemicItem: Decodable, Identifiable, Equatable {
        var id: String { source }
        let source: String
        let value: String
        let label: String?
    }

    struct FatiguedMuscle: Decodable, Identifiable, Equatable {
        let id: String
        let label: String
        let fatiguePct: Double

        enum CodingKeys: String, CodingKey {
            case id, label
            case fatiguePct = "fatigue_pct"
        }
    }

    struct LocalFatigue: Decodable, Equatable {
        let lowerBodyRecoveryPct: Double?
        let upperBodyRecoveryPct: Double?
        let mostFatigued: [FatiguedMuscle]

        enum CodingKeys: String, CodingKey {
            case lowerBodyRecoveryPct = "lower_body_recovery_pct"
            case upperBodyRecoveryPct = "upper_body_recovery_pct"
            case mostFatigued = "most_fatigued"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            lowerBodyRecoveryPct = try c.decodeIfPresent(Double.self, forKey: .lowerBodyRecoveryPct)
            upperBodyRecoveryPct = try c.decodeIfPresent(Double.self, forKey: .upperBodyRecoveryPct)
            mostFatigued = (try? c.decode([FatiguedMuscle].self, forKey: .mostFatigued)) ?? []
        }
    }

    struct BilateralFatigue: Decodable, Equatable {
        let systemic: [SystemicItem]
        let local: LocalFatigue?
    }

    struct ConflictItem: Decodable, Identifiable, Equatable {
        var id: String { "\(date ?? "")-\(session ?? "")" }
        let date: String?
        let session: String?
        let severity: String?
        let muscles: [String]
        let message: String?
        let suggestion: String?

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            date = try c.decodeIfPresent(String.self, forKey: .date)
            session = try c.decodeIfPresent(String.self, forKey: .session)
            severity = try c.decodeIfPresent(String.self, forKey: .severity)
            muscles = (try? c.decode([String].self, forKey: .muscles)) ?? []
            message = try c.decodeIfPresent(String.self, forKey: .message)
            suggestion = try c.decodeIfPresent(String.self, forKey: .suggestion)
        }

        enum CodingKeys: String, CodingKey {
            case date, session, severity, muscles, message, suggestion
        }
    }

    struct HealthspanLever: Decodable, Identifiable, Equatable {
        var id: String { label }
        let label: String
        let value: String
        let impactYears: Double
        let status: String?

        enum CodingKeys: String, CodingKey {
            case label, value, status
            case impactYears = "impact_years"
        }
    }

    struct Healthspan: Decodable, Equatable {
        let available: Bool
        let chronologicalAge: Double?
        let bioAge: Double?
        let deltaYears: Double?
        let paceOfAging: Double?
        let levers: [HealthspanLever]
        let note: String?

        enum CodingKeys: String, CodingKey {
            case available, levers, note
            case chronologicalAge = "chronological_age"
            case bioAge = "bio_age"
            case deltaYears = "delta_years"
            case paceOfAging = "pace_of_aging"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            available = (try? c.decode(Bool.self, forKey: .available)) ?? false
            chronologicalAge = try c.decodeIfPresent(Double.self, forKey: .chronologicalAge)
            bioAge = try c.decodeIfPresent(Double.self, forKey: .bioAge)
            deltaYears = try c.decodeIfPresent(Double.self, forKey: .deltaYears)
            paceOfAging = try c.decodeIfPresent(Double.self, forKey: .paceOfAging)
            levers = (try? c.decode([HealthspanLever].self, forKey: .levers)) ?? []
            note = try c.decodeIfPresent(String.self, forKey: .note)
        }
    }

    struct SymptomRadar: Decodable, Equatable {
        let available: Bool
        let status: String?
        let inRangeCount: Int?
        let totalCount: Int?
        let headline: String?

        enum CodingKeys: String, CodingKey {
            case available, status, headline
            case inRangeCount = "in_range_count"
            case totalCount = "total_count"
        }
    }

    struct SplitPair: Decodable, Identifiable, Equatable {
        var id: String { label }
        let label: String
        let pastSec: Int?
        let targetSec: Int?

        enum CodingKeys: String, CodingKey {
            case label
            case pastSec = "past_sec"
            case targetSec = "target_sec"
        }
    }

    struct AdrenalineGuard: Decodable, Equatable {
        let run1CapSec: Int?
        let run1HrCapBpm: Int?
        let advice: String?

        enum CodingKeys: String, CodingKey {
            case run1CapSec = "run1_cap_sec"
            case run1HrCapBpm = "run1_hr_cap_bpm"
            case advice
        }
    }

    struct HyroxPacing: Decodable, Equatable {
        let available: Bool
        let division: String?
        let weights: [String: String]
        let goalTimeStr: String?
        let pastTotalSec: Int?
        let deltaNeededSec: Int?
        let roxzonePastSec: Int?
        let roxzoneTargetSec: Int?
        let runSplits: [SplitPair]
        let stationSplits: [SplitPair]
        let adrenalineGuard: AdrenalineGuard?

        enum CodingKeys: String, CodingKey {
            case available, division, weights
            case goalTimeStr = "goal_time_str"
            case pastTotalSec = "past_total_sec"
            case deltaNeededSec = "delta_needed_sec"
            case roxzonePastSec = "roxzone_past_sec"
            case roxzoneTargetSec = "roxzone_target_sec"
            case runSplits = "run_splits"
            case stationSplits = "station_splits"
            case adrenalineGuard = "adrenaline_guard"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            available = (try? c.decode(Bool.self, forKey: .available)) ?? false
            division = try c.decodeIfPresent(String.self, forKey: .division)
            weights = (try? c.decode([String: String].self, forKey: .weights)) ?? [:]
            goalTimeStr = try c.decodeIfPresent(String.self, forKey: .goalTimeStr)
            pastTotalSec = try c.decodeIfPresent(Int.self, forKey: .pastTotalSec)
            deltaNeededSec = try c.decodeIfPresent(Int.self, forKey: .deltaNeededSec)
            roxzonePastSec = try c.decodeIfPresent(Int.self, forKey: .roxzonePastSec)
            roxzoneTargetSec = try c.decodeIfPresent(Int.self, forKey: .roxzoneTargetSec)
            runSplits = (try? c.decode([SplitPair].self, forKey: .runSplits)) ?? []
            stationSplits = (try? c.decode([SplitPair].self, forKey: .stationSplits)) ?? []
            adrenalineGuard = try? c.decodeIfPresent(AdrenalineGuard.self, forKey: .adrenalineGuard)
        }
    }

    struct RunBest: Decodable, Identifiable, Equatable {
        var id: String { label }
        let label: String
        let paceSPerKm: Double

        enum CodingKeys: String, CodingKey {
            case label
            case paceSPerKm = "pace_s_per_km"
        }
    }

    struct PRBenchmarks: Decodable, Equatable {
        let wallBallsMax: Int?
        let row500mSec: Int?
        let ski500mSec: Int?
        let bikeFtpW: Int?

        enum CodingKeys: String, CodingKey {
            case wallBallsMax = "wall_balls_max"
            case row500mSec = "row_500m_sec"
            case ski500mSec = "ski_500m_sec"
            case bikeFtpW = "bike_ftp_w"
        }
    }

    struct PRHub: Decodable, Equatable {
        let available: Bool
        let streakWeeks: Int?
        let totalActivities: Int?
        let runBests90d: [RunBest]
        let hmPrognosisSec: Int?
        let benchmarks: PRBenchmarks?

        enum CodingKeys: String, CodingKey {
            case available, benchmarks
            case streakWeeks = "streak_weeks"
            case totalActivities = "total_activities"
            case runBests90d = "run_bests_90d"
            case hmPrognosisSec = "hm_prognosis_sec"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            available = (try? c.decode(Bool.self, forKey: .available)) ?? false
            streakWeeks = try c.decodeIfPresent(Int.self, forKey: .streakWeeks)
            totalActivities = try c.decodeIfPresent(Int.self, forKey: .totalActivities)
            runBests90d = (try? c.decode([RunBest].self, forKey: .runBests90d)) ?? []
            hmPrognosisSec = try c.decodeIfPresent(Int.self, forKey: .hmPrognosisSec)
            benchmarks = try c.decodeIfPresent(PRBenchmarks.self, forKey: .benchmarks)
        }
    }

    struct CyclingZone: Decodable, Identifiable, Equatable {
        var id: String { zone }
        let zone: String
        let name: String
        let pct: String
        let lo: Int
        let hi: Int?
    }

    struct CyclingZones: Decodable, Equatable {
        let available: Bool
        let ftpW: Int?
        let zones: [CyclingZone]

        enum CodingKeys: String, CodingKey {
            case available, zones
            case ftpW = "ftp_w"
        }
    }

    struct WhoopAutonomic: Decodable, Equatable {
        struct Overnight: Decodable, Equatable {
            let available: Bool
            let rrBeatsCount: Int?
            let nadirBpm: Double?
            let nadirUtc: String?
            let nadirSleepPct: Double?
            let hammockPattern: String?
            let avgHrvRmssd: Double?
            let peak5mHrvRmssd: Double?
            let avgSdnn: Double?
            let sdnnToRmssdRatio: Double?
            let disturbances: Int?

            enum CodingKeys: String, CodingKey {
                case available, disturbances
                case rrBeatsCount = "rr_beats_count"
                case nadirBpm = "nadir_bpm"
                case nadirUtc = "nadir_utc"
                case nadirSleepPct = "nadir_sleep_pct"
                case hammockPattern = "hammock_pattern"
                case avgHrvRmssd = "avg_hrv_rmssd"
                case peak5mHrvRmssd = "peak_5m_hrv_rmssd"
                case avgSdnn = "avg_sdnn"
                case sdnnToRmssdRatio = "sdnn_to_rmssd_ratio"
            }
        }
        struct RecoveryTail: Decodable, Equatable {
            let available: Bool
            let activityName: String?
            let settledHours: Double?
            let hrAt1hBpm: Double?
            let hrAt2hBpm: Double?

            enum CodingKeys: String, CodingKey {
                case available
                case activityName = "activity_name"
                case settledHours = "settled_hours"
                case hrAt1hBpm = "hr_at_1h_bpm"
                case hrAt2hBpm = "hr_at_2h_bpm"
            }
        }
        struct Perfusion: Decodable, Equatable {
            let available: Bool
            let latestRedIrRatio: Double?
            let deltaPct: Double?

            enum CodingKeys: String, CodingKey {
                case available
                case latestRedIrRatio = "latest_red_ir_ratio"
                case deltaPct = "delta_pct"
            }
        }
        let available: Bool
        let overnight: Overnight?
        let recoveryTail: RecoveryTail?
        let perfusionIndex: Perfusion?

        enum CodingKeys: String, CodingKey {
            case available, overnight
            case recoveryTail = "recovery_tail"
            case perfusionIndex = "perfusion_index"
        }
    }

    struct LoadFocus: Decodable, Equatable {
        let available: Bool
        let sessionsCounted: Int?
        let lowAerobicPct: Double?
        let highAerobicPct: Double?
        let anaerobicPct: Double?
        let verdict: String?

        enum CodingKeys: String, CodingKey {
            case available, verdict
            case sessionsCounted = "sessions_counted"
            case lowAerobicPct = "low_aerobic_pct"
            case highAerobicPct = "high_aerobic_pct"
            case anaerobicPct = "anaerobic_pct"
        }
    }

    struct RaceWeekCalmMode: Decodable, Equatable {
        let active: Bool
        let raceName: String?
        let daysOut: Int?
        let note: String?

        enum CodingKeys: String, CodingKey {
            case active, note
            case raceName = "race_name"
            case daysOut = "days_out"
        }
    }

    struct FrontierIntel: Decodable, Equatable {
        struct HRVStability: Decodable, Equatable {
            let available: Bool
            let hrvCv7dPct: Double?
            let hrvCvBand: String?
            let hrvZ: Double?
            let rhrZ: Double?
            let quadrant: String?
            let quadrantLabel: String?
            let quadrantAdvice: String?
            let rhrSlope7dVs30dBpm: Double?

            enum CodingKeys: String, CodingKey {
                case available, quadrant
                case hrvCv7dPct = "hrv_cv_7d_pct"
                case hrvCvBand = "hrv_cv_band"
                case hrvZ = "hrv_z"
                case rhrZ = "rhr_z"
                case quadrantLabel = "quadrant_label"
                case quadrantAdvice = "quadrant_advice"
                case rhrSlope7dVs30dBpm = "rhr_slope_7d_vs_30d_bpm"
            }
        }

        struct SRICircadian: Decodable, Equatable {
            let available: Bool
            let sriScore: Double?
            let sriBand: String?
            let socialJetlagMin: Int?
            let circadianPeakWindow: String?

            enum CodingKeys: String, CodingKey {
                case available
                case sriScore = "sri_score"
                case sriBand = "sri_band"
                case socialJetlagMin = "social_jetlag_min"
                case circadianPeakWindow = "circadian_peak_window"
            }
        }

        struct CDCArousals: Decodable, Equatable {
            let available: Bool
            let cdcMs: Double?
            let cdcBand: String?
            let microArousals: Int?
            let microArousalsPerHr: Double?
            let fragmentationBand: String?

            enum CodingKeys: String, CodingKey {
                case available
                case cdcMs = "cdc_ms"
                case cdcBand = "cdc_band"
                case microArousals = "micro_arousals"
                case microArousalsPerHr = "micro_arousals_per_hr"
                case fragmentationBand = "fragmentation_band"
            }
        }

        struct DaytimeResilience: Decodable, Equatable {
            let available: Bool
            let restoredMin: Int?
            let engagedMin: Int?
            let stressedMin: Int?
            let trainingMin: Int?
            let resilienceScore: Double?
            let resilienceTier: String?

            enum CodingKeys: String, CodingKey {
                case available
                case restoredMin = "restored_min"
                case engagedMin = "engaged_min"
                case stressedMin = "stressed_min"
                case trainingMin = "training_min"
                case resilienceScore = "resilience_score"
                case resilienceTier = "resilience_tier"
            }
        }

        struct HumeSymmetry: Decodable, Equatable {
            let available: Bool
            let asOf: String?
            let leftLegMuscleKg: Double?
            let rightLegMuscleKg: Double?
            let legSymmetryPct: Double?
            let leftArmMuscleKg: Double?
            let rightArmMuscleKg: Double?
            let armSymmetryPct: Double?
            let powerWPerKgLegMuscle: Double?

            enum CodingKeys: String, CodingKey {
                case available
                case asOf = "as_of"
                case leftLegMuscleKg = "left_leg_muscle_kg"
                case rightLegMuscleKg = "right_leg_muscle_kg"
                case legSymmetryPct = "leg_symmetry_pct"
                case leftArmMuscleKg = "left_arm_muscle_kg"
                case rightArmMuscleKg = "right_arm_muscle_kg"
                case armSymmetryPct = "arm_symmetry_pct"
                case powerWPerKgLegMuscle = "power_w_per_kg_leg_muscle"
            }
        }

        struct SessionCostRow: Decodable, Equatable {
            let n: Int?
            let recoveryDelta: Double?
            let hrvZDelta: Double?

            enum CodingKeys: String, CodingKey {
                case n
                case recoveryDelta = "recovery_delta"
                case hrvZDelta = "hrv_z_delta"
            }
        }

        struct EveningReport: Decodable, Equatable {
            let available: Bool
            let targetSleepHours: Double?
            let sleepDebtHours: Double?
            let recoveryTailHours: Double?
            let headline: String?
            let sessionCostHyrox: SessionCostRow?
            let sessionCostRun: SessionCostRow?

            enum CodingKeys: String, CodingKey {
                case available, headline
                case targetSleepHours = "target_sleep_hours"
                case sleepDebtHours = "sleep_debt_hours"
                case recoveryTailHours = "recovery_tail_hours"
                case sessionCostHyrox = "session_cost_hyrox"
                case sessionCostRun = "session_cost_run"
            }
        }

        struct PerformanceAnchors: Decodable, Equatable {
            let criticalSpeedPaceS: Double?
            let dPrimeM: Double?
            let speedAt140bpmKmh: Double?
            let hybridRunIndex: Double?
            let hybridStrengthIndex: Double?

            enum CodingKeys: String, CodingKey {
                case criticalSpeedPaceS = "critical_speed_pace_s"
                case dPrimeM = "d_prime_m"
                case speedAt140bpmKmh = "speed_at_140bpm_kmh"
                case hybridRunIndex = "hybrid_run_index"
                case hybridStrengthIndex = "hybrid_strength_index"
            }
        }

        let available: Bool
        let hrvStability: HRVStability?
        let sriCircadian: SRICircadian?
        let cdcArousals: CDCArousals?
        let daytimeResilience: DaytimeResilience?
        let humeSymmetry: HumeSymmetry?
        let eveningReport: EveningReport?
        let performanceAnchors: PerformanceAnchors?

        enum CodingKeys: String, CodingKey {
            case available
            case hrvStability = "hrv_stability"
            case sriCircadian = "sri_circadian"
            case cdcArousals = "cdc_arousals"
            case daytimeResilience = "daytime_resilience"
            case humeSymmetry = "hume_symmetry"
            case eveningReport = "evening_report"
            case performanceAnchors = "performance_anchors"
        }
    }

    struct ProSportIntel: Decodable, Equatable {
        struct Durability: Decodable, Equatable {
            let available: Bool
            let durabilityScore: Double?
            let tier: String?
            let avgEfFadePct: Double?
            let avgStrideFadePct: Double?
            let sessionsAnalysed: Int?

            enum CodingKeys: String, CodingKey {
                case available, tier
                case durabilityScore = "durability_score"
                case avgEfFadePct = "avg_ef_fade_pct"
                case avgStrideFadePct = "avg_stride_fade_pct"
                case sessionsAnalysed = "sessions_analysed"
            }
        }

        struct WPrime: Decodable, Equatable {
            let available: Bool
            let date: String?
            let name: String?
            let minTankPct: Double?
            let peakSpeedKmh: Double?

            enum CodingKeys: String, CodingKey {
                case available, date, name
                case minTankPct = "min_tank_pct"
                case peakSpeedKmh = "peak_speed_kmh"
            }
        }

        struct StationPenalty: Decodable, Identifiable, Equatable {
            var id: String { station }
            let station: String
            let avgPenaltyS: Double
            let avgRunS: Double?
            let races: Int?

            enum CodingKeys: String, CodingKey {
                case station, races
                case avgPenaltyS = "avg_penalty_s"
                case avgRunS = "avg_run_s"
            }
        }

        struct HyroxCompromised: Decodable, Equatable {
            let available: Bool
            let racesAnalysed: Int?
            let hardestStation: String?
            let hardestPenaltyS: Double?
            let penalties: [StationPenalty]

            enum CodingKeys: String, CodingKey {
                case available, penalties
                case racesAnalysed = "races_analysed"
                case hardestStation = "hardest_station"
                case hardestPenaltyS = "hardest_penalty_s"
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                available = (try? c.decode(Bool.self, forKey: .available)) ?? false
                racesAnalysed = try? c.decodeIfPresent(Int.self, forKey: .racesAnalysed)
                hardestStation = try? c.decodeIfPresent(String.self, forKey: .hardestStation)
                hardestPenaltyS = try? c.decodeIfPresent(Double.self, forKey: .hardestPenaltyS)
                penalties = (try? c.decode([StationPenalty].self, forKey: .penalties)) ?? []
            }
        }

        struct HRRSummary: Decodable, Equatable {
            let available: Bool
            let medianHrr60Bpm: Double?
            let medianHrr120Bpm: Double?
            let sessionsCounted: Int?
            let tier: String?

            enum CodingKeys: String, CodingKey {
                case available, tier
                case medianHrr60Bpm = "median_hrr60_bpm"
                case medianHrr120Bpm = "median_hrr120_bpm"
                case sessionsCounted = "sessions_counted"
            }
        }

        struct SymmetryDrift: Decodable, Equatable {
            let available: Bool
            let avgGctDriftMs: Double?
            let avgStrideDriftMm: Double?
            let humeLegSymmetryPct: Double?
            let status: String?

            enum CodingKeys: String, CodingKey {
                case available, status
                case avgGctDriftMs = "avg_gct_drift_ms"
                case avgStrideDriftMm = "avg_stride_drift_mm"
                case humeLegSymmetryPct = "hume_leg_symmetry_pct"
            }
        }

        struct HeatEF: Decodable, Equatable {
            let available: Bool
            let avgTempC: Double?
            let avgRawEf: Double?
            let avgHeatAdjEf: Double?

            enum CodingKeys: String, CodingKey {
                case available
                case avgTempC = "avg_temp_c"
                case avgRawEf = "avg_raw_ef"
                case avgHeatAdjEf = "avg_heat_adj_ef"
            }
        }

        struct SurfaceRow: Decodable, Identifiable, Equatable {
            var id: String { label }
            let label: String
            let runs: Int
            let avgEf: Double?
            let avgCadence: Double?
            let avgStrideCm: Double?
            let avgPowerW: Double?

            enum CodingKeys: String, CodingKey {
                case label, runs
                case avgEf = "avg_ef"
                case avgCadence = "avg_cadence"
                case avgStrideCm = "avg_stride_cm"
                case avgPowerW = "avg_power_w"
            }
        }

        struct ShoeSurfaceMatrix: Decodable, Equatable {
            let available: Bool
            let surfaces: [SurfaceRow]

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                available = (try? c.decode(Bool.self, forKey: .available)) ?? false
                surfaces = (try? c.decode([SurfaceRow].self, forKey: .surfaces)) ?? []
            }

            enum CodingKeys: String, CodingKey {
                case available, surfaces
            }
        }

        let available: Bool
        let durability: Durability?
        let wPrime: WPrime?
        let hyroxCompromised: HyroxCompromised?
        let hrr: HRRSummary?
        let symmetryDrift: SymmetryDrift?
        let heatEf: HeatEF?
        let shoeSurfaceMatrix: ShoeSurfaceMatrix?

        enum CodingKeys: String, CodingKey {
            case available, durability, hrr
            case wPrime = "w_prime"
            case hyroxCompromised = "hyrox_compromised"
            case symmetryDrift = "symmetry_drift"
            case heatEf = "heat_ef"
            case shoeSurfaceMatrix = "shoe_surface_matrix"
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version)
        asOf = try c.decodeIfPresent(String.self, forKey: .asOf)
        bilateralFatigue = try c.decodeIfPresent(BilateralFatigue.self, forKey: .bilateralFatigue)
        conflicts = (try? c.decode([ConflictItem].self, forKey: .conflicts)) ?? []
        healthspan = try c.decodeIfPresent(Healthspan.self, forKey: .healthspan)
        symptomRadar = try c.decodeIfPresent(SymptomRadar.self, forKey: .symptomRadar)
        hyroxPacing = try c.decodeIfPresent(HyroxPacing.self, forKey: .hyroxPacing)
        prHub = try c.decodeIfPresent(PRHub.self, forKey: .prHub)
        cyclingZones = try c.decodeIfPresent(CyclingZones.self, forKey: .cyclingZones)
        whoopAutonomic = try? c.decodeIfPresent(WhoopAutonomic.self, forKey: .whoopAutonomic)
        loadFocus = try? c.decodeIfPresent(LoadFocus.self, forKey: .loadFocus)
        raceWeekCalmMode = try? c.decodeIfPresent(RaceWeekCalmMode.self, forKey: .raceWeekCalmMode)
        frontier = try? c.decodeIfPresent(FrontierIntel.self, forKey: .frontier)
        proSport = try? c.decodeIfPresent(ProSportIntel.self, forKey: .proSport)
    }
}

struct PFMuscleMapDoc: Decodable, Equatable {
    struct MuscleItem: Decodable, Identifiable, Equatable {
        var id: String { rawId ?? label ?? UUID().uuidString }
        let rawId: String?
        let label: String?
        let fatiguePct: Double?
        let recoveryPct: Double?
        let sets7d: Double?

        enum CodingKeys: String, CodingKey {
            case rawId = "id"
            case label
            case fatiguePct = "fatigue_pct"
            case recoveryPct = "recovery_pct"
            case sets7d = "sets_7d"
        }
    }

    let muscles: [String: MuscleItem]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        muscles = (try? c.decode([String: MuscleItem].self, forKey: .muscles)) ?? [:]
    }

    enum CodingKeys: String, CodingKey { case muscles }
}

struct PFStrengthLogDoc: Decodable, Equatable {
    struct Entry: Decodable, Identifiable, Equatable {
        let id: String
        let date: String?
        let exercise: String
        let sets: Int
        let reps: Int
        let weightKg: Double
        let rpe: Double?
        let est1rmKg: Double?

        enum CodingKeys: String, CodingKey {
            case id, date, exercise, sets, reps, rpe
            case weightKg = "weight_kg"
            case est1rmKg = "est_1rm_kg"
        }
    }

    let entries: [Entry]
    let swaps: [String: [String]]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entries = (try? c.decode([Entry].self, forKey: .entries)) ?? []
        swaps = (try? c.decode([String: [String]].self, forKey: .swaps)) ?? [:]
    }

    enum CodingKeys: String, CodingKey { case entries, swaps }
}

// MARK: - Live Stores

@MainActor
final class PFIntelligenceStore: ObservableObject {
    static let shared = PFIntelligenceStore()

    @Published var doc: PFIntelligenceDoc?
    @Published var muscleMap: PFMuscleMapDoc?
    @Published var division: String = "open"
    @Published var isLoading = false

    func refresh(division newDivision: String? = nil) async {
        if let newDivision { division = newDivision }
        isLoading = true
        defer { isLoading = false }
        async let intelRes = PFAPI.fetchDoc("api/intelligence?division=\(division)")
        async let mmapRes = PFAPI.fetchDoc("api/muscle-map")
        let (ir, mr) = await (intelRes, mmapRes)
        if let data = ir.data, let parsed = try? JSONDecoder().decode(PFIntelligenceDoc.self, from: data) {
            doc = parsed
        }
        if let data = mr.data, let parsed = try? JSONDecoder().decode(PFMuscleMapDoc.self, from: data) {
            muscleMap = parsed
        }
    }
}

@MainActor
final class PFDynamicJournalStore: ObservableObject {
    static let shared = PFDynamicJournalStore()

    @Published var doc: PFDynamicJournalDoc?
    @Published var isLoading = false
    @Published var errorMessage: String?

    func refresh() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let res = await PFAPI.fetchDoc("api/journal/dynamic")
        if let data = res.data, let parsed = try? JSONDecoder().decode(PFDynamicJournalDoc.self, from: data) {
            doc = parsed
        } else if res.failed {
            errorMessage = "Could not load dynamic journal."
        }
    }

    func saveAnswer(id: String, answer: String) async {
        let targetDate = id.hasPrefix("habit:") ? (doc?.dateContext?.habitDate ?? doc?.asOf ?? PFAPI.todayISO) : (doc?.asOf ?? PFAPI.todayISO)
        let body: [String: Any] = [
            "id": id,
            "answer": answer,
            "date": targetDate,
        ]
        do {
            _ = try await SelfHostedPushClient.paceForgePostReturningStatus("api/journal/answer", body: body)
            await refresh()
        } catch {
            errorMessage = "Could not save answer."
        }
    }

    func toggleHabit(key: String) async {
        let body: [String: Any] = ["action": "toggle", "key": key]
        do {
            _ = try await SelfHostedPushClient.paceForgePostReturningStatus("api/journal/habits", body: body)
            await refresh()
        } catch {
            errorMessage = "Could not update habits."
        }
    }

    func addCustomHabit(label: String) async {
        let clean = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let body: [String: Any] = ["action": "add_custom", "label": clean]
        do {
            _ = try await SelfHostedPushClient.paceForgePostReturningStatus("api/journal/habits", body: body)
            await refresh()
        } catch {
            errorMessage = "Could not add custom habit."
        }
    }
}

@MainActor
final class PFStrengthLogStore: ObservableObject {
    static let shared = PFStrengthLogStore()

    @Published var doc: PFStrengthLogDoc?
    @Published var isSaving = false
    @Published var statusMessage: String?

    func refresh() async {
        let res = await PFAPI.fetchDoc("api/strength/log")
        if let data = res.data, let parsed = try? JSONDecoder().decode(PFStrengthLogDoc.self, from: data) {
            doc = parsed
        }
    }

    func logSet(exercise: String, sets: Int, reps: Int, weightKg: Double, rpe: Double?) async {
        isSaving = true
        statusMessage = nil
        defer { isSaving = false }
        var body: [String: Any] = [
            "exercise": exercise,
            "sets": sets,
            "reps": reps,
            "weight_kg": weightKg,
        ]
        if let rpe { body["rpe"] = rpe }
        do {
            let (status, _) = try await SelfHostedPushClient.paceForgePostReturningStatus("api/strength/log", body: body)
            if (200..<300).contains(status) {
                statusMessage = "Logged \(exercise)."
                await refresh()
            } else {
                statusMessage = "Server returned HTTP \(status)."
            }
        } catch {
            statusMessage = "Could not save set."
        }
    }
}

// MARK: - Actionable Today Cockpit & 4-Pillar Weekly/Monthly Assessments

struct PFTodayCockpitDoc: Decodable, Equatable {
    struct GarminStrip: Decodable, Equatable {
        let readiness: String?
        let noopRecovery: String?
        let bodyBatteryPeak: Double?
        let daysToRace: Int?
        let raceName: String?

        enum CodingKeys: String, CodingKey {
            case readiness
            case noopRecovery = "noop_recovery"
            case bodyBatteryPeak = "body_battery_peak"
            case daysToRace = "days_to_race"
            case raceName = "race_name"
        }
    }

    struct MorningBrief: Decodable, Equatable {
        let sourceLabel: String?
        let verdict: String?
        let why: String?
        let circadianPeak: String?
        let quadrant: String?

        enum CodingKeys: String, CodingKey {
            case verdict, why, quadrant
            case sourceLabel = "source_label"
            case circadianPeak = "circadian_peak"
        }
    }

    struct DaytimeStatus: Decodable, Equatable {
        let available: Bool
        let restoredMin: Int?
        let stressedMin: Int?
        let resilienceScore: Double?
        let resilienceTier: String?

        enum CodingKeys: String, CodingKey {
            case available
            case restoredMin = "restored_min"
            case stressedMin = "stressed_min"
            case resilienceScore = "resilience_score"
            case resilienceTier = "resilience_tier"
        }
    }

    struct RaceFocus: Decodable, Equatable {
        let active: Bool
        let raceName: String?
        let daysOut: Int?
        let goalTime: String?
        let adrenalineCap: String?
        let topLeaks: [String]

        enum CodingKeys: String, CodingKey {
            case active
            case raceName = "race_name"
            case daysOut = "days_out"
            case goalTime = "goal_time"
            case adrenalineCap = "adrenaline_cap"
            case topLeaks = "top_leaks"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            active = (try? c.decode(Bool.self, forKey: .active)) ?? false
            raceName = try? c.decodeIfPresent(String.self, forKey: .raceName)
            daysOut = try? c.decodeIfPresent(Int.self, forKey: .daysOut)
            goalTime = try? c.decodeIfPresent(String.self, forKey: .goalTime)
            adrenalineCap = try? c.decodeIfPresent(String.self, forKey: .adrenalineCap)
            topLeaks = (try? c.decode([String].self, forKey: .topLeaks)) ?? []
        }
    }

    struct SportPulse: Decodable, Equatable {
        let available: Bool
        let loadFocusSummary: String?
        let loadFocusVerdict: String?
        let durabilityScore: Double?
        let durabilityTier: String?
        let criticalSpeed: String?
        let speedAt140Kmh: Double?
        let hrr60Bpm: Double?
        let hrr120Bpm: Double?
        let topMuscleLoad: String?
        let raceFocus: RaceFocus?

        enum CodingKeys: String, CodingKey {
            case available
            case loadFocusSummary = "load_focus_summary"
            case loadFocusVerdict = "load_focus_verdict"
            case durabilityScore = "durability_score"
            case durabilityTier = "durability_tier"
            case criticalSpeed = "critical_speed"
            case speedAt140Kmh = "speed_at_140_kmh"
            case hrr60Bpm = "hrr60_bpm"
            case hrr120Bpm = "hrr120_bpm"
            case topMuscleLoad = "top_muscle_load"
            case raceFocus = "race_focus"
        }
    }

    struct Lever: Decodable, Identifiable, Equatable {
        var id: String { action }
        let action: String
        let impact: String?
        let evidence: String?
    }

    struct TonightPlan: Decodable, Equatable {
        let headline: String?
        let targetSleepHours: Double?
        let sleepDebtHours: Double?
        let levers: [Lever]

        enum CodingKeys: String, CodingKey {
            case headline, levers
            case targetSleepHours = "target_sleep_hours"
            case sleepDebtHours = "sleep_debt_hours"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            headline = try? c.decodeIfPresent(String.self, forKey: .headline)
            targetSleepHours = try? c.decodeIfPresent(Double.self, forKey: .targetSleepHours)
            sleepDebtHours = try? c.decodeIfPresent(Double.self, forKey: .sleepDebtHours)
            levers = (try? c.decode([Lever].self, forKey: .levers)) ?? []
        }
    }

    let asOf: String?
    let garminStrip: GarminStrip?
    let morningBrief: MorningBrief?
    let daytimeStatus: DaytimeStatus?
    struct DeviceCoverage: Decodable, Equatable {
        struct Reading: Decodable, Equatable {
            let label: String
            let strap: Int
            let garmin: Int
        }
        let rows: [Reading]
        let note: String
        let end: String?
        struct Group: Decodable, Equatable {
            struct Entry: Decodable, Equatable {
                let label: String
                let days: Int
                let last: String?
            }
            let title: String
            let readings: [Entry]
        }
        let groups: [Group]?
        let strapStepsReceived: Bool?

        enum CodingKeys: String, CodingKey {
            case rows, note, end, groups
            case strapStepsReceived = "strap_steps_received"
        }
    }

    let deviceCoverage: DeviceCoverage?
    let sportPulse: SportPulse?
    let tonightPlan: TonightPlan?

    enum CodingKeys: String, CodingKey {
        case asOf = "as_of"
        case garminStrip = "garmin_strip"
        case morningBrief = "morning_brief"
        case daytimeStatus = "daytime_status"
        case deviceCoverage = "device_coverage"
        case sportPulse = "sport_pulse"
        case tonightPlan = "tonight_plan"
    }
}

struct PFPeriodAssessmentDoc: Decodable, Equatable {
    struct Scorecard: Decodable, Equatable {
        let sessionsCount: Int?
        let totalHours: Double?
        let totalDistanceKm: Double?
        let avgMechanicalLoad: Double?
        let avgEpoc: Double?
        let ctl: Double?
        let atl: Double?
        let tsb: Double?

        enum CodingKeys: String, CodingKey {
            case ctl, atl, tsb
            case sessionsCount = "sessions_count"
            case totalHours = "total_hours"
            case totalDistanceKm = "total_distance_km"
            case avgMechanicalLoad = "avg_mechanical_load"
            case avgEpoc = "avg_epoc"
        }
    }

    struct SessionItem: Decodable, Identifiable, Equatable {
        var id: String { "\(activityId)-\(date)" }
        let activityId: String
        let date: String
        let name: String
        let durationMin: Double?
        let avgHr: Double?
        let mechanicalLoad: Double?
        let epoc: Double?
        let hrr60Bpm: Double?

        enum CodingKeys: String, CodingKey {
            case date, name, epoc
            case activityId = "activity_id"
            case durationMin = "duration_min"
            case avgHr = "avg_hr"
            case mechanicalLoad = "mechanical_load"
            case hrr60Bpm = "hrr60_bpm"
        }
    }

    struct SportPerf: Decodable, Equatable {
        let sessions: [SessionItem]
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            sessions = (try? c.decode([SessionItem].self, forKey: .sessions)) ?? []
        }
        enum CodingKeys: String, CodingKey { case sessions }
    }

    struct PrioritiesBlock: Decodable, Equatable {
        let nextPeriodPriorities: [String]
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            nextPeriodPriorities = (try? c.decode([String].self, forKey: .nextPeriodPriorities)) ?? []
        }
        enum CodingKeys: String, CodingKey { case nextPeriodPriorities = "next_period_priorities" }
    }

    let kind: String?
    let periodKey: String?
    let periodLabel: String?
    struct Recovery: Decodable, Equatable {
        let coverage: String?
    }
    let pillar3: Recovery?
    let pillar1: Scorecard?
    let pillar2: SportPerf?
    let pillar4: PrioritiesBlock?

    enum CodingKeys: String, CodingKey {
        case kind
        case periodKey = "period_key"
        case periodLabel = "period_label"
        case pillar3 = "pillar_3_autonomic_sleep"
        case pillar1 = "pillar_1_scorecard"
        case pillar2 = "pillar_2_sport_performance"
        case pillar4 = "pillar_4_journal_and_priorities"
    }
}

@MainActor
final class PFTodayCockpitStore: ObservableObject {
    static let shared = PFTodayCockpitStore()
    @Published var doc: PFTodayCockpitDoc?
    @Published var unavailable = false

    func refresh() async {
        let res = await PFAPI.fetchDoc("api/today/cockpit")
        guard !Task.isCancelled else { return }
        let parsed = res.data.flatMap { try? JSONDecoder().decode(PFTodayCockpitDoc.self, from: $0) }
        doc = parsed?.asOf == PFAPI.todayISO ? parsed : nil
        unavailable = res.failed || doc == nil
    }
}

@MainActor
final class PFPeriodAssessmentStore: ObservableObject {
    static let shared = PFPeriodAssessmentStore()
    @Published var weekly: PFPeriodAssessmentDoc?
    @Published var monthly: PFPeriodAssessmentDoc?
    @Published var failed = false
    private var loading = false

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        async let wRes = PFAPI.fetchDoc("api/assessments/weekly")
        async let mRes = PFAPI.fetchDoc("api/assessments/monthly")
        let (wr, mr) = await (wRes, mRes)
        guard !Task.isCancelled else { return }
        weekly = wr.data.flatMap { try? JSONDecoder().decode(PFPeriodAssessmentDoc.self, from: $0) }
        monthly = mr.data.flatMap { try? JSONDecoder().decode(PFPeriodAssessmentDoc.self, from: $0) }
        failed = wr.failed || mr.failed || weekly == nil || monthly == nil
    }
}
#endif
