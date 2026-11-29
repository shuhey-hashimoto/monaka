import Foundation
import Testing
@testable import Monaka

/// Pro版の機能（業務要件定義書 5.6）のロジック。
struct ProFeatureTests {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()

    /// 2026-11-23（月）の指定時刻
    private func monday(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: hour, minute: minute, second: second))!
    }

    private func sunday(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: hour, minute: minute))!
    }

    // MARK: - 今すぐ集中

    @Test func 終了時刻は次の集中タイムの手前で切る() {
        // 既定の設定は平日 9:00–18:00（フリー 12:00–13:00）
        let end = NowFocus.plannedEnd(start: monday(7, 30), minutes: 120, settings: .default, calendar: calendar)
        #expect(end == monday(9))
    }

    @Test func 終了時刻は分の区切りにそろえる() {
        let end = NowFocus.plannedEnd(start: monday(19, 0, 40), minutes: 30, settings: .default, calendar: calendar)
        #expect(end == monday(19, 30))
    }

    @Test func 終了時刻はその日の23時59分まで() {
        let end = NowFocus.plannedEnd(start: monday(23, 0), minutes: 120, settings: .default, calendar: calendar)
        #expect(end == monday(23, 59))
    }

    @Test func 次の集中タイムまで15分に満たなければ始められない() {
        #expect(NowFocus.plannedEnd(start: monday(8, 50), minutes: 30, settings: .default, calendar: calendar) == nil)
    }

    @Test func フリータイム中は次の対象区間の手前まで() {
        let end = NowFocus.plannedEnd(start: monday(12, 10), minutes: 90, settings: .default, calendar: calendar)
        #expect(end == monday(13))
    }

    @Test func 集中タイム中と今すぐ集中の最中は始められない() {
        #expect(!NowFocus.canStart(now: monday(10), settings: .default, sessions: [], calendar: calendar))
        #expect(NowFocus.canStart(now: monday(12, 30), settings: .default, sessions: [], calendar: calendar))
        let running = NowFocusSession(id: "monaka.now.1", start: monday(19), end: monday(20))
        #expect(!NowFocus.canStart(now: monday(19, 30), settings: .default, sessions: [running], calendar: calendar))
        #expect(NowFocus.canStart(now: monday(20), settings: .default, sessions: [running], calendar: calendar))
    }

    @Test func 今すぐ集中は対象区間に加わる() {
        let session = NowFocusSession(id: "monaka.now.1", start: monday(19), end: monday(20, 30))
        let other = NowFocusSession(id: "monaka.now.2", start: sunday(10), end: sunday(11))
        let intervals = FocusSettings.default.plannedIntervals(on: monday(0), sessions: [session, other], calendar: calendar)
        #expect(intervals.map(\.id) == ["monaka.w2.i0", "monaka.w2.i1", "monaka.now.1"])
        #expect(intervals.last?.range == DateInterval(start: monday(19), end: monday(20, 30)))
    }

    @Test func 記録しない日や週末でも今すぐ集中は数える() {
        let session = NowFocusSession(id: "monaka.now.1", start: sunday(10), end: sunday(11))
        let intervals = FocusSettings.default.plannedIntervals(on: sunday(0), sessions: [session], calendar: calendar)
        #expect(intervals.map(\.id) == ["monaka.now.1"])
    }

    @Test func 途中でやめると終了時刻を縮める() {
        let defaults = UserDefaults(suiteName: "ProFeatureTests.\(UUID().uuidString)")!
        let session = NowFocusSession(id: "monaka.now.1", start: monday(19), end: monday(20, 30))
        NowFocusStore.save([session], defaults: defaults, now: monday(19))
        NowFocusStore.end(id: "monaka.now.1", at: monday(19, 40), defaults: defaults)
        #expect(NowFocusStore.load(defaults: defaults).first?.end == monday(19, 40))
        #expect(NowFocusStore.active(at: monday(19, 50), defaults: defaults) == nil)
    }

    @Test func 始めてすぐやめたら記録を残さない() {
        let defaults = UserDefaults(suiteName: "ProFeatureTests.\(UUID().uuidString)")!
        let session = NowFocusSession(id: "monaka.now.1", start: monday(19), end: monday(20))
        NowFocusStore.save([session], defaults: defaults, now: monday(19))
        NowFocusStore.end(id: "monaka.now.1", at: monday(19, 0, 30), defaults: defaults)
        #expect(NowFocusStore.load(defaults: defaults).isEmpty)
    }

    // MARK: - 無料版の履歴

    @Test func 無料版は今日を含めて7日だけ見える() {
        let today = monday(10)
        #expect(FreeHistory.windowStart(today: today, calendar: calendar) == calendar.date(from: DateComponents(year: 2026, month: 11, day: 17))!)
        let sixDaysAgo = calendar.date(from: DateComponents(year: 2026, month: 11, day: 17, hour: 9))!
        let sevenDaysAgo = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16, hour: 23))!
        #expect(FreeHistory.isVisible(sixDaysAgo, isPro: false, today: today, calendar: calendar))
        #expect(!FreeHistory.isVisible(sevenDaysAgo, isPro: false, today: today, calendar: calendar))
        #expect(FreeHistory.isVisible(sevenDaysAgo, isPro: true, today: today, calendar: calendar))
    }

    @Test func 見えない記録ができたらカードを一度だけ出す() {
        let today = monday(10)
        let old = calendar.date(from: DateComponents(year: 2026, month: 11, day: 16))!
        let recent = calendar.date(from: DateComponents(year: 2026, month: 11, day: 18))!
        #expect(FreeHistory.shouldShowCard(isPro: false, dismissed: false, oldestRecordDate: old, today: today, calendar: calendar))
        #expect(!FreeHistory.shouldShowCard(isPro: false, dismissed: false, oldestRecordDate: recent, today: today, calendar: calendar))
        #expect(!FreeHistory.shouldShowCard(isPro: false, dismissed: true, oldestRecordDate: old, today: today, calendar: calendar))
        #expect(!FreeHistory.shouldShowCard(isPro: true, dismissed: false, oldestRecordDate: old, today: today, calendar: calendar))
        #expect(!FreeHistory.shouldShowCard(isPro: false, dismissed: false, oldestRecordDate: nil, today: today, calendar: calendar))
    }

    // MARK: - 日の詳細

    @Test func タイムラインの内訳と最長連続未使用() {
        // デザインの見本：9:00–12:00 と 13:00–18:00、使用4回
        let intervals = [DateInterval(start: monday(9), end: monday(12)), DateInterval(start: monday(13), end: monday(18))]
        let starts = [monday(11, 41), monday(13, 58), monday(15, 20), monday(17, 5)]
        let timeline = DayTimeline.make(intervals: intervals, sessionStarts: starts, sessionMinutes: [9, 41, 47, 15])

        #expect(timeline.parts.map(\.unusedMinutes) == [171, 197]) // 2:51 と 3:17
        #expect(timeline.parts.map(\.totalMinutes) == [180, 300])
        #expect(timeline.longest == DateInterval(start: monday(9), end: monday(11, 41)))
        #expect(timeline.span == DateInterval(start: monday(9), end: monday(18)))
        #expect(timeline.position(of: monday(13, 30)) == 0.5)
    }

    @Test func 今日のタイムラインは今の時刻で打ち切る() {
        let intervals = [DateInterval(start: monday(9), end: monday(12))]
        let timeline = DayTimeline.make(intervals: intervals, sessionStarts: [monday(9, 30)], sessionMinutes: [10], now: monday(10))
        #expect(timeline.parts.first?.totalMinutes == 60)
        #expect(timeline.parts.first?.unusedMinutes == 50)
        #expect(timeline.longest == DateInterval(start: monday(9), end: monday(9, 30)))
    }

    // MARK: - 年間カレンダー

    @Test func 年間の数字() {
        let stats = YearStats.make(days: [
            (achieved: true, unusedMinutes: 380),
            (achieved: true, unusedMinutes: 400),
            (achieved: false, unusedMinutes: 200),
            (achieved: true, unusedMinutes: 360),
        ])
        #expect(stats.achievedDays == 3)
        #expect(stats.longestStreak == 2)
        #expect(stats.averageUnusedMinutes == 335)
        #expect(YearStats.make(days: []).averageUnusedMinutes == nil)
    }
}
