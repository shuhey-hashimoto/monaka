import SwiftUI

/// Pro版の購入画面（デザイン「Pro版の購入」）。
struct ProPurchaseView: View {
    @Environment(ProStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private struct Feature: Identifiable {
        let id: Int
        let icon: String
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
    }

    private let features: [Feature] = [
        Feature(id: 0, icon: "calendar", title: "年間カレンダー", detail: "1年分の目標達成を、1枚で見渡せます"),
        Feature(id: 1, icon: "bolt", title: "今すぐ集中", detail: "時間割とは別に、ボタン1つで集中タイムを始められます"),
        Feature(id: 2, icon: "waveform.path", title: "履歴の詳細", detail: "1日のタイムラインと、使った時刻・長さの一覧"),
        Feature(id: 3, icon: "chart.bar", title: "全期間の履歴と月の分析", detail: "直近7日より前の記録も、月ごとに振り返れます"),
        Feature(id: 4, icon: "square.grid.2x2", title: "ウィジェットを追加", detail: "ホーム画面の中・大、ロック画面の丸"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body)
                        .frame(width: 44, height: 44)
                }
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("閉じる")
            }
            .padding(.top, 8)

            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 14) {
                        Image("AppIconImage")
                            .resizable()
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(spacing: 6) {
                            (Text("MONAKA ").fontWeight(.light).tracking(3)
                                + Text("Pro").fontWeight(.semibold).foregroundStyle(Theme.accentBright))
                                .font(.system(size: 26))
                                .foregroundStyle(Theme.textPrimary)
                            Text("続けた記録を、もっと深く振り返る。")
                                .font(.subheadline)
                                .foregroundStyle(Color(hex: 0xC9D4EC))
                        }
                    }

                    VStack(spacing: 0) {
                        ForEach(features) { feature in
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: feature.icon)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Theme.accentBright)
                                    .frame(width: 32, height: 32)
                                    .background(Color(hex: 0x16213A), in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(feature.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text(feature.detail)
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .overlay(alignment: .bottom) {
                                if feature.id != features.count - 1 {
                                    Rectangle().fill(Theme.border).frame(height: 1)
                                }
                            }
                        }
                    }
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border))
                }
                .padding(.bottom, 24)
            }

            VStack(spacing: 10) {
                if store.isPro {
                    Text("Pro版をご利用中です")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accentBright)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Color(hex: 0x16213A), in: RoundedRectangle(cornerRadius: 14))
                } else {
                    Button {
                        Task { await store.purchase() }
                    } label: {
                        Group {
                            if store.isPurchasing {
                                ProgressView().tint(.white)
                            } else if let product = store.product {
                                Text("\(product.displayPrice) で購入")
                            } else {
                                Text(store.isLoading ? "読み込み中…" : "購入する")
                            }
                        }
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 54)
                    }
                    .foregroundStyle(.white)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
                    .disabled(store.isPurchasing)

                    Text("買い切りです。月額の料金はかかりません。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                if let message = store.message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button("購入を復元") {
                    Task { await store.restore() }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.accentBright)
                .frame(minHeight: 44)
                .disabled(store.isPurchasing)
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 24)
        .background(Theme.background)
        .task { await store.load() }
        .onAppear { store.message = nil }
    }
}

extension View {
    /// Pro版の購入画面をシートで出す。
    func proSheet(isPresented: Binding<Bool>) -> some View {
        sheet(isPresented: isPresented) {
            ProPurchaseView()
                .presentationBackground(Theme.background)
        }
    }
}

/// 無料版で Pro の項目に出す「鍵 Pro」。
struct ProLockLabel: View {
    var body: some View {
        Label("Pro", systemImage: "lock")
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
            .labelStyle(.titleAndIcon)
    }
}

#Preview {
    ProPurchaseView()
        .environment(ProStore())
}
