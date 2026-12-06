#if DEBUG
import Foundation
import SwiftData
import WidgetKit

/// App Store のスクリーンショット用の見本データ（Debug ビルドだけ）。
///
/// 起動引数で切り替える。スキーム「Monaka Demo」に入れてある。
/// - `-MonakaDemo`：見本データを入れ、Pro 版として表示する
/// - `-MonakaDemoFree`：見本データを入れ、無料版として表示する
///
/// 起動するたびに、今までの記録・使用ログ・設定を消して入れ直す（シミュレータ専用のつもりで使う）。
@MainActor
enum DemoData {
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }

    static var isActive: Bool {
        arguments.contains("-MonakaDemo") || arguments.contains("-MonakaDemoFree")
    }

    /// 購入状態を見本どおりにする（StoreKit の確認より優先する）。見本データでないときは nil。
    static var proOverride: Bool? {
        if arguments.contains("-MonakaDemoFree") { return false }
        if arguments.contains("-MonakaDemo") { return true }
        return nil
    }

    /// 見本で使う時間割：平日 9:00–18:00（フリー 12:00–13:00）、土日 10:00–17:00。目標 6:00。
    static let settings: FocusSettings = {
        var s = FocusSettings.default
        let weekend = DaySchedule(focus: [TimeRange(start: TimeOfDay(hour: 10), end: TimeOfDay(hour: 17))])
        s.days[1] = weekend
        s.days[7] = weekend
        return s
    }()

    /// 何日前から使っている想定か（年間カレンダーに数か月分が並ぶように）
    private static let historyDays = 150

    static func seedIfRequested(now: Date = Date(), calendar: Calendar = .current) {
        guard let isPro = proOverride else { return }

        // 今までのものを消す
        let context = DailyStore.container.mainContext
        try? context.delete(model: DailyRecord.self)
        let log = UsageLogStore()
        log.removeEvents(before: .distantFuture)
        NowFocusStore.save([])
        FreeHistory.cardDismissed = false

        settings.save()
        ProStatus.isPro = isPro
        UserDefaults.standard.set(true, forKey: "monaka.didOnboard")

        var rng = SeededRandom(seed: 20261206)
        let today = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: -historyDays, to: today) ?? today
        log.startDate = firstDay

        var lastUse: Date?
        for offset in stride(from: historyDays, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            let intervals = settings.intervals(on: day, calendar: calendar)
            guard !intervals.isEmpty else { continue }

            // 使い始めのころは触りがちで、だんだん触らなくなっていく
            let progress = Double(historyDays - offset) / Double(historyDays)
            let events = makeEvents(intervals: intervals, progress: progress, until: offset == 0 ? now : nil, rng: &rng)
            if let last = events.last?.date { lastUse = max(lastUse ?? last, last) }

            if offset == 0 {
                // 今日は使用ログとして入れる（今日の画面とウィジェットが読む）
                events.forEach(log.append)
            } else {
                let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day
                let summary = UsageCalculator.summarize(intervals: intervals, events: events, now: end)
                context.insert(DailyRecord(dayKey: FocusSettings.dayKey(day), date: day, summary: summary, goalMinutes: settings.goalMinutes))
            }
        }
        try? context.save()
        log.lastUseDate = lastUse
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// その日の使用を作り、検知拡張と同じ形（区間ごとの累計分数）のイベントにする。
    private static func makeEvents(intervals: [TargetInterval], progress: Double, until now: Date?, rng: inout SeededRandom) -> [UsageEvent] {
        var events: [UsageEvent] = []
        for interval in intervals {
            let minutes = Int(interval.range.duration / 60)
            // 1時間あたりの使用回数と長さを、日がたつほど減らす
            let count = max(0, Int((Double(minutes) / 60 * (1.1 - 0.75 * progress)).rounded()) + rng.int(in: -1...1))
            var starts = (0..<count).map { _ in rng.int(in: 5...max(6, minutes - 30)) }.sorted()
            // 近すぎる使用は1回にまとめる
            starts = starts.reduce(into: [Int]()) { result, start in
                if let last = result.last, start - last < 30 { return }
                result.append(start)
            }

            var cumulative = 0
            for start in starts {
                let length = rng.int(in: 2...(progress > 0.6 ? 12 : 25))
                for k in 1...length {
                    let date = interval.range.start.addingTimeInterval(TimeInterval((start + k) * 60))
                    guard date < interval.range.end else { break }
                    if let now, date > now { return events }
                    cumulative += 1
                    events.append(UsageEvent(date: date, intervalID: interval.id, cumulativeMinutes: cumulative))
                }
            }
        }
        return events
    }
}

/// 毎回同じ見本になるよう、決まった並びの乱数を使う。
private struct SeededRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }

    mutating func int(in range: ClosedRange<Int>) -> Int {
        range.lowerBound + Int(next() % UInt64(range.count))
    }
}
#endif
