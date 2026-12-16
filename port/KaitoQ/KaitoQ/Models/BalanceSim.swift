import Foundation

/// 밸런스 검증용 헤드리스 자동 플레이.
/// 실제 `GameModel`의 규칙·이벤트·AI를 그대로 구동해 "5일 제한 안에 승리 가능한가"를 반복 측정한다.
/// (시뮬레이터 디버그 훅 KAITOQ_DEBUG=balancesim 에서 실행)
struct SimOutcome {
    let win: Bool
    let elapsedMinutes: Int
    let crimes: Int
    let hideoutFound: Bool
    let detail: String
}

@MainActor
extension GameModel {

    /// 휴리스틱 자동 플레이 한 판.
    func debugAutoPlay(maxSteps: Int = 3200) -> SimOutcome {
        var step = 0
        while phase == .playing && step < maxSteps {
            step += 1
            drainEvents()
            if phase != .playing { break }

            for i in staff.indices {
                if phase != .playing || activeEvent != nil { break }
                guard staff[i].status == 0 else { continue }
                let s = staff[i]

                // 1) 체력 관리
                if s.stamina < 35 { commandRest(i); continue }
                // 2) 눈앞의 [Q] 체포
                if s.node == thief.node && (thief.visible || hideoutFound) { commandArrest(i); continue }
                // 3) 눈앞의 부하 검거
                if underlings.contains(where: { !$0.captured && $0.node == s.node }) { commandArrest(i); continue }
                // 4) 연행한 부하 취조 → 아지트 자백
                if s.hasUnderling { commandInterrogate(i); continue }

                let qKnown = thief.visible || hideoutFound
                if qKnown {
                    // [Q]가 보이면 전원이 현재 위치로 집결해 체포 시도
                    if s.node != thief.node {
                        commandMove(i, to: thief.node)
                        if staff[i].status == 0 && staff[i].node != thief.node { commandInvestigate(i) }
                    } else {
                        commandArrest(i)
                    }
                    continue
                }

                // [Q]가 보이지 않는 단계(탐지기 교란·소진 또는 아지트 미발견)
                if s.node == scenario.hideoutNode { commandSearchHideout(i); continue }
                if i == 0 {
                    // 추격조: 마지막 목격 지점으로 이동해 탐문
                    if s.node != thief.lastKnownNode {
                        commandMove(i, to: thief.lastKnownNode)
                        if staff[i].status == 0 { commandInvestigate(i) }
                    } else {
                        commandInvestigate(i)
                    }
                } else if i % 2 == 1 {
                    // 탐문조: 현 위치에서 탐문(체포·부하 검거·아지트 발견 확률)
                    commandInvestigate(i)
                } else {
                    // 탐색조: 박물관·호텔·아지트를 순회하며 탐문/수색
                    let pool = scenario.museumNodes + [scenario.hotelNode, scenario.hideoutNode]
                    let t = pool.randomElement() ?? scenario.hideoutNode
                    if t != staff[i].node { commandMove(i, to: t) }
                    if staff[i].status == 0 { commandInvestigate(i) }
                }
            }

            drainEvents()
            if phase != .playing { break }
            advance(minutes: 10)
        }
        drainEvents()
        return SimOutcome(win: phase == .victory,
                          elapsedMinutes: elapsedMinutes,
                          crimes: crimes,
                          hideoutFound: hideoutFound,
                          detail: phase == .victory ? "검거: \(arrestCredit ?? "-")"
                                                    : (defeatTitle ?? "미종료") + " — " + (defeatMessage ?? ""))
    }

    private func drainEvents() {
        var guardCount = 0
        while activeEvent != nil && guardCount < 80 {
            dismissEvent()
            guardCount += 1
        }
    }
}

@MainActor
enum BalanceSim {
    static func resetDefaults() {
        GameModel.Rules.thiefHopMinutes = 75
        GameModel.Rules.thiefStartDwell = 60
        GameModel.Rules.thiefTargetDwell = 150...240
        GameModel.Rules.thiefIdleDwell = 60...120
        GameModel.Rules.detectorJamChance = 0.22
        GameModel.Rules.detectorJamMinutes = 45...120
        GameModel.Rules.arrestBaseChance = 0.58
        GameModel.Rules.startJamMinutes = 0...0
        GameModel.Rules.balloonEscapeChance = 0.35
    }

    /// "hop=30,dwelllo=60,dwellhi=120,jam=0.35,jamlo=60,jamhi=180,arrest=0.5,start=60" 형식의 튜닝값 적용.
    static func apply(config: String) {
        for part in config.split(separator: ",") {
            let kv = part.split(separator: "=")
            guard kv.count == 2, let v = Double(kv[1]) else { continue }
            switch kv[0] {
            case "hop": GameModel.Rules.thiefHopMinutes = v
            case "start": GameModel.Rules.thiefStartDwell = v
            case "dwelllo": GameModel.Rules.thiefTargetDwell = Int(v)...max(Int(v), GameModel.Rules.thiefTargetDwell.upperBound)
            case "dwellhi": GameModel.Rules.thiefTargetDwell = min(GameModel.Rules.thiefTargetDwell.lowerBound, Int(v))...Int(v)
            case "idlelo": GameModel.Rules.thiefIdleDwell = Int(v)...max(Int(v), GameModel.Rules.thiefIdleDwell.upperBound)
            case "idlehi": GameModel.Rules.thiefIdleDwell = min(GameModel.Rules.thiefIdleDwell.lowerBound, Int(v))...Int(v)
            case "jam": GameModel.Rules.detectorJamChance = v
            case "jamlo": GameModel.Rules.detectorJamMinutes = Int(v)...max(Int(v), GameModel.Rules.detectorJamMinutes.upperBound)
            case "jamhi": GameModel.Rules.detectorJamMinutes = min(GameModel.Rules.detectorJamMinutes.lowerBound, Int(v))...Int(v)
            case "arrest": GameModel.Rules.arrestBaseChance = v
            case "startjam": GameModel.Rules.startJamMinutes = Int(v * 0.5)...Int(v)
            case "balloon": GameModel.Rules.balloonEscapeChance = v
            default: break
            }
        }
    }

