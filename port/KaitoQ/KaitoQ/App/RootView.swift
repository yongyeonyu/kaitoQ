import SwiftUI

enum AppRoute {
    case title
    case scenarioSelect
    case game(scenarioIndex: Int, snapshot: GameSnapshot?)
}

/// 화면 전환(타이틀 → 수사 파일 선택 → 게임 → 엔딩/게임오버 → 타이틀).
struct RootView: View {
    @EnvironmentObject var audio: AudioEngine
    @State private var route: AppRoute = .title
    @State private var gameToken = UUID()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch route {
            case .title:
                TitleView(
                    onNewGame: { route = .scenarioSelect },
                    onContinue: { _, saved in
                        gameToken = UUID()
                        route = .game(scenarioIndex: saved.scenarioIndex, snapshot: saved.state)
                    }
                )
            case .scenarioSelect:
                ScenarioSelectView(
                    onStart: { idx in
                        gameToken = UUID()
                        route = .game(scenarioIndex: idx, snapshot: nil)
                    },
                    onBack: { route = .title }
                )
            case .game(let idx, let snap):
                GameView(
                    scenarioIndex: idx,
                    snapshot: snap,
                    onExitToTitle: { route = .title },
                    onRetry: {
                        gameToken = UUID()
                        route = .game(scenarioIndex: idx, snapshot: nil)
                    },
                    onHiddenAllScenarios: {
                        gameToken = UUID()
                        route = .game(scenarioIndex: max(GameLibrary.shared.scenarios.count - 1, 0), snapshot: nil)
                    }
                )
                .id(gameToken)
            }
        }
        .onAppear {
            audio.playBGM("TITLE")
            if let ic = ProcessInfo.processInfo.environment["KAITOQ_ICON"] {
                let wantRetro = ic == "retro"
                // 앱이 active 상태가 된 뒤에 호출해야 시뮬레이터에서 3072(cancelled) 오류가 나지 않는다.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    AppIconSwitcher.setRetro(wantRetro)
                }
            }
            applyDebugRouteIfNeeded()
        }
    }

    /// 시뮬레이터 검증용: KAITOQ_DEBUG=select|game|victory|defeat|play + KAITOQ_SCENARIO=n
    private func applyDebugRouteIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard let dbg = env["KAITOQ_DEBUG"] else { return }
        let idx = env["KAITOQ_SCENARIO"].flatMap { Int($0) } ?? 0
        switch dbg {
        case "audiotest":
            print("[AudioTest] begin")
            _ = audio.runSelfTest()
            print("[AudioTest] end")
        case "balancesim":
            let runs = env["KAITOQ_SIMRUNS"].flatMap { Int($0) } ?? 10
            print("[BalanceSim] begin runs=\(runs)")
            let configs = (env["KAITOQ_SIM_CONFIGS"] ?? "").split(separator: ";").map(String.init)
            _ = BalanceSim.runAll(runs: runs, configs: configs)
            print("[BalanceSim] end")
        case "select":
            route = .scenarioSelect
        case "game", "victory", "defeat", "play", "street", "nodes", "save", "events", "info", "dosave", "zoom", "zoom2", "checkpoint", "menu", "board", "help", "picker", "squad", "squadclose", "transit", "lifetime", "dead", "route", "gallery", "feature", "about", "strings", "dialogs", "linknum", "qface", "keys", "card", "balloon", "export", "origending", "staffcost", "hidden", "fatigue", "refuse", "banter":
            route = .game(scenarioIndex: idx, snapshot: nil)
        default:
            break
        }
    }
}
