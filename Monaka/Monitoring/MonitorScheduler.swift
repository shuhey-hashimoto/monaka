import DeviceActivity
import Foundation

/// 設定内容から、スクリーンタイムの監視を OS に登録する（システム要件定義書 4.1 / F-04）。
///
/// 対象区間ごとに「累計 1分・2分・3分…使った」イベントをまとめて登録しておく。
/// 閾値を超えるたびに検知拡張が呼ばれるので、監視を張り直さずに
/// 使い始めの時刻と使った分数の両方が分かる。
enum MonitorScheduler {
    static func apply(_ settings: FocusSettings) throws {
        let center = DeviceActivityCenter()
        // 今すぐ集中の監視は止めない（止めると、途中までの使用時間の数え直しになる）
        // （stopMonitoring に空の配列を渡すと全部止まるので、止めるものがあるときだけ呼ぶ）
        let weekly = center.activities.filter { !NowFocus.isNowActivity($0.rawValue) }
        if !weekly.isEmpty {
            center.stopMonitoring(weekly)
        }

        for weekday in 1...7 {
            guard let day = settings.days[weekday] else { continue }
            for (index, range) in day.targetRanges().enumerated()
            where range.durationMinutes >= FocusSettings.minimumIntervalMinutes {
                let schedule = DeviceActivitySchedule(
                    intervalStart: DateComponents(hour: range.start.hour, minute: range.start.minute, weekday: weekday),
                    intervalEnd: DateComponents(hour: range.end.hour, minute: range.end.minute, weekday: weekday),
                    repeats: true
                )

                try center.startMonitoring(
                    DeviceActivityName(MonitorNames.activity(weekday: weekday, index: index)),
                    during: schedule,
                    events: usedEvents(durationMinutes: range.durationMinutes)
                )
            }
        }
    }

    /// 「累計 1分・2分・3分…使った」イベント。アプリを指定しない＝端末全体の使用を数える。
    private static func usedEvents(durationMinutes: Int) -> [DeviceActivityEvent.Name: DeviceActivityEvent] {
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        let count = min(durationMinutes, MonitorNames.maxEventsPerInterval)
        guard count >= 1 else { return events }
        for minutes in 1...count {
            events[DeviceActivityEvent.Name(MonitorNames.usedEvent(minutes: minutes))] =
                DeviceActivityEvent(threshold: DateComponents(minute: minutes))
        }
        return events
    }

    // MARK: - 今すぐ集中（BR-51）

    /// 今から end まで、1回きりの監視を登録する。
    static func startNow(_ session: NowFocusSession, calendar: Calendar = .current) throws {
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        var start = calendar.dateComponents(parts, from: session.start)
        var end = calendar.dateComponents(parts, from: session.end)
        start.calendar = calendar
        end.calendar = calendar
        let schedule = DeviceActivitySchedule(intervalStart: start, intervalEnd: end, repeats: false)
        let minutes = Int(session.end.timeIntervalSince(session.start) / 60)
        let center = DeviceActivityCenter()
        // 終わった今すぐ集中の登録が残らないよう片づける（同時に動くのは1つだけ）
        let finished = center.activities.filter { NowFocus.isNowActivity($0.rawValue) && $0.rawValue != session.id }
        if !finished.isEmpty {
            center.stopMonitoring(finished)
        }
        try center.startMonitoring(
            DeviceActivityName(session.id),
            during: schedule,
            events: usedEvents(durationMinutes: minutes)
        )
    }

    /// 今すぐ集中を途中でやめる。
    static func stopNow(id: String) {
        DeviceActivityCenter().stopMonitoring([DeviceActivityName(id)])
    }
}
