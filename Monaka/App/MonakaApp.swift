import SwiftData
import SwiftUI

@main
struct MonakaApp: App {
    @AppStorage("monaka.didOnboard") private var didOnboard = false
    @State private var pro: ProStore

    init() {
        #if DEBUG
        // スクリーンショット用の見本データ（起動引数 -MonakaDemo / -MonakaDemoFree のときだけ）
        DemoData.seedIfRequested()
        #endif
        _pro = State(initialValue: ProStore())
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if didOnboard {
                    RootView()
                } else {
                    OnboardingView { didOnboard = true }
                }
            }
            // ライト・ダークどちらの設定でも同じ「静寂」の雰囲気にする
            .preferredColorScheme(.dark)
            .tint(Theme.accentBright)
            .environment(pro)
        }
        .modelContainer(DailyStore.container)
    }
}
