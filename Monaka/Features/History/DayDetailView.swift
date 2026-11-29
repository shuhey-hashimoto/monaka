import SwiftData
import SwiftUI

/// 日の詳細（BR-53、Pro版）：1日のタイムライン、区間ごとの内訳、使用の一覧。
/// 無料版では、まとめの数字の一部とタイムラインをぼかして「Pro版で見られます」を出す（BR-55）。
struct DayDetailView: View {
    let date: Date

    @Environment(ProStore.self) private var pro
    @Query(sort: \DailyRecord.date) private var records: [DailyRecord]
    @State private var showPro = false

    private let calendar = Calendar.current

    private struct Content {
        var unused: Int
        var longest: Int
        var count: Int
        var goal: Int
        var timeline: DayTimeline
        /// 使用ごとの長さが残っていない（この機能より前の記録）
        var missingLengths: Bool
    }

    private var content: Content? {
        if calendar.isDateInToday(date) {
            let status = TodayStatus.current()
            guard status.hasFocusTime else { return nil }
            let s = status.summary
            return Content(
                unused: s.unusedMinutes, longest: s.longestUnusedMinutes, count: s.useCount, goal: status.goalMinutes,
                timeline: DayTimeline.make(intervals: status.intervals.map(\.range), sessionStarts: s.sessionStarts,
                                           sessionMinutes: s.sessionMinutes, now: Date()),
                missingLengths: false
            )
        }
        guard let r = records.first(where: { $0.dayKey == FocusSettings.dayKey(date) }) else { return nil }
        // 過去の日の区間は今の設定から求める（記録には合計しか残していないため）
        let intervals = FocusSettings.load().plannedIntervals(on: date).map(\.range)
        // 長さを残す前の記録は、使い始めの位置だけ分かるよう1分として描く
        let missing = !r.sessionStarts.isEmpty && r.sessionMinutes.count != r.sessionStarts.count
        let lengths = missing ? Array(repeating: 1, count: r.sessionStarts.count) : r.sessionMinutes
        return Content(
            unused: r.unusedMinutes, longest: r.longestUnusedMinutes, count: r.useCount, goal: r.goalMinutes,
            timeline: DayTimeline.make(intervals: intervals, sessionStarts: r.sessionStarts, sessionMinutes: lengths),
            missingLengths: missing
        )
    }

    var body: some View {
        ScrollView {
            if let content {
                VStack(alignment: .leading, spacing: 20) {
                    summaryCard(content)
                    if pro.isPro {
                        timelineSection(content)
                        partsSection(content.timeline)
                        usesSection(content)
                    } else {
                        lockedSection
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            } else {
                Text("この日の記録はありません")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 48)
            }
        }
        .background(Theme.background)
        .navigationTitle(Text(date, format: .dateTime.month().day().weekday()))
        .navigationBarTitleDisplayMode(.inline)
        .proSheet(isPresented: $showPro)
    }

    // MARK: - まとめ

    private func summaryCard(_ c: Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                if let span = c.timeline.span {
                    Text("対象 \(span.start, format: .dateTime.hour().minute())–\(span.end, format: .dateTime.hour().minute())")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if c.goal > 0 {
                    Text(c.unused >= c.goal
                         ? String(localized: "目標 \(DurationFormat.hm(c.goal)) 達成")
                         : String(localized: "目標 \(DurationFormat.hm(c.goal)) まで あと \(DurationFormat.hm(c.goal - c.unused))"))
                        .font(.caption)
                        .foregroundStyle(Theme.accentBright)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                number("未使用時間", DurationFormat.hm(c.unused))
                if pro.isPro {
                    number("最長連続未使用", DurationFormat.hm(c.longest))
                    number("使用回数", String(localized: "\(c.count)回"))
                } else {
                    lockedNumber("最長連続未使用")
                    lockedNumber("使用回数")
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
    }

    private func number(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func lockedNumber(_ title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textTertiary)
            ProLockLabel()
                .frame(minHeight: 29)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - タイムライン

    private func timelineSection(_ c: Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("タイムライン")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
            TimelineBar(timeline: c.timeline)
                .frame(height: 74)
            HStack(spacing: 16) {
                legendItem(Theme.accent, "使わなかった")
                legendItem(Theme.textPrimary, "使った")
                legendItem(Color(hex: 0x232836), "対象外")
            }
            .font(.caption2)
            .foregroundStyle(Theme.textSecondary)
            if c.missingLengths {
                Text("この日は使った長さの記録がないため、使い始めの時刻だけを表示しています。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func legendItem(_ color: Color, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(title)
        }
    }

    private func partsSection(_ timeline: DayTimeline) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(Array(timeline.parts.enumerated()), id: \.offset) { _, part in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(part.range.start, format: .dateTime.hour().minute())–\(part.range.end, format: .dateTime.hour().minute())")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(DurationFormat.hm(part.unusedMinutes))
                            .font(.headline)
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                        Text(verbatim: "/ \(DurationFormat.hm(part.totalMinutes))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
            }
        }
    }

    // MARK: - 使用の一覧

    private func usesSection(_ c: Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("使用の一覧")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
            if c.timeline.uses.isEmpty && !c.missingLengths {
                Text("この日は一度も使いませんでした")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    let rows = useRows(c)
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        HStack {
                            Text("\(row.start, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute()) から")
                            Spacer()
                            if let minutes = row.minutes {
                                Text("\(DurationFormat.hm(minutes)) 使用")
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) {
                            if index < rows.count - 1 { Rectangle().fill(Theme.border).frame(height: 1) }
                        }
                    }
                }
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
            }
        }
    }

    private struct UseRow {
        var start: Date
        var minutes: Int?
    }

    private func useRows(_ c: Content) -> [UseRow] {
        if c.missingLengths, let r = records.first(where: { $0.dayKey == FocusSettings.dayKey(date) }) {
            return r.sessionStarts.sorted().map { UseRow(start: $0, minutes: nil) }
        }
        return c.timeline.uses.map { UseRow(start: $0.start, minutes: $0.minutes) }
    }

    // MARK: - 無料版

    private var lockedSection: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 16) {
                RoundedRectangle(cornerRadius: 8).fill(Theme.accent).frame(height: 28)
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 12).fill(Theme.surface).frame(height: 58)
                    RoundedRectangle(cornerRadius: 12).fill(Theme.surface).frame(height: 58)
                }
                RoundedRectangle(cornerRadius: 14).fill(Theme.surface).frame(height: 176)
            }
            .blur(radius: 6)
            .opacity(0.55)
            .accessibilityHidden(true)

