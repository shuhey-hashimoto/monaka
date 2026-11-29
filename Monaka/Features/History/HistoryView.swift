import SwiftData
import SwiftUI

/// 履歴画面（S-03）：月カレンダーに花形の達成率と未使用時間を並べる。
/// 無料版は直近7日だけ見られる。年間カレンダーと日の詳細は Pro 版（業務要件定義書 5.6）。
struct HistoryView: View {
    enum Mode: Hashable { case month, year }

    @Query(sort: \DailyRecord.date) private var records: [DailyRecord]
    @Environment(ProStore.self) private var pro

    @State private var mode: Mode = .month
    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var selected = Calendar.current.startOfDay(for: Date())
    @State private var today = TodayStatus.current()
    @State private var showPro = false
    @State private var cardDismissed = FreeHistory.cardDismissed
    @State private var detailDate: Date?

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    private var recordsByKey: [String: DailyRecord] {
        Dictionary(records.map { ($0.dayKey, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func isVisible(_ date: Date) -> Bool {
        FreeHistory.isVisible(date, isPro: pro.isPro, today: Date(), calendar: calendar)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("達成率と未使用時間")
                            .font(.footnote)
                            .foregroundStyle(Theme.textTertiary)
                        Text("履歴")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .padding(.horizontal, 8)

                    modePicker
                        .padding(.top, 16)
                        .padding(.horizontal, 8)

                    switch mode {
                    case .month:
                        monthContent
                    case .year:
                        YearCalendarView(records: records, today: today) { date in
                            detailDate = date
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .background(Theme.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $detailDate) { date in
                DayDetailView(date: date)
            }
        }
        .onAppear { today = TodayStatus.current() }
        .proSheet(isPresented: $showPro)
    }

    // MARK: - 月・年の切り替え

    private var modePicker: some View {
        HStack(spacing: 0) {
            modeButton("月", .month)
            modeButton("年", .year)
        }
        .padding(3)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }

    private func modeButton(_ title: LocalizedStringKey, _ value: Mode) -> some View {
        let isOn = mode == value
        return Button {
            if value == .year && !pro.isPro {
                showPro = true
            } else {
                mode = value
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                if value == .year && !pro.isPro {
                    Image(systemName: "lock").font(.caption2)
                }
            }
            .font(.footnote.weight(isOn ? .medium : .regular))
            .foregroundStyle(isOn ? Theme.textPrimary : Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(isOn ? Color(hex: 0x1F2A40) : .clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: - 月表示

    @ViewBuilder
    private var monthContent: some View {
        if FreeHistory.shouldShowCard(isPro: pro.isPro, dismissed: cardDismissed, oldestRecordDate: records.first?.date, today: Date(), calendar: calendar) {
            proCard
                .padding(.top, 14)
                .padding(.horizontal, 8)
        }

        monthHeader
            .padding(.top, 8)

        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
            ForEach(cells) { cell in
                if let date = cell.date {
                    dayCell(date)
                } else {
                    Color.clear.frame(height: 66)
                }
            }
        }
        .padding(.top, 6)

        if !pro.isPro {
            Label("点線の日は Pro 版で見られます（無料版は直近7日）", systemImage: "lock")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 8)
                .padding(.horizontal, 8)
        }

        detailCard
            .padding(.top, 16)
            .padding(.horizontal, 8)
    }

    /// 8日目のカード（BR-56）。閉じたら二度と出さない。
    private var proCard: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(FreeHistory.windowStart(today: Date(), calendar: calendar), format: .dateTime.month().day())より前の記録は、Pro版で見られます。記録は消えずに、このiPhoneに残っています。")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    showPro = true
                } label: {
                    Label("Pro版を見る", systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.accentBright)
                        .frame(minHeight: 32)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button {
                cardDismissed = true
                FreeHistory.cardDismissed = true
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("閉じる")
        }
        .padding(.leading, 16)
        .padding([.vertical, .trailing], 12)
        .background(Color(hex: 0x121A2C), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0x22324F)))
    }

    private var previousMonth: Date {
        calendar.date(byAdding: .month, value: -1, to: month) ?? month
    }

    /// 無料版でも、前の月に直近7日がかかっていれば移れる
    private var canShowPreviousMonth: Bool {
        guard !pro.isPro else { return true }
        guard let lastDay = calendar.date(byAdding: .day, value: -1, to: month) else { return false }
        return isVisible(lastDay)
    }

    private var monthHeader: some View {
        HStack {
            Button {
                if canShowPreviousMonth {
                    month = previousMonth
                } else {
                    showPro = true
                }
            } label: {
                Image(systemName: canShowPreviousMonth ? "chevron.left" : "lock")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(canShowPreviousMonth ? "前の月" : "前の月（Pro版）")
            Spacer()
            Text(month, format: .dateTime.year().month())
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Button {
                month = calendar.date(byAdding: .month, value: 1, to: month) ?? month
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("次の月")
            .disabled(isCurrentMonth)
        }
        .foregroundStyle(Theme.textSecondary)
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(month, equalTo: Date(), toGranularity: .month)
    }

    // MARK: - カレンダー

    private struct Cell: Identifiable {
        let id: Int
        let date: Date?
    }

    /// 日曜始まり（デザインどおり）
    private var weekdayHeaders: [String] { calendar.veryShortStandaloneWeekdaySymbols }

    private var cells: [Cell] {
        guard let range = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let leading = calendar.component(.weekday, from: month) - 1
        var result = (0..<leading).map { Cell(id: -1 - $0, date: nil) }
        for day in range {
            result.append(Cell(id: day, date: calendar.date(byAdding: .day, value: day - 1, to: month)))
        }
        return result
    }

    /// その日の達成率と未使用時間。記録がない日は nil。
    private func dayValue(_ date: Date) -> (rate: Double, unused: Int)? {
        if calendar.isDateInToday(date) {
            guard today.hasFocusTime else { return nil }
            return (today.summary.achievementRate(goalMinutes: today.goalMinutes), today.summary.unusedMinutes)
        }
        guard let record = recordsByKey[FocusSettings.dayKey(date)] else { return nil }
        return (record.achievementRate, record.unusedMinutes)
    }

    private func dayCell(_ date: Date) -> some View {
        let isFuture = date > Date()
        let isToday = calendar.isDateInToday(date)
        let isSelected = calendar.isDate(date, inSameDayAs: selected)
        let visible = isVisible(date)
        let value = visible ? dayValue(date) : nil
        let locked = !visible && recordsByKey[FocusSettings.dayKey(date)] != nil

        return Button {
            if visible {
                selected = date
            } else {
                showPro = true
            }
        } label: {
            VStack(spacing: 3) {
                Text(date, format: .dateTime.day())
                    .font(.caption2.weight(isToday ? .semibold : .regular))
                    .foregroundStyle(isToday ? Theme.accentBright : (isFuture ? Color(hex: 0x5C6370) : Theme.textTertiary))
                ZStack {
                    if locked {
                        FlowerShape()
                            .stroke(Color(hex: 0x3A4152), style: StrokeStyle(lineWidth: 2, lineJoin: .round, dash: [2, 3]))
                            .padding(1.5)
                    } else if !isFuture && visible {
                        FlowerRing(progress: value?.rate ?? 0, lineWidth: 3)
                        Text(value.map { DurationFormat.hm($0.unused) } ?? DurationFormat.empty)
                            .font(.system(size: 11))
                            .monospacedDigit()
                            .foregroundStyle(value == nil ? Theme.textTertiary : Theme.textPrimary)
                    }
                }
                .frame(width: 42, height: 42)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(isSelected ? Color(hex: 0x141B2B) : .clear, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? Color(hex: 0x2A3B5E) : .clear))
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }

    // MARK: - 選んだ日の詳細

    @ViewBuilder
    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(selected, format: .dateTime.month().day().weekday())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                if let goalText {
                    Text(goalText)
                        .font(.caption)
                        .foregroundStyle(Theme.accentBright)
                }
            }
            if let stats = selectedStats {
                HStack(alignment: .top, spacing: 8) {
                    stat("未使用時間", DurationFormat.hm(stats.unused))
                    if pro.isPro {
                        stat("最長連続未使用", DurationFormat.hm(stats.longest))
                        stat("使用回数", String(localized: "\(stats.count)回"))
                    } else {
                        lockedStat("最長連続未使用")
                        lockedStat("使用回数")
                    }
                }
                Button {
                    detailDate = selected
                } label: {
                    HStack {
                        Text("1日の流れを見る")
                        Spacer()
                        if !pro.isPro { ProLockLabel() }
                        Image(systemName: "chevron.right").font(.footnote)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Theme.accentBright)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
            } else {
                Text("この日の記録はありません")
                    .font(.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
    }

    private var selectedStats: (unused: Int, longest: Int, count: Int, goal: Int)? {
        if calendar.isDateInToday(selected) {
            guard today.hasFocusTime else { return nil }
            let s = today.summary
            return (s.unusedMinutes, s.longestUnusedMinutes, s.useCount, today.goalMinutes)
        }
        guard let r = recordsByKey[FocusSettings.dayKey(selected)] else { return nil }
        return (r.unusedMinutes, r.longestUnusedMinutes, r.useCount, r.goalMinutes)
    }

    private var goalText: String? {
        guard let stats = selectedStats, stats.goal > 0 else { return nil }
        let goal = DurationFormat.hm(stats.goal)
        return stats.unused >= stats.goal
            ? String(localized: "目標 \(goal) 達成")
            : String(localized: "目標 \(goal) まで あと \(DurationFormat.hm(stats.goal - stats.unused))")
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.title3.weight(.light))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lockedStat(_ title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            ProLockLabel()
                .frame(minHeight: 25)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 「Pro版を見る ›」のように、アイコンを文字の後ろに置く。
struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon
        }
    }
}

/// 未実装の画面の仮表示。
struct PlaceholderScreen: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .background(Theme.background)
    }
}
