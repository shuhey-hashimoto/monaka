import Foundation

/// 日の詳細（BR-53）のタイムラインの中身。対象区間と、使用ごとの開始時刻・長さから組み立てる。
struct DayTimeline: Equatable {
    struct Use: Equatable {
        var start: Date
        var minutes: Int
        var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }
    }

    /// 対象区間ごとの内訳（未使用時間 / 区間の長さ）。
    struct Part: Equatable {
        var range: DateInterval
        var unusedMinutes: Int
        var totalMinutes: Int
    }

    /// タイムラインの左端と右端（最初の区間の始まり〜最後の区間の終わり）。
    var span: DateInterval?
    var uses: [Use]
    var parts: [Part]
    /// 一番長く使わなかった時間帯。
    var longest: DateInterval?

    /// - Parameter now: 今日なら現在時刻。区間はここで打ち切る（まだ来ていない時間は数えない）。
    static func make(intervals: [DateInterval], sessionStarts: [Date], sessionMinutes: [Int], now: Date? = nil) -> DayTimeline {
        let sorted = intervals.sorted { $0.start < $1.start }
        let uses = zip(sessionStarts, sessionMinutes)
            .map { Use(start: $0.0, minutes: max($0.1, 1)) }
            .sorted { $0.start < $1.start }

        var parts: [Part] = []
        var longest: DateInterval?
        for interval in sorted {
            let end = now.map { min($0, interval.end) } ?? interval.end
            guard end > interval.start else { continue }
            let total = Int(end.timeIntervalSince(interval.start) / 60)
            let inside = uses.filter { $0.start >= interval.start && $0.start < end }
            let used = inside.reduce(0) { $0 + $1.minutes }
            parts.append(Part(range: interval, unusedMinutes: max(total - used, 0), totalMinutes: total))

            // 区間の中の「使っていない時間帯」を順に見て、一番長いものを探す
            var cursor = interval.start
            for use in inside {
                longest = longer(longest, DateInterval(start: cursor, end: max(cursor, use.start)))
                cursor = max(cursor, min(use.end, end))
            }
            longest = longer(longest, DateInterval(start: cursor, end: max(cursor, end)))
        }

        let span: DateInterval? = {
            guard let first = sorted.first, let last = sorted.last else { return nil }
            return DateInterval(start: first.start, end: max(first.start, last.end))
        }()
        return DayTimeline(span: span, uses: uses, parts: parts, longest: longest.flatMap { $0.duration >= 60 ? $0 : nil })
    }

    private static func longer(_ a: DateInterval?, _ b: DateInterval) -> DateInterval {
        guard let a else { return b }
        return b.duration > a.duration ? b : a
    }

    /// 0〜1 の位置（タイムラインの左端からの割合）。
    func position(of date: Date) -> Double {
        guard let span, span.duration > 0 else { return 0 }
        return min(max(date.timeIntervalSince(span.start) / span.duration, 0), 1)
    }
}

/// 年間カレンダー（BR-52）の上の3つの数字。
struct YearStats: Equatable {
    var achievedDays: Int
    var longestStreak: Int
    var averageUnusedMinutes: Int?

    /// - Parameter days: その年の集中タイムがあった日（古い順）。達成したか・未使用時間。
    static func make(days: [(achieved: Bool, unusedMinutes: Int)]) -> YearStats {
        var streak = 0
        var best = 0
        for day in days {
            if day.achieved {
                streak += 1
                best = max(best, streak)
            } else {
                streak = 0
            }
        }
        return YearStats(
            achievedDays: days.filter { $0.achieved }.count,
            longestStreak: best,
            averageUnusedMinutes: DailyStats.average(days.map { $0.unusedMinutes })
        )
    }
}
