import Foundation
import Observation
import StoreKit
import WidgetKit

/// Pro版の購入と確認（業務要件定義書 5.6 / BR-54）。StoreKit 2 の買い切り（非消耗型）。
///
/// App Store Connect の非消耗型アプリ内課金「Monaka Pro」（製品ID monaka.pro）。製品IDはあとから変えられない。
@MainActor
@Observable
final class ProStore {
    static let productID = "monaka.pro"

    /// 前回確認した結果から始め、StoreKit で確かめ直す（通信できなくても前回の状態で使える）。
    private(set) var isPro: Bool = ProStatus.isPro
    private(set) var product: Product?
    private(set) var isLoading = false
    private(set) var isPurchasing = false
    var message: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        // 別の端末での購入、払い戻し、承認待ちだった購入の完了などを受け取る
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.refreshEntitlement()
            }
        }
        Task { await load() }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        if product == nil {
            product = try? await Product.products(for: [Self.productID]).first
        }
        await refreshEntitlement()
    }

    func refreshEntitlement() async {
        #if DEBUG
        if let demo = DemoData.proOverride {
            setPro(demo)
            return
        }
        #endif
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        setPro(owned)
    }

    func purchase() async {
        guard let product else {
            message = String(localized: "購入の情報を読み込めませんでした。通信できる場所でもう一度お試しください。")
            await load()
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    setPro(true)
                } else {
                    message = String(localized: "購入を確認できませんでした。「購入を復元」をお試しください。")
                }
            case .pending:
                message = String(localized: "購入の承認待ちです。承認されると Pro 版が使えるようになります。")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = String(localized: "購入できませんでした。時間をおいてもう一度お試しください。")
        }
    }

    func restore() async {
        isPurchasing = true
        defer { isPurchasing = false }
        try? await AppStore.sync()
        await refreshEntitlement()
        message = isPro
            ? String(localized: "購入を復元しました。")
            : String(localized: "復元できる購入が見つかりませんでした。")
    }

    private func setPro(_ value: Bool) {
        guard isPro != value || ProStatus.isPro != value else { return }
        isPro = value
        ProStatus.isPro = value
        WidgetCenter.shared.reloadAllTimelines()
    }
}
