import SwiftUI

/// 年間カレンダー（BR-52、Pro版）。1か月を1行、1日を1マスで1年分並べる。
struct YearCalendarView: View {
    let records: [DailyRecord]
    let today: TodayStatus
    /// マスを押したとき（その日の詳細を開く）
    var onSelect: (Date) -> Void = { _ in }

    @State private var year = Calendar.current.component(.year, from: Date())

    private let calendar = Calendar.current
    private let cellWidth: CGFloat = 8
    private let cellSpacing: CGFloat = 2

    private struct DayValue {
        var rate: Double
        var unused: Int
        var achieved: Bool
    }

    private var values: [String: DayValue] {
        var result: [String: DayValue] = [:]
        for r in records {
            result[r.dayKey] = DayValue(rate: r.achievementRate, unused: r.unusedMinutes, achieved: r.achieved)
        }
        if today.hasFocusTime {
            let s = today.summary
            result[FocusSettings.dayKey(Date())] = DayValue(
                rate: s.achievementRate(goalMinutes: today.goalMinutes),
                unused: s.unusedMinutes,
                achieved: today.achieved
            )
        }
        return result
    }

    private var currentYear: Int { calendar.component(.year, from: Date()) }

    private var firstRecordYear: Int {
        records.first.map { calendar.component(.year, from: $0.date) } ?? currentYear
    }

    var body: some View {
        let values = self.values
        VStack(alignment: .leading, spacing: 14) {
            yearHeader

            statsRow(values)
                .padding(.horizontal, 8)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(1...12, id: \.self) { month in
                    monthRow(month, values: values)
                }
            }
            .padding(.horizontal, 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(String(year))年の日ごとの目標達成状況"))

            legend
                .padding(.horizontal, 8)
        }
    }

    private var yearHeader: some View {
        HStack {
            Button {
                year -= 1
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .accessibilityLabel("前の年")
            .disabled(year <= firstRecordYear)
            Spacer()
            Text(verbatim: "\(year)年")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            Button {
                year += 1
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .accessibilityLabel("次の年")
            .disabled(year >= currentYear)
        }
        .foregroundStyle(Theme.textSecondary)
    }

    private func statsRow(_ values: [String: DayValue]) -> some View {
        let days = values
            .filter { $0.key.hasPrefix(String(format: "%04d-", year)) }
            .sorted { $0.key < $1.key }
            .map { (achieved: $0.value.achieved, unusedMinutes: $0.value.unused) }
        let stats = YearStats.make(days: days)
        return HStack(spacing: 8) {
            statCard("目標達成", value: "\(stats.achievedDays)", unit: "日")
            statCard("最長の連続達成", value: "\(stats.longestStreak)", unit: "日")
            statCard("平均未使用", value: stats.averageUnusedMinutes.map { DurationFormat.hm($0) } ?? DurationFormat.empty, unit: nil)
        }
    }

    private func statCard(_ title: LocalizedStringKey, value: String, unit: LocalizedStringKey?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                if let unit {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
    }

    private func monthRow(_ month: Int, values: [String: DayValue]) -> some View {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        let length = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        return HStack(spacing: 6) {
            Text(verbatim: "\(month)月")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 28, alignment: .trailing)
            HStack(spacing: cellSpacing) {
                ForEach(1...31, id: \.self) { day in
                    if day <= length, let date = calendar.date(byAdding: .day, value: day - 1, to: first) {
                        cell(date, value: values[FocusSettings.dayKey(date)])
                    } else {
                        Color.clear.frame(width: cellWidth, height: 14)
                    }
                }
            }
        }
    }

    private func cell(_ date: Date, value: DayValue?) -> some View {
        let isFuture = date > Date()
        let isToday = calendar.isDateInToday(date)
        return RoundedRectangle(cornerRadius: 2)
            .fill(isFuture ? Color.clear : (value.map { Self.shade($0.rate) } ?? Theme.surface))
            .overlay {
                if isFuture {
                    RoundedRectangle(cornerRadius: 2).stroke(Color(hex: 0x1A1E27), lineWidth: 1)
                } else if isToday {
                    RoundedRectangle(cornerRadius: 2).stroke(Theme.textPrimary, lineWidth: 1)
                }
            }
            .frame(width: cellWidth, height: 14)
            .contentShape(Rectangle())
            .onTapGesture {
                if value != nil { onSelect(calendar.startOfDay(for: date)) }
            }
    }

    /// 達成率が高いほど明るい紺。目標達成は一番明るい色。
    static func shade(_ rate: Double) -> Color {
        if rate >= 1 { return Theme.accentBright }
        if rate >= 0.75 { return Color(hex: 0x33549A) }
        if rate >= 0.45 { return Color(hex: 0x233355) }
        return Color(hex: 0x1A2030)
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Spacer()
            Text("少ない")
            ForEach([0.2, 0.5, 0.8, 1.0], id: \.self) { rate in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Self.shade(rate))
                    .frame(width: 10, height: 10)
            }
            Text("目標達成")
        }
        .font(.caption2)
        .foregroundStyle(Theme.textSecondary)
    }
}