    /// 시나리오별 자동 플레이를 반복 실행하고 요약 문자열을 반환한다.
    static func run(runs: Int, scenarioIndex: Int) -> String {
        var lines: [String] = []
        let library = GameLibrary.shared
        let idx = min(max(scenarioIndex, 0), max(library.scenarios.count - 1, 0))
        let name = library.scenarios.isEmpty ? "MP??" : "[\(library.scenarios[idx].id)] \(library.scenarios[idx].title)"
        let limitDays = Double(library.timeLimit) / 86400.0
        lines.append("=== 괴도Q 밸런스 자동 시뮬레이션 ===")
        lines.append(String(format: "규칙: hop=%.0f분 dwell=%@/%@ 시작=%.0f분 jam=%.2f/시간(%@) 초기교란=%@ 체포=%.2f",
                            GameModel.Rules.thiefHopMinutes,
                            "\(GameModel.Rules.thiefTargetDwell.lowerBound)~\(GameModel.Rules.thiefTargetDwell.upperBound)",
                            "\(GameModel.Rules.thiefIdleDwell.lowerBound)~\(GameModel.Rules.thiefIdleDwell.upperBound)",
                            GameModel.Rules.thiefStartDwell,
                            GameModel.Rules.detectorJamChance,
                            "\(GameModel.Rules.detectorJamMinutes.lowerBound)~\(GameModel.Rules.detectorJamMinutes.upperBound)",
                            "\(GameModel.Rules.startJamMinutes.lowerBound)~\(GameModel.Rules.startJamMinutes.upperBound)",
                            GameModel.Rules.arrestBaseChance))
        lines.append("시나리오: \(name) · 제한 \(library.timeLimit)초(\(String(format: "%.1f", limitDays))일) · \(runs)판")
        var wins = 0
        var sumElapsed = 0
        var sumWinElapsed = 0
        var reasons: [String: Int] = [:]
        var hideoutAtWin = 0
        for r in 1...max(runs, 1) {
            let m = GameModel(scenarioIndex: idx, snapshot: nil, library: library)
            let o = m.debugAutoPlay()
            if o.win {
                wins += 1
                sumWinElapsed += o.elapsedMinutes
                if o.hideoutFound { hideoutAtWin += 1 }
                lines.append(String(format: "  #%02d 승리  경과 %@ (%d분) · 범행 %d건 · 아지트발견 %@ · %@",
                                    r, m.elapsedText, o.elapsedMinutes, o.crimes, o.hideoutFound ? "Y" : "N", o.detail))
            } else {
                let key = o.detail.components(separatedBy: " — ").first ?? o.detail
                reasons[key, default: 0] += 1
                lines.append(String(format: "  #%02d 패배  경과 %@ (%d분) · 범행 %d건 · 아지트발견 %@ · %@",
                                    r, m.elapsedText, o.elapsedMinutes, o.crimes, o.hideoutFound ? "Y" : "N", o.detail))
            }
            sumElapsed += o.elapsedMinutes
        }
        let n = max(runs, 1)
        lines.append("--- 요약 ---")
        lines.append(String(format: "승리 %d/%d (%.0f%%) · 평균 경과 %.1f시간(%.2f일) · 승리 시 평균 %.1f시간(%.2f일) · 승리 중 아지트 발견 %d",
                            wins, n, Double(wins) / Double(n) * 100,
                            Double(sumElapsed) / Double(n) / 60.0, Double(sumElapsed) / Double(n) / 1440.0,
                            wins > 0 ? Double(sumWinElapsed) / Double(wins) / 60.0 : 0,
                            wins > 0 ? Double(sumWinElapsed) / Double(wins) / 1440.0 : 0,
                            hideoutAtWin))
        for (k, v) in reasons.sorted(by: { $0.value > $1.value }) {
            lines.append("  패배 사유 — \(k): \(v)")
        }
        return lines.joined(separator: "\n")
    }

    /// 전체 시나리오 실행 후 Documents/balance_sim.txt 에 저장.
    /// configs가 비어 있지 않으면 각 설정을 적용해 순차 비교한다.
    static func runAll(runs: Int, configs: [String] = []) -> String {
        let library = GameLibrary.shared
        var out: [String] = []
        let list = configs.isEmpty ? [""] : configs
        for cfg in list {
            resetDefaults()
            if !cfg.isEmpty {
                apply(config: cfg)
                out.append("########## CONFIG: \(cfg) ##########")
            }
            for i in library.scenarios.indices {
                out.append(run(runs: runs, scenarioIndex: i))
                out.append("")
            }
        }
        let text = out.joined(separator: "\n")
        print(text)
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? text.write(to: base.appendingPathComponent("balance_sim.txt"), atomically: true, encoding: .utf8)
        return text
    }
}
