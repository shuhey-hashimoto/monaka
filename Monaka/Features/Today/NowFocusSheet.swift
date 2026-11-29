import SwiftUI

/// 今すぐ集中（BR-51）を始めるシート（デザイン「今すぐ集中」）。
struct NowFocusSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 選んだ長さ（分）。nil のときは終了時刻で決める
    @State private var minutes: Int? = 90
    @State private var customEnd = Date().addingTimeInterval(90 * 60)
    @State private var errorMessage: String?
    @State private var now = Date()

    private var requestedMinutes: Int {
        if let minutes { return minutes }
        return max(Int(customEnd.timeIntervalSince(now) / 60), 0)
    }

    private var plannedEnd: Date? {
        NowFocusController.plannedEnd(minutes: requestedMinutes, now: now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Label("今すぐ集中", systemImage: "bolt.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("時間割とは別に、今から集中タイムを始めます。記録は今日の未使用時間に加わります。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                ForEach(NowFocus.durations, id: \.self) { value in
                    durationButton(value)
                }
            }

            HStack {
                Toggle(isOn: Binding(
                    get: { minutes == nil },
                    set: { useEnd in
                        if useEnd {
                            customEnd = now.addingTimeInterval(TimeInterval((minutes ?? 90) * 60))
                            minutes = nil
                        } else {
                            minutes = 90
                        }
                    }
                )) {
                    Text("終了時刻で決める")
                        .font(.subheadline)
                        .foregroundStyle(Color(hex: 0xC9D4EC))
                }
            }
            if minutes == nil {
                DatePicker("終了時刻", selection: $customEnd, in: now..., displayedComponents: .hourAndMinute)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
            }

            HStack(alignment: .firstTextBaseline) {
                Text("終了")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if let end = plannedEnd {
                    Text(end, format: .dateTime.hour().minute())
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text("（いまから \(DurationFormat.hm(end.timeIntervalSince(now)))）")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    Text("始められません")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(hex: 0x0E1117), in: RoundedRectangle(cornerRadius: 12))

            if let note = clipNote {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Button {
                start()
            } label: {
                Text("集中を始める")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 54)
            }
            .foregroundStyle(.white)
            .background(Theme.accent.opacity(plannedEnd == nil ? 0.4 : 1), in: RoundedRectangle(cornerRadius: 14))
            .disabled(plannedEnd == nil)

            Text("途中でやめるときは、今日画面の「終了する」から。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
        }
        .padding(24)
        .onAppear { now = Date() }
    }

    /// 次の集中タイムや日付の変わり目で短くなるときの説明
    private var clipNote: String? {
        guard let end = plannedEnd else {
            return String(localized: "次の集中タイムや日付の変わり目まで15分に満たないため、始められません。")
        }
        let requested = now.addingTimeInterval(TimeInterval(requestedMinutes * 60))
        guard end < NowFocus.floorToMinute(requested) else { return nil }
        return String(localized: "次の集中タイムや日付の変わり目の手前で終わります。")
    }

    private func durationButton(_ value: Int) -> some View {
        let isOn = minutes == value
        return Button {
            minutes = value
        } label: {
            VStack(spacing: 2) {
                Text(value >= 120 ? DurationFormat.hm(value) : String(value))
                    .font(.title3.weight(.medium))
                    .monospacedDigit()
                Text(value >= 120 ? "時間" : "分")
                    .font(.caption2)
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(isOn ? Theme.textPrimary : Color(hex: 0xC9D4EC))
            .background(isOn ? Color(hex: 0x16213A) : .clear, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(isOn ? Theme.accent : Theme.border))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func start() {
        do {
            try NowFocusController.start(minutes: requestedMinutes, now: Date())
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