            VStack(spacing: 10) {
                Image(systemName: "lock")
                    .font(.system(size: 17))
                    .foregroundStyle(Theme.accentBright)
                    .frame(width: 36, height: 36)
                    .background(Color(hex: 0x16213A), in: RoundedRectangle(cornerRadius: 10))
                Text("1日の流れは Pro 版で見られます")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text("いつ触ったか、どこで一番長く集中できたかを、タイムラインと一覧で振り返れます。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    showPro = true
                } label: {
                    Text("Pro版を見る")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20)
                        .frame(minHeight: 44)
                }
                .foregroundStyle(.white)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 4)
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0x12151C).opacity(0.94), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(hex: 0x22324F)))
            .padding(.horizontal, 8)
        }
    }
}

/// 対象区間を紺、使った時間を白、対象外（フリータイムなど）を灰色で描く横長のバー。
/// 一番長く使わなかった時間帯は枠で囲み、上に「最長 2:41」と出す。
struct TimelineBar: View {
    let timeline: DayTimeline

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                if let longest = timeline.longest {
                    let x = timeline.position(of: longest.start) * width
                    let w = max((timeline.position(of: longest.end) - timeline.position(of: longest.start)) * width, 1)
                    Text("最長 \(DurationFormat.hm(longest.duration))")
                        .font(.caption2)
                        .foregroundStyle(Theme.accentBright)
                        .fixedSize()
                        .frame(width: max(w, 60))
                        .offset(x: min(max(x + w / 2 - max(w, 60) / 2, 0), width - max(w, 60)))
                }

                ZStack(alignment: .leading) {
                    // 対象外の時間（区間と区間のあいだ）を灰色で敷き、その上に区間を紺で重ねる
                    Rectangle().fill(Color(hex: 0x232836))
                    ForEach(Array(timeline.parts.enumerated()), id: \.offset) { _, part in
                        segment(from: part.range.start, to: part.range.end, width: width, color: Theme.accent)
                    }
                    ForEach(Array(timeline.uses.enumerated()), id: \.offset) { _, use in
                        segment(from: use.start, to: use.end, width: width, color: Theme.textPrimary, minWidth: 2)
                    }
                    if let longest = timeline.longest {
                        let x = timeline.position(of: longest.start) * width
                        let w = (timeline.position(of: longest.end) - timeline.position(of: longest.start)) * width
                        Rectangle()
                            .strokeBorder(Color(hex: 0xA9C0EA), lineWidth: 2)
                            .frame(width: max(w, 2))
                            .offset(x: x)
                    }
                }
                .frame(height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .offset(y: 20)

                ForEach(Array(ticks.enumerated()), id: \.offset) { _, tick in
                    Text(tick, format: .dateTime.hour().minute())
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize()
                        .frame(width: 40)
                        .offset(x: min(max(timeline.position(of: tick) * width - 20, 0), width - 40), y: 54)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func segment(from start: Date, to end: Date, width: CGFloat, color: Color, minWidth: CGFloat = 0) -> some View {
        let x = timeline.position(of: start) * width
        let w = max((timeline.position(of: end) - timeline.position(of: start)) * width, minWidth)
        return Rectangle().fill(color).frame(width: w).offset(x: x)
    }

    /// 始まり・終わり・その間の区切りの良い時刻
    private var ticks: [Date] {
        guard let span = timeline.span else { return [] }
        var result = [span.start]
        let calendar = Calendar.current
        let mid = span.start.addingTimeInterval(span.duration / 2)
        if let rounded = calendar.date(bySetting: .minute, value: 0, of: mid),
           rounded > span.start.addingTimeInterval(3600), rounded < span.end.addingTimeInterval(-3600) {
            result.append(rounded)
        }
        result.append(span.end)
        return result
    }

    private var accessibilityText: Text {
        let uses = timeline.uses
            .map { $0.start.formatted(date: .omitted, time: .shortened) }
            .joined(separator: "、")
        if uses.isEmpty { return Text("使用なし") }
        return Text("使い始めた時刻：\(uses)")
    }
}
