import Foundation
import WidgetKit

/// 今すぐ集中（BR-51）を始める・やめる。記録・監視・通知・ウィジェットをまとめて扱う。
@MainActor
enum NowFocusController {
    enum StartError: LocalizedError {
        /// 時間割の集中タイム中、または今すぐ集中の最中
        case notNow
        /// 次の集中タイムや日付の変わり目まで15分に満たない
        case tooShort
        case monitoring

        var errorDescription: String? {
            switch self {
            case .notNow: String(localized: "今は集中タイムの最中なので始められません。")
            case .tooShort: String(localized: "次の集中タイムまで15分に満たないため始められません。")
            case .monitoring: String(localized: "スクリーンタイムの監視を始められませんでした。設定でスクリーンタイムの利用が許可されているか確かめてください。")
            }
        }
    }

    /// 終了時刻の見込み。始められないときは nil。
    static func plannedEnd(minutes: Int, now: Date = Date()) -> Date? {
        NowFocus.plannedEnd(start: now, minutes: minutes, settings: FocusSettings.load())
    }

    @discardableResult
    static func start(minutes: Int, now: Date = Date()) throws -> NowFocusSession {
        let settings = FocusSettings.load()
        guard NowFocus.canStart(now: now, settings: settings, sessions: NowFocusStore.load()) else { throw StartError.notNow }
        guard let end = NowFocus.plannedEnd(start: now, minutes: minutes, settings: settings) else { throw StartError.tooShort }

        let session = NowFocusSession(id: NowFocus.activityName(start: now), start: now, end: end)
        do {
            try MonitorScheduler.startNow(session)
        } catch {
            throw StartError.monitoring
        }
        NowFocusStore.add(session)
        let store = UsageLogStore()
        if store.startDate == nil { store.startDate = now }
        WidgetCenter.shared.reloadAllTimelines()
        return session
    }

    static func stop(_ session: NowFocusSession, now: Date = Date()) {
        MonitorScheduler.stopNow(id: session.id)
        NowFocusStore.end(id: session.id, at: now)
        NotificationPlanner.cancelReset()

        // 目標達成の通知を、やめたあとの予定で組み直す
        let settings = FocusSettings.load()
        let intervals = settings.plannedIntervals(on: now)
        let summary = UsageCalculator.summarize(intervals: intervals, events: UsageLogStore().events(on: now), now: now)
        let fire = UsageCalculator.dateReachingGoal(
            intervals: intervals,
            unusedMinutes: summary.unusedMinutes,
            goalMinutes: settings.goalMinutes,
            now: now
        )
        NotificationPlanner.scheduleGoal(at: fire, goalMinutes: settings.goalMinutes)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
