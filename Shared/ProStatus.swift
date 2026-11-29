import Foundation

/// Pro版かどうか（業務要件定義書 5.6）。
/// 購入の確認はアプリ本体（ProStore）が StoreKit で行い、結果をここに書く。
/// ウィジェットは StoreKit を使わず、この値だけを見る。
enum ProStatus {
    private static let key = "monaka.isPro"

    static var isPro: Bool {
        get { AppGroup.defaults.bool(forKey: key) }
        set { AppGroup.defaults.set(newValue, forKey: key) }
    }
}

/// 無料版の履歴の見える範囲（直近7日）と、8日目のPro案内（BR-56）。
enum FreeHistory {
    /// 無料版で見られる日数（今日を含む）。
    static let visibleDays = 7

    /// 無料版で見られる最初の日（今日を含めて7日前の 0:00）。
    static func windowStart(today: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: today)
        return calendar.date(byAdding: .day, value: -(visibleDays - 1), to: start) ?? start
    }

    static func isVisible(_ date: Date, isPro: Bool, today: Date, calendar: Calendar = .current) -> Bool {
        isPro || calendar.startOfDay(for: date) >= windowStart(today: today, calendar: calendar)
    }

    /// 見えなくなった記録があるときだけ、履歴画面に一度カードを出す。
    static func shouldShowCard(isPro: Bool, dismissed: Bool, oldestRecordDate: Date?, today: Date, calendar: Calendar = .current) -> Bool {
        guard !isPro, !dismissed, let oldest = oldestRecordDate else { return false }
        return calendar.startOfDay(for: oldest) < windowStart(today: today, calendar: calendar)
    }

    private static let dismissedKey = "monaka.proHistoryCardDismissed"

    static var cardDismissed: Bool {
        get { AppGroup.defaults.bool(forKey: dismissedKey) }
        set { AppGroup.defaults.set(newValue, forKey: dismissedKey) }
    }
}
