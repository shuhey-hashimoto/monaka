import Foundation

/// 今すぐ集中（BR-51）の1回分。時間割とは別に、ボタン1つで始めた集中タイム。
struct NowFocusSession: Codable, Hashable {
    /// DeviceActivityName と同じ文字列（monaka.now.<開始時刻の秒>）。使用ログの intervalID にもなる。
    var id: String
    var start: Date
    var end: Date

    var range: DateInterval { DateInterval(start: start, end: max(start, end)) }
}

enum NowFocus {
    static let prefix = "monaka.now."

    /// 選べる長さ（分）。
    static let durations = [30, 60, 90, 120]

    static func isNowActivity(_ name: String) -> Bool { name.hasPrefix(prefix) }

    static func activityName(start: Date) -> String {
        prefix + String(Int(start.timeIntervalSince1970))
    }

    /// 始めてよいか。時間割の集中タイム中と、今すぐ集中の最中は始められない。
    static func canStart(now: Date, settings: FocusSettings, sessions: [NowFocusSession], calendar: Calendar = .current) -> Bool {
        let inScheduled = settings.intervals(on: now, calendar: calendar).contains { $0.range.start <= now && now < $0.range.end }
        let inNow = sessions.contains { $0.start <= now && now < $0.end }
        return !inScheduled && !inNow
    }

    /// 終了時刻。その日のうちに終え、時間割の次の対象区間と重ならないようその手前で切る。
    /// 分の区切りにそろえる（監視の登録が分単位のため）。15分に満たなければ始められないので nil。
    static func plannedEnd(start: Date, minutes: Int, settings: FocusSettings, calendar: Calendar = .current) -> Date? {
        let startOfDay = calendar.startOfDay(for: start)
        // 監視の終わりは 23:59 まで
        let dayEnd = startOfDay.addingTimeInterval(24 * 60 * 60 - 60)
        var end = min(start.addingTimeInterval(TimeInterval(minutes * 60)), dayEnd)
        if let next = settings.intervals(on: start, calendar: calendar)
            .map(\.range.start)
            .filter({ $0 > start })
            .min(), next < end {
            end = next
        }
        end = floorToMinute(end, calendar: calendar)
        guard end.timeIntervalSince(start) >= TimeInterval(FocusSettings.minimumIntervalMinutes * 60) else { return nil }
        return end
    }

    static func floorToMinute(_ date: Date, calendar: Calendar = .current) -> Date {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return calendar.date(from: c) ?? date
    }
}

/// 今すぐ集中の記録。アプリ本体・検知拡張・ウィジェットで共有する。
enum NowFocusStore {
    private static let key = "monaka.nowFocus"
    /// 古い記録は日次記録にまとめ終わっているので、これより前は捨てる。
    private static let keepDays = 400

    static func load(defaults: UserDefaults = AppGroup.defaults) -> [NowFocusSession] {
        guard let data = defaults.data(forKey: key),
              let sessions = try? JSONDecoder().decode([NowFocusSession].self, from: data)
        else { return [] }
        return sessions
    }

    static func save(_ sessions: [NowFocusSession], defaults: UserDefaults = AppGroup.defaults, now: Date = Date()) {
        let limit = now.addingTimeInterval(-TimeInterval(keepDays * 24 * 60 * 60))
        let kept = sessions.filter { $0.end >= limit }.sorted { $0.start < $1.start }
        if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: key)
        }
    }

    static func active(at date: Date = Date(), defaults: UserDefaults = AppGroup.defaults) -> NowFocusSession? {
        load(defaults: defaults).first { $0.start <= date && date < $0.end }
    }

    static func add(_ session: NowFocusSession, defaults: UserDefaults = AppGroup.defaults) {
        save(load(defaults: defaults) + [session], defaults: defaults)
    }

    /// 途中でやめる。1分も経っていなければ、なかったことにする。
    static func end(id: String, at date: Date = Date(), defaults: UserDefaults = AppGroup.defaults) {
        var sessions = load(defaults: defaults)
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        if date.timeIntervalSince(sessions[index].start) < 60 {
            sessions.remove(at: index)
        } else {
            sessions[index].end = min(sessions[index].end, date)
        }
        save(sessions, defaults: defaults)
    }
}

extension FocusSettings {
    /// 時間割の対象区間に、その日の今すぐ集中を足したもの（開始時刻順）。
    /// 今すぐ集中は記録しない日でも数える（自分で始めたものなので）。
    func plannedIntervals(on date: Date, sessions: [NowFocusSession] = NowFocusStore.load(), calendar: Calendar = .current) -> [TargetInterval] {
        let extra = sessions
            .filter { calendar.isDate($0.start, inSameDayAs: date) && $0.end > $0.start }
            .map { TargetInterval(id: $0.id, range: $0.range) }
        return (intervals(on: date, calendar: calendar) + extra).sorted { $0.range.start < $1.range.start }
    }
}
