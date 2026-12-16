import Foundation
import SwiftUI
import Combine

// MARK: - 상태 모델

enum GamePhase: Equatable {
    case playing
    case victory
    case defeat
}

enum InfoOverlay: Equatable {
    case detector
    case mapInfo
    case hideout
    case about
    case credits
    case hotel
    case museum
}

enum SaveLoadMode: Equatable {
    case save
    case load
}

struct StaffState: Codable, Identifiable {
    var id: Int
    var node: Int            // 마지막으로 도착한 거점
    var status: Int          // 0 대기중, 1 이동중, 2 휴식중, 3 탐문수사중, 4 아지트 수색중, 5 취조중, 6 구속중(연행), 7 검문소 설치중
    var stamina: Double      // 0...100
    var dest: Int?
    var path: [Int]          // 현재 거점 이후에 통과할 거점들
    var travelTotal: Double
    var travelDone: Double
    var actionTotal: Double
    var actionDone: Double
    var hasUnderling: Bool
    var underlingName: String?
    var checkpointDirection: Int? = nil   // 검문소 설치 시 지정한 방향(0 북 ... 7 북서)
}

/// 형사 자율 발언(원작 ability3: 하품 임계 yawnCount, 탐문 확률 tipRate, 취조 자백 확률 confessRate).
struct StaffRemark: Equatable {
    let staff: Int
    let text: String
    let yawn: Bool
    let atMinute: Int
}

struct ThiefState: Codable {
    var node: Int
    var target: Int
    var path: [Int]
    var stepTimer: Double
    var dwell: Double
    var lastKnownNode: Int
    var visible: Bool
    var prevNode: Int? = nil              // 직전 거점(검문소 진입 방향 판정용)
}

/// 경찰대 검문소 유닛. 형사가 방향을 지정해 설치 명령을 내리면 경찰대가 경찰서에서 출동한다.
struct CheckpointState: Codable {
    var node: Int              // 검문소가 설치된 거점
    var direction: Int         // 0 북, 1 북동, 2 동, 3 남동, 4 남, 5 남서, 6 서, 7 북서
    var placedAt: Int          // 설치 완료 시각(게임 분)
    var phase: Int             // 1 경찰대 이동중, 2 검문중, 3 복귀중
    var squadNode: Int         // 경찰대 현재 거점(이동중에는 마지막 통과 거점)
    var squadPath: [Int]
    var squadTravelTotal: Double
    var squadTravelDone: Double
    var activeAt: Int          // 검문 개시 시각
    var closeAt: Int           // 자동 폐쇄 시각
    var expectedReturnAt: Int  // 경찰서 복귀 예정 시각(초과 시 미도착 보고)
    var underlingName: String? // 검문 중 체포한 [Q]의 부하(연행)
}

/// 발신기·탐지기 수명, 대중교통 운행, 검문소 등 원작 메커니즘의 지속 상태.
struct MechanicsState: Codable {
    var checkpoint: CheckpointState? = nil
    var transmitterDead: Bool = false
    var detectorDead: Bool = false
    var subwayRunning: Bool = false
    var ferryRunning: Bool = false
    var warned: [String] = []
    var arrestFailures: Int = 0
    var bossTick: Int = 0
}

struct UnderlingState: Codable, Identifiable {
    var id: Int
    var name: String
    var node: Int
    var captured: Bool
    var interrogated: Bool
    var moveTimer: Double
}

struct GameEvent: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var image: String?
    var message: String
    var button: String = "알았다"
    var focus: Int? = nil
    var sfx: String? = nil
    var bgm: String? = nil

    static func == (a: GameEvent, b: GameEvent) -> Bool { a.id == b.id }
}

struct GameSnapshot: Codable {
    var scenarioIndex: Int
    var remainingSeconds: Int
    var speedIndex: Int
    var staff: [StaffState]
    var thief: ThiefState
    var underlings: [UnderlingState]
    var hideoutFound: Bool
    var jamUntil: Int
    var elapsedMinutes: Int
    var crimes: Int
    var log: [String]
    var selectedStaff: Int
    var mechanics: MechanicsState? = nil
    var arrestCredit: String? = nil
}

// MARK: - 게임 엔진

/// 원작 `CGameDoc`(수사 진행·형사 지휘·괴도Q 추적)을 네이티브로 재구현한 핵심 모델.
/// 규칙 상수는 모두 `Rules`에 모아 두어 이후 밸런스 수정이 쉽도록 구성했다.
@MainActor
final class GameModel: ObservableObject {

    // MARK: 규칙 상수
    struct Rules {
        static let investigateMinutes: Double = 45      // 탐문수사 소요(게임 분)
        static let searchMinutes: Double = 60           // 아지트 수색 소요
        static let interrogateMinutes: Double = 90      // 취조 소요
        static let investigateStamina: Double = 6
        static let searchStamina: Double = 5
        static let interrogateStamina: Double = 4
        static let restRecoverPerMinute: Double = 0.34  // 휴식 시 분당 체력 회복
        static var thiefHopMinutes: Double = 75         // 괴도Q가 간선 1개를 건너는 시간(밸런스 튜닝 대상)
        static var thiefStartDwell: Double = 60         // 개시 직후 [Q]가 머무는 시간
        static var thiefTargetDwell: ClosedRange<Int> = 150...240   // 범행지 도착 후 체류
        static var thiefIdleDwell: ClosedRange<Int> = 60...120      // 이미 목적지에 있을 때
        static let travelMinutesPerPixel: Double = 0.12 // 형사 이동: 지도 1px 당 게임 분(180px ≈ 22분)
        static let underlingMoveInterval: ClosedRange<Int> = 150...240
        static var detectorJamChance: Double = 0.22     // 시간당 탐지기 실종 확률
        static var detectorJamMinutes: ClosedRange<Int> = 45...120
        static var startJamMinutes: ClosedRange<Int> = 0...0   // 개시 직후 탐지기 초기 교란(0...0 = 없음)
        static let fatigueWarnThreshold: Double = 25
        static let minStaminaToAct: Double = 8
        static let minStaminaToInvestigate: Double = 12
        static var arrestBaseChance: Double = 0.58       // 단독 체포 성공 기본 확률
        static let arrestPerExtraStaff: Double = 0.14    // 같은 거점의 대기 형사 1명당 가산
        static let arrestPerInsight: Double = 0.035      // 형사 예감 1당 가산
        static let arrestStaminaCost: Double = 6         // 체포 실패 시 소모 체력
        static let checkpointBaseChance: Double = 0.50   // 검문소 검문 성공 기본 확률
        static let checkpointPerInsight: Double = 0.07   // 검문 성공 예감 가산
        static let checkpointStaminaCost: Double = 18    // 검문소 파괴 시 소모 체력
        static var balloonEscapeChance: Double = 0.35    // 같은 거점에 형사가 있을 때 기구 도주 확률
        static let residentReportInterval: ClosedRange<Int> = 240...420  // 주민신고 주기(게임 분)

        // MARK: 원작 메커니즘 (문자열 근거 + 캘리브레이션 상수)
        // 발신기: 행동개시 0시에 전시관 중요전시품에 전원 투입, 수명 소진 시 탐지 불능(아지트 발견 전까지)
        static let transmitterLifetimeMinutes = 2880    // 발신기 수명 48시간(2일)
        static let transmitterWarnMinutes = 240         // 만료 4시간 전 경고
        // 탐지기: 누적 전지 수명. 50%·75%·90%에서 경고, 소진 시 탐지 불능
        static let detectorLifetimeMinutes = 4320       // 탐지기 전지 수명 72시간(3일)
        // 대중교통 운행 시간(하루 중 분). 0시 행동개시 시점에는 운행 종료 상태
        static let subwayOpenMinute = 5 * 60            // 전철·지하철 05:00 개시
        static let subwayCloseMinute = 24 * 60          // 24:00 종료
        static let ferryOpenMinute = 6 * 60             // 선박 06:00 개시
        static let ferryCloseMinute = 20 * 60           // 20:00 종료
        // 검문소 / 경찰대
        static let checkpointSetupMinutes = 30          // 형사가 검문소를 설치하는 시간
        static let checkpointDurationMinutes = 480      // 경찰대 검문 유지 시간(8시간) 후 자동 폐쇄·복귀
        static let checkpointGraceMinutes = 90          // 복귀 예정 시각 초과 허용(초과 시 미도착 보고)
        static let squadSpeedFactor = 0.9               // 경찰대 이동 속도 보정(형사 대비)
        static let squadCheckChanceMatched: Double = 0.72   // 지정 방향으로 진입 시 검문 성공 확률
        static let squadCheckChanceMismatch: Double = 0.32  // 다른 방향으로 진입 시 검문 성공 확률
        static let squadUnderlingChance: Double = 0.65      // 검문 실패 시 동행 부하 연행 확률
        static let bossReportInterval: Int = 480        // 서장 보고 주기(게임 분)
        static let exitEscapeDwell: ClosedRange<Int> = 45...90  // 출구 도달 후 도주까지 대기
    }

    // MARK: 불변 데이터
    let library: GameLibrary
    let scenarioIndex: Int
    let scenario: Scenario
    let timeLimit: Int
    private let nodeByIndex: [Int: ScenarioNode]
    /// 인접 리스트. cost는 경로 폴리라인(없으면 직선) 길이(px), linkId는 DET 연결 번호다.
    /// 링크 번호로 DET 링크 레코드의 클래스(도로/다리/전철/배)를 찾아 형사별 비용을 적용한다.
    private let adjacency: [Int: [(to: Int, linkId: Int, cost: Int)]]
    /// DET 연결 번호 -> 간선 클래스(0x301/0x402/0x404/0x408).
    private let linkClassById: [Int: Int]

    // MARK: 진행 상태
    @Published var remainingSeconds: Int
    @Published var elapsedMinutes: Int = 0
    @Published var speedIndex: Int
    @Published var staff: [StaffState]
    @Published var thief: ThiefState
    @Published var underlings: [UnderlingState]
    @Published var hideoutFound: Bool = false
    @Published var jamUntil: Int = -1
    @Published var crimes: Int = 0
    @Published var selectedStaff: Int = 0
    @Published var phase: GamePhase = .playing
    @Published var log: [String] = []
    @Published var mech = MechanicsState()
    @Published var arrestCredit: String? = nil
    @Published var defeatMessage: String? = nil
    @Published var defeatTitle: String? = nil

    // MARK: UI 상태
    @Published var events: [GameEvent] = []
    @Published var activeEvent: GameEvent? = nil
    @Published var notice: String? = nil
    @Published var focusNode: Int? = nil
    @Published var focusTick: Int = 0
    @Published var showBoard: Bool = true
    @Published var showStreetMenu: Bool = false
    @Published var showStaffCard: Bool = true
    @Published var showNodeList: Bool = false
    @Published var showSaveLoad: SaveLoadMode? = nil
    @Published var showInfo: InfoOverlay? = nil
    @Published var showCheckpointPicker: Bool = false
    @Published var showFeatureMenu: Bool = false
    @Published var showLinkNumbers: Bool = false   // 원작 [기능] 연결 번호 표시
    @Published var qFaceMarker: Bool = false       // 원작 명령 32784 '괴도 표시 바꿈'(Ctrl+Q): Q 마커를 얼굴 아이콘으로 표시
    /// 화면 확대(핀치/버튼) 상태. 확대 중에는 지도 자체 드래그 대신 화면 팬 제스처가 동작한다.
    @Published var screenZoomed: Bool = false
    /// 형사 자율 발언 버블(원작 seg11:0x713e/0x25bb: 말걸기 확률·표시시간·하품 임계).
    @Published var staffRemark: StaffRemark? = nil
    /// 원작 형사 피로 게이지(ms, 0...idleMs=timer3[0])와 연속 대기 틱 수 (CStaff 0xc36 / 0xc42).
    private var staffFatigue: [Double] = []
    private var staffIdleTicks: [Int] = []
    /// 하품 표시 상태(원작 0xc3e=1·0xc40=-1). 피로 레벨이 5 미만으로 내려가면 해제된다.
    private var staffYawned: [Bool] = []
    /// 5700 컨디션 대사의 등급·변형(형사별로 등급이 바뀔 때만 변형을 새로 고른다 — 매 틱 문구가 뒤바뀌지 않게).
    private var staffCondTier: [Int] = []
    private var staffCondVariant: [Int] = []
    /// 원작 형사 불화 이벤트(seg11:0x8158) 굴림 버킷 — 30분에 1회.
    private var lastBanterBucket: Int = -1

    private var pendingPhase: GamePhase? = nil
    private var jamCheckTimer: Double = 60
    private var reportTimer: Double = 300
    private var wasJammed: Bool = false
    private var fatigueWarnTimers: [Double]
    private var noticeWork: DispatchWorkItem?
    private var timer: AnyCancellable?

    // MARK: 초기화

    init(scenarioIndex: Int, snapshot: GameSnapshot? = nil, library: GameLibrary = .shared) {
        self.library = library
        let idx = min(max(scenarioIndex, 0), max(library.scenarios.count - 1, 0))
        self.scenarioIndex = idx
        let sc: Scenario
        if library.scenarios.isEmpty {
            sc = Scenario(id: "MP01", title: "D동의 공방전", synopsis: "", map: "MP01", policeNode: 0, hotelNode: 0,
                          museumNodes: [], exitNodes: [], hideoutNode: 0, qStartNode: 0, underlingNodes: [],
                          nodeCount: 0, nodes: [], routes: nil, terrain: nil, linkClasses: nil)
        } else {
            sc = library.scenarios[idx]
        }
        self.scenario = sc
        self.timeLimit = library.timeLimit
        var map: [Int: ScenarioNode] = [:]
        for n in sc.nodes { map[n.idx] = n }
        self.nodeByIndex = map
        var adj: [Int: [(to: Int, linkId: Int, cost: Int)]] = [:]
        var clsById: [Int: Int] = [:]
        for (k, v) in sc.linkClasses ?? [:] { if let id = Int(k) { clsById[id] = v } }
        let routeTable = sc.routes ?? [:]
        for n in sc.nodes {
            adj[n.idx] = n.links.compactMap { l in
                guard l.count >= 2, let other = map[l[0]] else { return nil }
                let d = hypot(Double(n.x - other.x), Double(n.y - other.y))
                var cost = max(1, Int(d.rounded()))
                // 원작 경로 폴리라인이 있으면 실제 도로 길이를 이동 거리로 쓴다.
                if let r = routeTable["\(n.idx)-\(l[0])"], r.count >= 2 {
                    var len = 0.0
                    for k in 0..<(r.count - 1) {
                        len += hypot(Double(r[k][0] - r[k + 1][0]), Double(r[k][1] - r[k + 1][1]))
                    }
                    if len >= 1 { cost = Int(len.rounded()) }
                }
                return (to: l[0], linkId: l[1], cost: cost)
            }
        }
        self.adjacency = adj
        self.linkClassById = clsById

        if let snap = snapshot {
            remainingSeconds = snap.remainingSeconds
            elapsedMinutes = snap.elapsedMinutes
            speedIndex = min(max(snap.speedIndex, 0), max(library.data.speedMultipliers.count - 1, 0))
            staff = snap.staff
            staffFatigue = Array(repeating: 0, count: snap.staff.count)
            staffIdleTicks = Array(repeating: 0, count: snap.staff.count)
            staffYawned = Array(repeating: false, count: snap.staff.count)
            staffRemark = nil
            thief = snap.thief
            underlings = snap.underlings
            hideoutFound = snap.hideoutFound
            jamUntil = snap.jamUntil
            crimes = snap.crimes
            selectedStaff = min(max(snap.selectedStaff, 0), max(snap.staff.count - 1, 0))
            log = snap.log
            mech = snap.mechanics ?? MechanicsState()
            arrestCredit = snap.arrestCredit
            if snap.mechanics == nil {
                let m = snap.elapsedMinutes % 1440
                var mm = MechanicsState()
                mm.subwayRunning = m >= Rules.subwayOpenMinute && m < Rules.subwayCloseMinute
                mm.ferryRunning = m >= Rules.ferryOpenMinute && m < Rules.ferryCloseMinute
                mech = mm
            }
        } else {
            remainingSeconds = library.timeLimit
            elapsedMinutes = 0
            speedIndex = 2
            staff = library.data.staff.enumerated().map { i, _ in
                StaffState(id: i, node: sc.policeNode, status: 0, stamina: 100, dest: nil, path: [],
                           travelTotal: 0, travelDone: 0, actionTotal: 0, actionDone: 0,
                           hasUnderling: false, underlingName: nil)
            }
            let staffCount = library.data.staff.count
            staffFatigue = Array(repeating: 0, count: staffCount)
            staffIdleTicks = Array(repeating: 0, count: staffCount)
            staffYawned = Array(repeating: false, count: staffCount)
            staffRemark = nil
            thief = ThiefState(node: sc.qStartNode, target: sc.hideoutNode, path: [],
                               stepTimer: Rules.thiefHopMinutes, dwell: Rules.thiefStartDwell,
                               lastKnownNode: sc.qStartNode, visible: true, prevNode: sc.qStartNode)
            underlings = sc.underlingNodes.enumerated().map { i, node in
                UnderlingState(id: i, name: library.data.suspects[i % max(library.data.suspects.count, 1)],
                               node: node, captured: false, interrogated: false,
                               moveTimer: Double(90 + i * 70))
            }
            hideoutFound = false
            jamUntil = -1
            crimes = 0
            selectedStaff = 0
            log = []
            // 0시 행동개시: 전철·선박은 야간 운행 종료 상태로 출발한다.
            var m = MechanicsState()
            m.subwayRunning = false
            m.ferryRunning = false
            mech = m
        }
        fatigueWarnTimers = Array(repeating: 0, count: max(library.data.staff.count, 1))
        syncStaminaFromFatigue()
        if snapshot == nil && Rules.startJamMinutes.upperBound > 0 {
            jamUntil = Int.random(in: Rules.startJamMinutes)
            wasJammed = true
            thief.visible = false
        }
        if snapshot == nil { enqueueStartEvents() }
        focusNode = sc.policeNode
        startClock()
    }

    deinit { timer?.cancel() }

    private func enqueueStartEvents() {
        // 1) 괴도Q의 전화 (원작 6350 블록: "지금 나는 %7에 있다네" 등 변형)
        let phone = Dialogue.pick(6350, ["7": nodeLabel(scenario.qStartNode)], fallback: "[Q]가 전화를 했습니다.")
        let phoneIntro = Dialogue.message(7450, fallback: "[Q]가 전화를 했습니다.")
        enqueue("Q의 전화", image: "EVENT15", message: "\(phoneIntro)\n\(phone)", button: "받는다", sfx: "DENWA2", bgm: "DENWA")
        // 2) 0시 사건 발생 브리핑 (원작 7060 블록: 발신기 전원 가동, 행동개시 0시)
        let brief = Dialogue.pick(7060, ["5": nodeLabel(scenario.museumNodes.first ?? scenario.qStartNode)],
                                  fallback: "0시, 발신기 전원이 가동되었다! 빨리 [Q]를 체포하도록!")
        enqueue("사건 발생 — 0시", image: "EVENT01", message: brief, button: "알았다", sfx: "OPENING", bgm: "SANADA")
        // 3) 수사 지시 (원작 7070/7069/7072 블록: 발신기·탐지기 작동)
        let order = Dialogue.pick(7070, fallback: "각 전시품에 발신기를 작동시켜라! 탐지기에 연결한후 괴도Q를 추적하라!")
        enqueue("수사 개시", image: "EVENT06",
                message: order + "\n\n발신기 수명 \(formatMinutes(Rules.transmitterLifetimeMinutes)) · 탐지기 전지 \(formatMinutes(Rules.detectorLifetimeMinutes)) · 행동개시 0시.",
                button: "출발", focus: scenario.policeNode, bgm: "RHYTHM")
    }

    /// 분 단위 값을 "48시간" / "1시간 30분" 형태로 표시.
    func formatMinutes(_ m: Int) -> String {
        let mm = max(0, m)
        let h = mm / 60, r = mm % 60
        if h == 0 { return "\(r)분" }
        if r == 0 { return "\(h)시간" }
        return "\(h)시간 \(r)분"
    }

    // MARK: 시계

    private func startClock() {
        timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
    }

    private func tick() {
        guard phase == .playing, activeEvent == nil, showSaveLoad == nil, showInfo == nil else { return }
        let mults = library.data.speedMultipliers
        let mult = mults.isEmpty ? 1 : mults[min(speedIndex, mults.count - 1)]
        advance(minutes: Double(mult))
    }

    /// 게임 내 시간을 `minutes`분 진행시킨다. (디버그/테스트에서도 직접 호출 가능)
    func advance(minutes: Double) {
        guard phase == .playing, minutes > 0 else { return }
        elapsedMinutes += Int(minutes)
        remainingSeconds -= Int(minutes * 60)
        if remainingSeconds <= 0 {
            remainingSeconds = 0
            let msg = Dialogue.pick(8340, fallback: "5일이라는 시간이 이렇게 흘러서 허무하군.. 그동안 한일이.. 이렇게 허무하게 끝나는군!")
            triggerDefeat(message: msg, title: "수사 기간 만료")
            return
        }
        processTransit()
        processLifetimes()
        processStaff(minutes: minutes)
        processStaffRemarks(minutes: minutes)
        processThief(minutes: minutes)
        processUnderlings(minutes: minutes)
        processCheckpoint(minutes: minutes)
        processDetector(minutes: minutes)
        processReports(minutes: minutes)
        processFatigueWarnings(minutes: minutes)
        processBossReports(minutes: minutes)
    }

    // MARK: 시간 표시

    var day: Int { remainingSeconds / 86400 }
    var hour: Int { (remainingSeconds % 86400) / 3600 }
    var minute: Int { (remainingSeconds % 3600) / 60 }
    var second: Int { remainingSeconds % 60 }

    var remainingText: String {
        String(format: "수사를 진행할수 있는시간(남은시간): 제 %d일 %d시간 %02d분 %02d초", day, hour, minute, second)
    }

    var elapsedText: String {
        let m = elapsedMinutes
        return "제 \(m / 1440)일 \((m % 1440) / 60)시간 \((m % 60))분"
    }

    var speedName: String {
        let names = library.data.speedNames
        return names.isEmpty ? "" : names[min(speedIndex, names.count - 1)]
    }

    /// 원작 [기능 > 게임 속도] 메뉴에 표시되는 6단계 이름.
    var librarySpeedNames: [String] { library.data.speedNames }

    func cycleSpeed() {
        let count = max(library.data.speedMultipliers.count, 1)
        speedIndex = (speedIndex + 1) % count
    }

    /// 원작 [기능 > 게임 속도] 및 Ctrl+1..6 단축키: 속도 단계를 직접 지정한다.
    func setSpeed(_ idx: Int) {
        let count = max(library.data.speedMultipliers.count, 1)
        speedIndex = min(max(idx, 0), count - 1)
    }

    /// 원작 가속기 Ctrl+Shift+0..6(0x8016..0x801c) → 형사 0..6 선택.
    func shortcutSelectStaff(_ idx: Int) {
        guard idx >= 0, idx < staff.count else { return }
        selectedStaff = idx
    }

    /// 원작 가속기 Ctrl+Q(0x8010) → 명령 32784 '괴도 표시 바꿈': 지도 위 Q 마커 표시를 전환.
    func toggleQMarker() { qFaceMarker.toggle() }

    /// 원작 속도표(DET.EXE autodata 0x224: [간격 ms, 스텝]) — gamedata.json `speedTable`, 없으면 기본값.
    private var speedTableRows: [[Int]] {
        if let t = library.data.speedTable, !t.isEmpty { return t }
        return [[500, 1], [250, 1], [200, 1], [100, 1], [100, 2], [100, 4]]
    }

    /// 원작 속도표 기준 초당 업데이트(타이머 틱) 횟수 = 1000 / 간격ms.
    /// 500→2, 250→4, 200→5, 100→10 (고속·최고속도 간격 100ms이므로 초당 10회, 게임시계만 스텝 2·4로 빨라진다).
    var speedTicksPerSecond: Double {
        let rows = speedTableRows
        let i = min(max(speedIndex, 0), rows.count - 1)
        return 1000.0 / Double(max(rows[i][0], 1))
    }

    /// 이번 `advance(minutes:)` 가 진행한 게임 분에 해당하는 원작 업데이트 횟수.
    /// 원작: 업데이트 1회 = 간격ms마다 1회, 게임시계는 업데이트당 스텝(1·2·4)분 → 분당 업데이트 = (1000/간격) / 초당분.
    /// 결과: 최저속~표준2 = 게임 1분당 1업데이트, 고속 = 0.5, 최고속 = 0.25.
    private func fatigueUpdates(forMinutes minutes: Double) -> Double {
        let rows = speedTableRows
        let i = min(max(speedIndex, 0), rows.count - 1)
        let interval = Double(max(rows[i][0], 1))
        let mults = library.data.speedMultipliers
        let mult = Double(mults.isEmpty ? 1 : mults[min(i, mults.count - 1)])
        return max(0, minutes) * (1000.0 / interval) / max(mult, 1)
    }

    /// 원작 속도표(DET.EXE 0x224: 간격 ms·스텝)에 따른 현재 단계 설명.
    var speedDetail: String {
        let rows = speedTableRows
        let i = min(max(speedIndex, 0), rows.count - 1)
        let interval = rows[i][0]
        let step = rows[i].count > 1 ? rows[i][1] : 1
        let mults = library.data.speedMultipliers
        let perSec = mults.isEmpty ? 0 : mults[min(i, mults.count - 1)]
        return "간격 \(interval)ms · 스텝 \(step) → 초당 \(Int(speedTicksPerSecond.rounded()))틱 · 초당 \(perSec)분"
    }

    // MARK: 노드 / 라벨 도우미

    func node(_ idx: Int) -> ScenarioNode? { nodeByIndex[idx] }

    func nodeLabel(_ idx: Int) -> String {
        nodeByIndex[idx]?.label ?? "알 수 없는 곳"
    }

    func nodeFullLabel(_ idx: Int) -> String {
        nodeByIndex[idx]?.full ?? "알 수 없는 곳"
    }

    func edgeCost(_ a: Int, _ b: Int) -> Int? {
        adjacency[a]?.first(where: { $0.to == b })?.cost
    }

    func museumTitle(_ idx: Int) -> String {
        guard let n = nodeByIndex[idx] else { return "박물관" }
        let kind = n.kind.isEmpty ? "박물관" : n.kind
        return "\(kind) (\(n.label))"
    }

    var selectedState: StaffState { staff[min(max(selectedStaff, 0), max(staff.count - 1, 0))] }
    var selectedDef: StaffDef? {
        let defs = library.data.staff
        return defs.isEmpty ? nil : defs[min(max(selectedStaff, 0), defs.count - 1)]
    }
    var selectedName: String { selectedDef?.name ?? "형사" }

    func statusText(_ s: StaffState) -> String {
        let names = library.data.statuses
        return names.isEmpty ? "" : names[min(max(s.status, 0), names.count - 1)]
    }

    // MARK: 원작 메커니즘 — 시간·수명·대중교통

    /// 경과 초(수사 개시 0시 기준).
    var elapsedSecondsTotal: Int { max(0, timeLimit - remainingSeconds) }
    /// 수사 경과 일차(1일차 = 행동개시 0시부터).
    var investigationDay: Int { elapsedMinutes / 1440 + 1 }
    /// 현재 시계(수사 개시 0시 기준 경과 시각).
    var clockDay: Int { elapsedSecondsTotal / 86400 + 1 }
    var clockHour: Int { (elapsedSecondsTotal % 86400) / 3600 }
    var clockMinute: Int { (elapsedSecondsTotal % 3600) / 60 }
    var clockSecond: Int { elapsedSecondsTotal % 60 }
    var clockText: String { String(format: "제%d일 %02d:%02d:%02d", clockDay, clockHour, clockMinute, clockSecond) }
    /// 하루 중 분(0...1439).
    var minuteOfDay: Int { (elapsedSecondsTotal / 60) % 1440 }
    /// 현재 시각(0...23).
    var hourOfDay: Int { minuteOfDay / 60 }

    /// 발신기 잔여 수명(분).
    var transmitterMinutesLeft: Int { max(0, Rules.transmitterLifetimeMinutes - elapsedMinutes) }
    /// 탐지기 잔여 전지 수명(분).
    var detectorMinutesLeft: Int { max(0, Rules.detectorLifetimeMinutes - elapsedMinutes) }
    var transmitterAlive: Bool { !mech.transmitterDead }
    var detectorAlive: Bool { !mech.detectorDead }
    /// 탐지기·발신기가 살아 있거나 아지트를 발견해 추적망이 확보된 상태.
    var trackingFunctional: Bool { (!mech.transmitterDead && !mech.detectorDead) || hideoutFound }

    static let directionNames = ["북쪽", "북동쪽", "동쪽", "남동쪽", "남쪽", "남서쪽", "서쪽", "북서쪽"]
    static let directionShort = ["북", "북동", "동", "남동", "남", "남서", "서", "북서"]
    static func directionName(_ d: Int) -> String { directionNames[((d % 8) + 8) % 8] }
    static func directionShortName(_ d: Int) -> String { directionShort[((d % 8) + 8) % 8] }

    /// 지도 좌표 기준 8방위(0 북, 2 동, 4 남, 6 서 — y축은 아래로 증가).
    func compassDirection(from a: Int, to b: Int) -> Int {
        guard let p = node(a)?.point, let q = node(b)?.point else { return 0 }
        let dx = Double(q.x - p.x), dy = Double(q.y - p.y)
        if abs(dx) < 0.001 && abs(dy) < 0.001 { return 0 }
        let ang = atan2(dx, -dy) * 180 / .pi
        let norm = (ang + 360).truncatingRemainder(dividingBy: 360)
        return Int((norm + 22.5) / 45) % 8
    }

    func isSubwayNode(_ idx: Int) -> Bool {
        node(idx)?.kind.contains("전철역") ?? false
    }
    func isBoatNode(_ idx: Int) -> Bool {
        guard let n = node(idx) else { return false }
        return n.cls == 1032 || n.kind.contains("선착장") || n.name == "배"
    }
    /// 간선 지형(마스크 판정). 키는 노드 idx 오름차순 "min-max".
    func linkTerrain(_ a: Int, _ b: Int) -> String? {
        guard let t = scenario.terrain else { return nil }
        return t["\(min(a, b))-\(max(a, b))"]
    }
    /// 두 거점을 잇는 DET 링크의 클래스(0x301/0x402/0x404/0x408). 링크가 없으면 nil.
    func linkClass(_ a: Int, _ b: Int) -> Int? {
        guard let e = adjacency[a]?.first(where: { $0.to == b }) else { return nil }
        return linkClassById[e.linkId]
    }
    /// 0 일반도로, 1 전철·지하철, 2 선박.
    /// 원작 DET 링크 클래스가 기준이다: 0x404 전철, 0x408 배, 0x402 다리·0x301 도로는 도보.
    /// 클래스 표가 없는 링크만 기존 지형·노드 종류 추정으로 되돌린다.
    func transitKind(_ a: Int, _ b: Int) -> Int {
        if let cls = linkClass(a, b) {
            switch cls {
            case LinkClass.subway: return 1
            case LinkClass.ferry: return 2
            default: return 0
            }
        }
        if isSubwayNode(a) && isSubwayNode(b) { return 1 }
        let terrain = linkTerrain(a, b)
        if isBoatNode(a) && isBoatNode(b) {
            if terrain == "r" || terrain == "b" { return 0 }
            return 2
        }
        if terrain == "s" { return 2 }
        return 0
    }
    func transitOpen(kind: Int) -> Bool {
        switch kind {
        case 1: return mech.subwayRunning
        case 2: return mech.ferryRunning
        default: return true
        }
    }
    var hasSubway: Bool { scenario.nodes.contains { isSubwayNode($0.idx) } }
    var hasFerry: Bool { scenario.nodes.contains { isBoatNode($0.idx) } }

    private func processTransit() {
        let m = minuteOfDay
        let subOpen = m >= Rules.subwayOpenMinute && m < Rules.subwayCloseMinute
        let ferOpen = m >= Rules.ferryOpenMinute && m < Rules.ferryCloseMinute
        if subOpen != mech.subwayRunning {
            mech.subwayRunning = subOpen
            if hasSubway {
                enqueue("전철 운행", image: "EVENT03",
                        message: subOpen ? Dialogue.pick(7310, fallback: "전철,지하철 운행이 개시되었습니다.")
                                         : Dialogue.pick(7320, fallback: "전철,지하철 운행이 종료되었습니다."),
                        sfx: "U")
            }
        }
        if ferOpen != mech.ferryRunning {
            mech.ferryRunning = ferOpen
            if hasFerry {
                enqueue("선박 운행", image: "EVENT04",
                        message: ferOpen ? Dialogue.pick(7330, fallback: "선박의 운행이 개시되었습니다.")
                                         : Dialogue.pick(7340, fallback: "선박의 운행이 종료되었습니다."),
                        sfx: "U")
            }
        }
    }

    private func warnOnce(_ key: String) -> Bool {
        if mech.warned.contains(key) { return false }
        mech.warned.append(key)
        return true
    }

    private func processLifetimes() {
        // 발신기 수명
        if !mech.transmitterDead {
            if transmitterMinutesLeft <= Rules.transmitterWarnMinutes, warnOnce("txWarn") {
                enqueue("발신기 수명", image: "EVENT06",
                        message: Dialogue.pick(3710, fallback: "보스, 발신기의 수명이 거의다 되었습니다!"),
                        sfx: "IBIKI", bgm: "SANADA_B")
            }
            if transmitterMinutesLeft <= 0 {
                mech.transmitterDead = true
                enqueue("발신기 정지", image: "EVENT06",
                        message: Dialogue.pick(7080, fallback: "아..아니! 발신기의 수명이 다됐다! 급히 괴도Q를 추적하라!"),
                        sfx: "IBIKI", bgm: "SANADA_B")
            }
        }
        // 탐지기 누적 전지 수명
        if !mech.detectorDead {
            let frac = Double(detectorMinutesLeft) / Double(max(1, Rules.detectorLifetimeMinutes))
            if frac <= 0.5, warnOnce("dt50") {
                enqueue("탐지기 수명", image: "EVENT06",
                        message: Dialogue.pick(3706, fallback: "보고합니다, 보스. 탐지기의 수명이..."),
                        sfx: "IBIKI")
            }
            if frac <= 0.25, warnOnce("dt75") {
                enqueue("탐지기 수명", image: "EVENT06",
                        message: Dialogue.pick(3708, fallback: "탐지기의 전지수명이 다되어 갑니다."),
                        sfx: "IBIKI", bgm: "SANADA_B")
            }
            if frac <= 0.10, warnOnce("dt90") {
                enqueue("탐지기 수명", image: "EVENT06",
                        message: Dialogue.pick(3711, fallback: "보스, 시간이 없습니다. 탐지기 수명이...."),
                        sfx: "IBIKI", bgm: "SANADA_B")
            }
            if detectorMinutesLeft <= 0 {
                mech.detectorDead = true
                enqueue("탐지기 정지", image: "EVENT06",
                        message: Dialogue.pick(3712, fallback: "보스 탐지기로는 더이상이 작업이 어렵습니다, 빨리 [Q]를 체포해야만.."),
                        sfx: "IBIKI", bgm: "SANADA_B")
            }
        }
    }

    /// 서장 보고: 일정 간격으로 진행 상황에 맞는 원작 서장 대사를 보낸다.
    private func processBossReports(minutes: Double) {
        guard activeEvent == nil, events.isEmpty else { return }
        let tick = elapsedMinutes / Rules.bossReportInterval
        guard tick > mech.bossTick else { return }
        mech.bossTick = tick
        let capturedUnderlings = underlings.filter { $0.captured }.count
        let msg: String
        let bgm: String
        if hideoutFound {
            msg = Dialogue.pick(7020, fallback: "아지트를 찾았다고! [Q]의 방향을 수색하도록.")
            bgm = "SANADA"
        } else if capturedUnderlings > 0 && elapsedMinutes < 600 {
            msg = Dialogue.pick(7030, fallback: "[Q]의 부하를 잡았다고, 잘했군. [Q]의 위치도 곧 발견 되겠군!")
            bgm = "SANADA"
        } else if elapsedMinutes >= 1440 * 4 {
            msg = Dialogue.pick(7082, fallback: "수사한지 얼마가 지났지? 뭐.. 5일이 지났다고! 시간이 없다.. 죽을힘을 다하여 [Q]를 체포하라!")
            bgm = "SANADA_B"
        } else if crimes >= 2 || elapsedMinutes >= 1440 {
            msg = Dialogue.pick(7010, fallback: "뭣들하고 있는거야! 어서 거리로 나가라고! ..[Q]의 도주로를 차단하고.. 어서움직여!")
            bgm = "SANADA_B"
        } else {
            msg = Dialogue.pick(7000, fallback: "순조롭게 진행되는거지?")
            bgm = "SANADA"
        }
        enqueue("서장 보고", image: "EVENT07", message: msg, sfx: "KAN", bgm: bgm)
    }

    // MARK: 최단 경로 (다익스트라)

    /// 대중교통 운행 상태를 반영한 경로 탐색. `blocked`가 true면 대중교통이 끊겨 도달할 수 없음을 뜻한다.
    /// `staff`를 주면 원작 형사 테이블(attrs4)의 간선 클래스별 비용으로 가중치를 매긴다(seg13:0xc10).
    func route(from: Int, to: Int, staff: Int? = nil) -> (nodes: [Int], cost: Int, blocked: Bool) {
        if from == to { return ([], 0, false) }
        let open = dijkstra(from: from, to: to, respectTransit: true, staff: staff)
        if !open.nodes.isEmpty { return (open.nodes, open.cost, false) }
        let any = dijkstra(from: from, to: to, respectTransit: false, staff: staff)
        if !any.nodes.isEmpty { return ([], 0, true) }
        return ([], 0, false)
    }

    /// 간선 1개의 탐색 가중치. 형사가 없으면 폴리라인 길이(px) 그대로다.
    private func edgeWeight(_ e: (to: Int, linkId: Int, cost: Int), staff: Int?) -> Int {
        guard let i = staff else { return e.cost }
        let cls = linkClassById[e.linkId] ?? LinkClass.road
        return max(1, Int((Double(e.cost) * staffTravelFactor(i, linkClass: cls)).rounded()))
    }

    private func dijkstra(from: Int, to: Int, respectTransit: Bool, staff: Int? = nil) -> (nodes: [Int], cost: Int) {
        guard nodeByIndex[from] != nil, nodeByIndex[to] != nil else { return ([], 0) }
        var dist: [Int: Int] = [from: 0]
        var prev: [Int: Int] = [:]
        var visited = Set<Int>()
        while true {
            var current: Int? = nil
            var best = Int.max
            for (k, v) in dist where !visited.contains(k) && v < best {
                best = v; current = k
            }
            guard let u = current else { break }
            if u == to { break }
            visited.insert(u)
            for e in adjacency[u] ?? [] {
                if respectTransit && !transitOpen(kind: transitKind(u, e.to)) { continue }
                let nd = best + edgeWeight(e, staff: staff)
                if nd < (dist[e.to] ?? Int.max) {
                    dist[e.to] = nd
                    prev[e.to] = u
                }
            }
        }
        guard let total = dist[to] else { return ([], 0) }
        var path: [Int] = []
        var cur = to
        var guardCount = 0
        while cur != from, let p = prev[cur], guardCount < 1000 {
            path.append(cur); cur = p; guardCount += 1
        }
        if cur != from { return ([], 0) }
        path.reverse()
        return (path, total)
    }

    func shortestPath(from: Int, to: Int, staff: Int? = nil) -> (nodes: [Int], cost: Int) {
        let r = dijkstra(from: from, to: to, respectTransit: false, staff: staff)
        return (r.nodes, r.cost)
    }

    func firstHop(from: Int, to: Int) -> Int {
        route(from: from, to: to).nodes.first ?? shortestPath(from: from, to: to).nodes.first ?? from
    }

    // MARK: 형사 스탯 보정

    private func def(_ i: Int) -> StaffDef? {
        let defs = library.data.staff
        return defs.isEmpty ? nil : defs[min(max(i, 0), defs.count - 1)]
    }

    /// 원작 형사 이동 비용(1...3)을 포트 이동 시간 배율로 옮긴 값.
    /// 원작 평균 비용 1.5를 배율 1.0으로 두어 1→0.667, 2→1.333, 3→2.0 이 된다.
    func staffTravelFactor(_ i: Int, linkClass cls: Int) -> Double {
        let cost = Double(def(i)?.cost(forLinkClass: cls) ?? 1)
        return cost * 2.0 / 3.0
    }
    /// 원작 숨김 가속기 Ctrl+Shift+A(0x8015, seg3:0x36a2) 재현.
    /// 원작은 autodata 0x2c8 테이블의 시나리오명 "MP01".."MP05"를 차례로 넘기며
    /// 로드 루틴(seg3:0x3714: 이전 데이터 해제 → 검증 → 초기화)을 5회 호출한 뒤
    /// 개시 루틴(seg3:0x2376)을 1회 호출한다. 포트는 5개 시나리오를 검증하고
    /// 마지막 시나리오(MP05, 대도시 S의 최대 작전)로 개시한다.
    @discardableResult
    func runHiddenAllScenarios() -> Bool {
        var ok = true
        for (i, sc) in library.scenarios.enumerated() {
            let nodesOK = sc.nodes.count >= 100 && sc.nodes.contains { $0.idx == sc.policeNode }
            let museumOK = !sc.museumNodes.isEmpty && sc.museumNodes.allSatisfy { m in sc.nodes.contains { $0.idx == m } }
            let hideoutOK = sc.nodes.contains { $0.idx == sc.hideoutNode }
            let valid = nodesOK && museumOK && hideoutOK
            if !valid { ok = false }
            print(String(format: "[HIDDEN] load %@ nodes=%d police=%d museum=%d hideout=%d %@",
                         sc.map, sc.nodes.count, sc.policeNode, sc.museumNodes.count, sc.hideoutNode,
                         valid ? "OK" : "FAIL"))
        }
        let last = library.scenarios.last
        print("[HIDDEN] start \(last?.map ?? "?") \(last?.title ?? "") allLoaded=\(ok)")
        return ok
    }
    /// 시뮬레이터 검증용: 시나리오 1의 경찰서 -> 첫 박물관 경로를 형사별로 콘솔에 출력.
    func debugLogStaffCosts() {
        guard let sc = library.scenarios.first else { return }
        let from = sc.policeNode
        let dest = sc.museumNodes.first ?? sc.hideoutNode
        for i in 0..<staff.count {
            let r = route(from: from, to: dest, staff: i)
            let seq = ([from] + r.nodes).map { nodeLabel($0) }.joined(separator: ">")
            let clsSeq = zip([from] + r.nodes, r.nodes).map { linkClassName(linkClass($0, $1)) }.joined(separator: ">")
            let mins = Double(r.cost) * Rules.travelMinutesPerPixel
            print(String(format: "[STAFFCOST] %@ cost %d min %.0f nodes %d | %@ | %@",
                         staffName(i), r.cost, mins, r.nodes.count, seq, clsSeq))
        }
    }
    /// 디버그 훅(fatigue): 대기 상태로 틱을 진행하며 원작 피로 게이지(ms)·레벨·등급·임계 발언을 로그로 남긴다.
    func debugLogFatigue() {
        debugSkipEvents()
        let maxMs = Int(def(0)?.idleMs ?? 1)
        let head = "[FATIGUE] staff=\(staffName(0)) maxMs=\(maxMs) yawnCount=\(def(0)?.yawnCount ?? 0) tipRate=\(def(0)?.tipRate ?? 0) confessRate=\(def(0)?.confessRate ?? 0)"
        print(head); NSLog("%@", head)
        var lastRemark = ""
        let mults = library.data.speedMultipliers
        let tickMinutes = Double(mults.isEmpty ? 1 : mults[min(speedIndex, mults.count - 1)])
        for _ in 0..<140 {
            advance(minutes: tickMinutes)
            guard phase == .playing else { print("[FATIGUE] phase ended"); break }
            let r = staffRemark.map { "[\($0.staff)] \($0.text)\($0.yawn ? " (yawn)" : "")" } ?? "-"
            if r != lastRemark {
                lastRemark = r
                let line = "[FATIGUE] t=\(elapsedMinutes) gauge=\(Int(fatigueGaugeMs(0))) level=\(fatigueLevel(0)) tier=\(fatigueTier(0)) grade=\(fatigueGrade(0)) stamina=\(Int(staff[0].stamina))% line=\"\(conditionLine(0))\" remark=\(r)"
                print(line); NSLog("%@", line)
            }
        }
        let tail = "[FATIGUE] end gauge=\(Int(fatigueGaugeMs(0))) level=\(fatigueLevel(0)) tier=\(fatigueTier(0)) stamina=\(Int(staff[0].stamina))%"
        print(tail); NSLog("%@", tail)
    }

    /// 디버그 훅(refuse): 0번 형사의 피로 게이지를 상한으로 채우고 탐문 명령을 내려
    /// 원작 거부 규칙(등급 ≥ 4 → 1250 블록 `staff*2+rand%2`)이 실제 대사 창으로 뜨는지 검증한다.
    func debugShowRefusal() {
        debugSkipEvents()
        if staffFatigue.count != staff.count { staffFatigue = Array(repeating: 0, count: staff.count) }
        if let d = def(0) { staffFatigue[0] = Double(max(d.idleMs, 1)) }
        if staff[0].status != 0 { staff[0].status = 0 }
        syncStaminaFromFatigue()
        let rl = "[REFUSE] staff=\(staffName(0)) gauge=\(Int(fatigueGaugeMs(0))) tier=\(fatigueTier(0)) stamina=\(Int(staff[0].stamina))"
        print(rl); NSLog("%@", rl)
        commandInvestigate(0)
        print("[REFUSE] event=\(activeEvent != nil) notice=\(notice)")
    }

    /// 디버그 훅(banter): 30분 버킷 60회를 굴려 원작 형사 불화 이벤트(seg11:0x8158, 5000/5100/5200 블록)를 로그로 남긴다.
    /// print는 시뮬레이터 콘솔 캡처가 불안정하므로 NSLog(통합 로그)로도 남긴다.
    func debugShowBanter() {
        debugSkipEvents()
        var hits = 0
        for _ in 0..<60 {
            staffRemark = nil
            lastBanterBucket = -1
            elapsedMinutes += 30
            processStaffBanter()
            if let r = staffRemark {
                hits += 1
                let line = "[BANTER] t=\(r.atMinute) staff=\(r.staff)(\(staffName(r.staff))) \"\(r.text)\""
                print(line)
                NSLog("%@", line)
            }
        }
        let sum = "[BANTER] done hits=\(hits)/60 (기대 ≈10.0 @16.67%)"
        print(sum)
        NSLog("%@", sum)
    }

    /// 형사 카드에 표시할 원작 이동 코스트 요약.
    func staffCostLine(_ i: Int) -> String {
        guard let d = def(i) else { return "" }
        return "이동 코스트  도로 \(d.costRoad) · 다리 \(d.costBridge) · 전철 \(d.costSubway) · 배 \(d.costFerry)"
    }
    /// 간선 클래스 이름(표시용).
    func linkClassName(_ cls: Int?) -> String {
        switch cls {
        case LinkClass.subway: return "전철"
        case LinkClass.ferry: return "배"
        case LinkClass.bridge: return "다리"
        case LinkClass.road: return "도로"
        default: return "?"
        }
    }

    private func insight(_ i: Int) -> Int { def(i)?.insight ?? 3 }

    // MARK: 형사 처리

    private func processStaff(minutes: Double) {
        for i in staff.indices where phase == .playing {
            switch staff[i].status {
            case 1, 6:
                staff[i].travelDone = min(staff[i].travelTotal, staff[i].travelDone + minutes)
                if staff[i].travelDone >= staff[i].travelTotal - 0.0001 {
                    arriveStaff(i)
                }
            case 2:
                break // 휴식 중 체력 회복·완료는 원작 피로 게이지(processStaffRemarks, −1450/틱)가 담당한다.
            case 3, 4, 5, 7:
                staff[i].actionDone += minutes
                if staff[i].actionDone >= staff[i].actionTotal {
                    resolveAction(i)
                }
            default:
                break
            }
        }
    }

    /// 원작 형사 피로 게이지·자율 발언 규칙 (DET.EXE CStaff: seg11:0x17fc·0x25db·0x6c9b, seg54:0x1a86·0x2ae8·0x1636, seg18:0x1313).
    ///
    /// - 게이지 `gauge`(0...`idleMs`=timer3[0])는 작업(탐문·수색·취조·검문설치) 중 +145ms, 대기 중 +48ms,
    ///   이동·연행 중 −580ms, 휴식 중 −1450ms 변한다. 원작은 업데이트 호출 1회당 가산이며 포트는 1틱=1초이므로
    ///   10배(가정: 원작 초당 10회 업데이트)로 환산해 적용한다.
    /// - `level`(0...9) = `floor(R·1024/26214)`, `tier`(0...4) = `floor(R·1024/52428)`, `R` = 게이지/상한의 0...255 환산.
    /// - 임계 진입 호소: level/2 가 2에 진입(4~5) → 2000 블록, level 7 도달 → 2100 블록, level 9 도달 → 2200 블록.
    /// - level ≥ 7 이고 연속 대기 틱이 `yawnCount` 이상 → 하품("Z zzzzz", autodata 0x1aa0), level < 5 로 내려가면 해제.
    /// - level ≤ 2 이고 연속 대기 4틱 이상 → 틱마다 1/128 확률로 1200 블록 잡담.
    /// - 자율 발언 표시 유지 시간은 20분(원작 ability3[1]은 탐문 확률 필드로 확인되어 표시시간 필드는 원작 표에 없음 — 포트 설계값).
    private func processStaffRemarks(minutes: Double = 0) {
        if let r = staffRemark {
            let keep = 20
            if elapsedMinutes - r.atMinute > keep { staffRemark = nil }
        }
        if staffFatigue.count != staff.count { staffFatigue = Array(repeating: 0, count: staff.count) }
        if staffIdleTicks.count != staff.count { staffIdleTicks = Array(repeating: 0, count: staff.count) }
        if staffYawned.count != staff.count { staffYawned = Array(repeating: false, count: staff.count) }
        if staffCondTier.count != staff.count { staffCondTier = Array(repeating: -1, count: staff.count) }
        if staffCondVariant.count != staff.count { staffCondVariant = Array(repeating: 0, count: staff.count) }
        // 같은 틱에 여러 형사가 말할 수 있으나 포트는 카드 슬롯이 하나이므로 우선순위(임계 호소 > 하품 > 잡담)로 하나만 고른다.
        var best: (prio: Int, remark: StaffRemark)? = nil
        for i in staff.indices {
            guard let d = def(i) else { continue }
            let maxMs = Double(max(d.idleMs, 1))
            let oldG = staffFatigue[i]
            let oldLevel = Dialogue.fatigueLevel(oldG, maxMs)
            // 원작 업데이트 1회당 delta(ms)에 이번 진행(game 분)에 해당하는 원작 업데이트 횟수를 곱한다.
            let updates = fatigueUpdates(forMinutes: minutes)
            let delta: Double
            switch staff[i].status {
            case 3, 4, 5, 7: delta = 145 * updates      // 작업 중 (+145ms/업데이트)
            case 1, 6: delta = -580 * updates           // 이동·연행 중 (−580ms/업데이트)
            case 2: delta = -1450 * updates             // 휴식 중 (−1450ms/업데이트)
            default: delta = 48 * updates               // 대기 중 (+48ms/업데이트)
            }
            let newG = min(max(oldG + delta, 0), maxMs)
            staffFatigue[i] = newG
            // 체력바(%)는 원작 게이지에서 파생한다 — 바·컨디션 대사·명령 거부·도착/승리 등급이 모두 같은 값을 본다.
            staff[i].stamina = staminaPercent(i)
            let newLevel = Dialogue.fatigueLevel(newG, maxMs)
            let newTier = Dialogue.fatigueTier(newG, maxMs)
            if staffCondTier[i] != newTier {
                staffCondTier[i] = newTier
                staffCondVariant[i] = Int.random(in: 0..<2)
            }
            staffIdleTicks[i] = staff[i].status == 0 ? staffIdleTicks[i] + 1 : 0
            // 휴식 완료: 게이지가 0이 되면 원작 2300 블록(`2300 + 2×형사 + rand%2`)으로 보고한다(seg11:0x6ddc~0x6e16).
            if staff[i].status == 2 && newG <= 0 {
                staff[i].status = 0
                enqueue("휴식 완료", image: faceName(i, variant: "1"),
                        message: Dialogue.restDoneLine(staff: i))
            }

            var line: String? = nil
            var yawn = false
            var prio = 0
            if newLevel / 2 == 2 && oldLevel / 2 < 2 {
                line = Dialogue.staffRemarkLine(base: 2000, staff: i); prio = 3
            } else if newLevel == 7 && oldLevel < 7 {
                line = Dialogue.staffRemarkLine(base: 2100, staff: i); prio = 3
            } else if newLevel == 9 && oldLevel < 9 {
                line = Dialogue.staffRemarkLine(base: 2200, staff: i); prio = 3
            } else if newLevel >= 7 && !staffYawned[i] && staffIdleTicks[i] >= max(1, d.yawnCount) {
                line = "Z zzzzz"; yawn = true; prio = 2
                staffYawned[i] = true
            } else if newLevel <= 2 && staffIdleTicks[i] >= 4 && Int.random(in: 0..<128) == 0 {
                line = Dialogue.staffRemarkLine(base: 1200, staff: i); prio = 1
            }
            if let line = line, !line.isEmpty {
                if prio > (best?.prio ?? 0) {
                    best = (prio, StaffRemark(staff: i, text: line, yawn: yawn, atMinute: elapsedMinutes))
                }
            }
            // 하품은 피로 레벨이 5 미만으로 내려가면 해제된다(원작 0xc3e/0xc40).
            if newLevel < 5 {
                staffYawned[i] = false
                if let r = staffRemark, r.yawn, r.staff == i { staffRemark = nil }
            }
        }
        if let b = best { staffRemark = b.remark }
        processStaffBanter()
    }

    /// 원작 형사 불화 이벤트(seg11:0x8158) — 확률·블록·인덱싱은 원작 그대로, 호출 주기만 포트 설계(30분 버킷에 1회).
    /// - `rand()%32000 < 0x14d5`(5333 = 16.67%) — game+0xc4c(노드 far 포인터)가 설정된 경우. 미설정이면 `0x1f40`(8000 = 25%).
    ///   포트는 [Q] 노드가 항상 존재하므로 0x14d5를 쓴다(0x1f40 상수는 원작 값 보존용).
    /// - `rand()%7`로 형사를 고르되 선택된 형사([0xc32] → `selectedStaff`)는 제외(0x81d3 루프).
    /// - 선택된 형사가 블록 **5000**(7명×2변형: "보스, %3의 언동이 수상합니다…", %3 = 지목된 동료)을 말하고,
    ///   이어서 `rand()%2`로 **5100**("그럴리가 없습니다." 계열) 또는 **5200**("내말은 말이야 %3…" 계열)을 덧붙인다.
    ///   (0x8346 = 5000 계열, 0x83c2 = 5300 계열, 0x8158 = 5100/5200 분기.)
    private func processStaffBanter() {
        let n = min(staff.count, 7)
        guard n >= 2, staffRemark == nil else { return }
        let bucket = elapsedMinutes / 30
        guard bucket != lastBanterBucket else { return }
        lastBanterBucket = bucket
        guard Int.random(in: 0..<32000) < 0x14d5 else { return }
        let sel = min(max(selectedStaff, 0), n - 1)
        var k = Int.random(in: 0..<n)
        var guardCount = 0
        while k == sel && guardCount < n { k = (k + 1) % n; guardCount += 1 }
        guard k != sel else { return }
        let args = ["3": staffName(k)]
        let first = Dialogue.staffPair(5000, staff: sel, args, fallback: "보스, \(staffName(k))의 언동이 수상합니다.")
        let secondBase = Int.random(in: 0..<2) == 0 ? 5100 : 5200
        let second = Dialogue.staffPair(secondBase, staff: sel, args, fallback: "")
        let text = second.isEmpty ? first : first + " " + second
        guard !text.isEmpty else { return }
        staffRemark = StaffRemark(staff: sel, text: text, yawn: false, atMinute: elapsedMinutes)
    }

    /// 형사 카드에 표시할 현재 발언(자율 발언이 있으면 그것, 없으면 nil → 컨디션 대사).
    func remarkText(_ i: Int) -> String? {
        guard let r = staffRemark, r.staff == i else { return nil }
        return "\(staffName(i)): \(r.text)"
    }

    func staffName(_ i: Int) -> String { def(i)?.name ?? "형사" }

    /// 원작 피로 게이지(ms) — 디버그/검증용.
    func fatigueGaugeMs(_ i: Int) -> Double {
        guard i >= 0, i < staffFatigue.count else { return 0 }
        return staffFatigue[i]
    }

    /// 원작 피로 레벨 0...9.
    func fatigueLevel(_ i: Int) -> Int {
        guard i >= 0, i < staff.count, i < staffFatigue.count, let d = def(i) else { return 0 }
        return Dialogue.fatigueLevel(staffFatigue[i], Double(max(d.idleMs, 1)))
    }

    /// 원작 피로 게이지 기반 컨디션 등급 0...4.
    func fatigueTier(_ i: Int) -> Int {
        guard i >= 0, i < staff.count, i < staffFatigue.count, let d = def(i) else { return 0 }
        return Dialogue.fatigueTier(staffFatigue[i], Double(max(d.idleMs, 1)))
    }

    /// 원작 도착 인사 등급 0...9 (seg11:0x2000, `floor(R·10/256)`).
    func fatigueGrade(_ i: Int) -> Int {
        guard i >= 0, i < staff.count, i < staffFatigue.count, let d = def(i) else { return 0 }
        return Dialogue.fatigueGrade(staffFatigue[i], Double(max(d.idleMs, 1)))
    }

    /// 체력바(%) = 원작 피로 게이지에서 파생한 남은 체력. 게이지 0 → 100%, 상한 → 0%.
    /// 등급(tier) 경계와 정확히 맞물린다: tier 0 ≈ 80~100%, 1 ≈ 60~80%, 2 ≈ 40~60%, 3 ≈ 20~40%, 4 ≈ 0~20%.
    func staminaPercent(_ i: Int) -> Double {
        guard i >= 0, i < staff.count, i < staffFatigue.count, let d = def(i) else { return 100 }
        let maxMs = Double(max(d.idleMs, 1))
        let g = min(max(staffFatigue[i], 0), maxMs)
        return (1.0 - g / maxMs) * 100.0
    }

    /// 체력바 표시값을 원작 게이지에 맞춘다(저장 복원·디버그 훅 포함).
    private func syncStaminaFromFatigue() {
        if staffFatigue.count != staff.count { staffFatigue = Array(repeating: 0, count: staff.count) }
        for i in staff.indices { staff[i].stamina = staminaPercent(i) }
    }

    /// 원작 5700 블록의 형사별 컨디션 대사(7명×5등급×2변형). 등급·변형 모두 원작 게이지에서 나온다.
    func conditionLine(_ i: Int) -> String {
        guard i >= 0, i < staff.count else { return "" }
        if i < staffFatigue.count {
            let tier = fatigueTier(i)
            let variant = i < staffCondVariant.count ? staffCondVariant[i] : (i + tier) % 2
            return Dialogue.fatigueConditionLine(staff: i, tier: tier, variant: variant)
        }
        return Dialogue.conditionLine(staff: i, stamina: staff[i].stamina)
    }

    func faceName(_ i: Int, variant: String? = nil) -> String {
        let prefix = def(i)?.face ?? "FACE0"
        if let v = variant { return prefix + v }
        let s = staff[min(max(i, 0), max(staff.count - 1, 0))]
        if s.stamina < 15 { return prefix + "3Z" }
        if s.stamina >= 85 { return prefix + "1" }   // 여유 — 미소
        if s.stamina >= 70 { return prefix + "0" }
        if s.stamina >= 45 { return prefix + "2" }
        if s.stamina >= 25 { return prefix + "3" }
        return prefix + "4"                          // 지침 — 피곤한 표정
    }

    private func arriveStaff(_ i: Int) {
        let dest = staff[i].dest ?? staff[i].node
        staff[i].node = dest
        staff[i].path = []
        staff[i].travelDone = 0
        staff[i].travelTotal = 0
        staff[i].dest = nil
        if staff[i].status == 6 {
            staff[i].status = 0
            staff[i].hasUnderling = true
            let nm = staff[i].underlingName ?? "부하"
            enqueue("연행 완료", image: "EVENT11",
                    message: "\(Dialogue.message(7150, fallback: "보스, \(nm)를 본서로 연행했습니다."))\n취조 명령을 내려 아지트의 소재를 캐내십시요.",
                    focus: dest, sfx: "HANKOU")
            return
        }
        staff[i].status = 0
        let arrival = Dialogue.arrivalLine(staff: i, grade: fatigueGrade(i),
                                           ["5": nodeLabel(dest)],
                                           fallback: "보스, \(nodeLabel(dest))에 도착하였습니다. 다음명령을 내려주십시요.")
        setNotice("\(staffName(i)) — \(arrival)")
        checkArrivalEncounters(i)
    }

    private func checkArrivalEncounters(_ i: Int) {
        guard phase == .playing else { return }
        let node = staff[i].node
        if let u = underlings.firstIndex(where: { !$0.captured && $0.node == node }) {
            captureUnderling(staffIndex: i, underlingIndex: u)
            return
        }
        if thief.node == node {
            enqueue("발견", image: "EVENT02",
                    message: Dialogue.pick(6500, ["5": nodeLabel(node)], fallback: "보스, 현재 \(nodeLabel(node))에 [Q]가 있습니다."),
                    focus: node, sfx: "HANNOU")
        }
    }

    private func captureUnderling(staffIndex i: Int, underlingIndex u: Int) {
        underlings[u].captured = true
        let nm = underlings[u].name
        staff[i].status = 6
        staff[i].underlingName = nm
        staff[i].actionDone = 0
        staff[i].actionTotal = 0
        let p = shortestPath(from: staff[i].node, to: scenario.policeNode, staff: i)
        staff[i].dest = scenario.policeNode
        staff[i].path = p.nodes
        staff[i].travelTotal = max(1, Double(p.cost) * Rules.travelMinutesPerPixel)
        staff[i].travelDone = 0
        if p.nodes.isEmpty {
            staff[i].status = 0
            staff[i].hasUnderling = true
        }
        let line = Dialogue.pick(6700, ["5": nodeLabel(staff[i].node), "4": nm],
                                 fallback: "보스, [Q]의 부하 \(nm)를 체포하였습니다. 서로 연행하겠습니다.")
        enqueue("부하 검거", image: "EVENT11", message: line, focus: staff[i].node, sfx: "HANKOU")
    }

    private func resolveAction(_ i: Int) {
        let status = staff[i].status
        staff[i].actionDone = 0
        staff[i].actionTotal = 0
        switch status {
        case 3:
            staff[i].status = 0
            resolveInvestigate(i)
        case 4:
            staff[i].status = 0
            resolveSearch(i)
        case 5:
            staff[i].status = 0
            resolveInterrogate(i)
        case 7:
            finishCheckpointSetup(i)
        default:
            staff[i].status = 0
        }
    }

    // MARK: 형사 명령

    func selectStaff(_ i: Int) {
        guard i >= 0, i < staff.count else { return }
        selectedStaff = i
        focus(on: staff[i].node)
        setNotice("\(staffName(i)) — \(statusText(staff[i])) · \(nodeLabel(staff[i].node))")
    }

    func commandMove(_ i: Int, to dest: Int) {
        guard phase == .playing, i >= 0, i < staff.count else { return }
        guard nodeByIndex[dest] != nil else { return }
        guard staff[i].status == 0 || staff[i].status == 1 || staff[i].status == 2 else {
            setNotice("\(staffName(i)) — 보스, 지금은 이동할수 없습니다. ( \(statusText(staff[i])) )")
            return
        }
        guard dest != staff[i].node || staff[i].status == 1 else {
            setNotice("\(staffName(i)) — 이미 \(nodeLabel(dest))에 있습니다.")
            return
        }
        guard fatigueTier(i) < 4 else {
            enqueue("체력 소진", image: faceName(i),
                    message: Dialogue.refusalLine(staff: i, fallback: "보스, 더이상의 일은 할수가 없습니다. 쉴수있게 해주십시요!"), focus: staff[i].node)
            return
        }
        let r = route(from: staff[i].node, to: dest, staff: i)
        if r.blocked {
            let label = nodeLabel(dest)
            let line = Dialogue.pick(4500, ["5": label], fallback: "대중교통이 끊어졌으니.. 이번에 \(label)로 이동하기가 어렵네.")
            setNotice("\(staffName(i)) — \(line)")
            return
        }
        let p = (nodes: r.nodes, cost: r.cost)
        guard !p.nodes.isEmpty else {
            setNotice("이동 경로를 찾을 수 없습니다.")
            return
        }
        staff[i].status = 1
        staff[i].dest = dest
        staff[i].path = p.nodes
        staff[i].travelTotal = max(1, Double(p.cost) * Rules.travelMinutesPerPixel)
        staff[i].travelDone = 0
        selectedStaff = i
        let ack = Dialogue.ack(staff: i)
        if dest == scenario.policeNode {
            setNotice("\(staffName(i)) — \(Dialogue.message(7140, fallback: "현재, 경찰서로 돌아오고있습니다. 걱정하지 마십시요."))")
        } else {
            setNotice("\(staffName(i)) — \(ack) \(nodeLabel(dest))(으)로 이동을 시작합니다. (예상 \(Int(staff[i].travelTotal))분)")
        }
        focus(on: dest)
    }

    func commandCancel(_ i: Int) {
        guard i >= 0, i < staff.count else { return }
        if staff[i].status == 1 {
            staff[i].status = 0
            staff[i].dest = nil
            staff[i].path = []
            staff[i].travelDone = 0
            staff[i].travelTotal = 0
            setNotice("\(staffName(i)) — 이동을 중지하고 \(nodeLabel(staff[i].node))에 대기합니다.")
        } else if staff[i].status == 2 || staff[i].status == 3 || staff[i].status == 4 || staff[i].status == 5 || staff[i].status == 7 {
            staff[i].status = 0
            staff[i].actionDone = 0
            staff[i].actionTotal = 0
            staff[i].checkpointDirection = nil
            setNotice("\(staffName(i)) — 명령을 취소하고 대기합니다.")
        }
    }

    private func canAct(_ i: Int) -> Bool {
        guard phase == .playing, i >= 0, i < staff.count else { return false }
        if staff[i].status != 0 {
            setNotice("\(staffName(i)) — 보스, 지금은 \(statusText(staff[i])) 상태입니다. 대기중에만 명령할수 있습니다.")
            return false
        }
        return true
    }

    func commandInvestigate(_ i: Int) {
        guard canAct(i) else { return }
        guard fatigueTier(i) < 4 else {
            enqueue("체력 소진", image: faceName(i),
                    message: Dialogue.refusalLine(staff: i, fallback: "보스, 더이상의 일은 할수가 없습니다. 쉴수있게 해주십시요!"), focus: staff[i].node)
            return
        }
        staff[i].status = 3
        staff[i].actionTotal = Rules.investigateMinutes
        staff[i].actionDone = 0
        setNotice("\(staffName(i)) — \(Dialogue.ack(staff: i)) \(nodeLabel(staff[i].node))에서 탐문수사를 시작합니다.")
    }

    func commandSearchHideout(_ i: Int) {
        guard canAct(i) else { return }
        if hideoutFound {
            setNotice("\(staffName(i)) — 아지트 수색은 이미 끝났습니다. 다른 지시를 내려 주십시요.")
            return
        }
        guard fatigueTier(i) < 4 else {
            enqueue("체력 소진", image: faceName(i),
                    message: Dialogue.refusalLine(staff: i, fallback: "보스, 더이상의 일은 할수가 없습니다. 쉴수있게 해주십시요!"), focus: staff[i].node)
            return
        }
        staff[i].status = 4
        staff[i].actionTotal = Rules.searchMinutes
        staff[i].actionDone = 0
        setNotice("\(staffName(i)) — \(Dialogue.ack(staff: i)) \(nodeLabel(staff[i].node)) 지역의 아지트를 수색합니다.")
    }

    func commandRest(_ i: Int) {
        guard phase == .playing, i >= 0, i < staff.count else { return }
        guard staff[i].status == 0 || staff[i].status == 2 else {
            setNotice("\(staffName(i)) — 보스, 지금은 휴식할수 없습니다. ( \(statusText(staff[i])) )")
            return
        }
        let node = staff[i].node
        guard node == scenario.hotelNode || node == scenario.policeNode else {
            enqueue("휴식 불가", image: faceName(i),
                    message: "이곳에서는 쉴수없습니다. 보스.\n호텔이나 경찰서에서만 휴식할수 있습니다.", focus: node)
            return
        }
        if staff[i].status == 2 {
            staff[i].status = 0
            setNotice("\(staffName(i)) — 휴식을 중지합니다.")
            return
        }
        staff[i].status = 2
        setNotice("\(staffName(i)) — \(nodeLabel(node))에서 휴식을 시작합니다. (체력 \(Int(staff[i].stamina))%)")
    }

    func commandInterrogate(_ i: Int) {
        guard canAct(i) else { return }
        guard staff[i].node == scenario.policeNode else {
            setNotice("\(staffName(i)) — 취조는 경찰서에서만 할수 있습니다.")
            return
        }
        guard staff[i].hasUnderling else {
            setNotice("\(staffName(i)) — 보스, 취조할 부하가 없습니다.")
            return
        }
        staff[i].status = 5
        staff[i].actionTotal = Rules.interrogateMinutes
        staff[i].actionDone = 0
        setNotice("\(staffName(i)) — \(Dialogue.ack(staff: i)) 취조실에서 \(staff[i].underlingName ?? "부하")를 심문합니다.")
    }

    // MARK: 검문소 설치 · 경찰대 유닛

    /// UI에서 [검문소] 버튼: 방향 선택창을 연다.
    func requestCheckpoint(_ i: Int) {
        guard canAct(i) else { return }
        if mech.checkpoint != nil {
            setNotice("\(staffName(i)) — 이미 검문소가 운영 중입니다. 폐쇄·복귀 후 다시 설치할 수 있습니다.")
            return
        }
        guard fatigueTier(i) < 4 else {
            enqueue("체력 소진", image: faceName(i),
                    message: Dialogue.refusalLine(staff: i, fallback: "보스, 너무 힘들어서 이일은 할수 없습니다."), focus: staff[i].node)
            return
        }
        selectedStaff = i
        showCheckpointPicker = true
    }

    /// 검문소 설치: 방향(0 북 ... 7 북서)을 지정하면 형사가 설치를 시작하고, 완료 시 경찰대가 경찰서에서 출동한다.
    func commandCheckpoint(_ i: Int, direction: Int) {
        showCheckpointPicker = false
        guard canAct(i) else { return }
        if mech.checkpoint != nil {
            setNotice("\(staffName(i)) — 이미 검문소가 운영 중입니다.")
            return
        }
        guard fatigueTier(i) < 4 else {
            enqueue("체력 소진", image: faceName(i),
                    message: Dialogue.refusalLine(staff: i, fallback: "보스, 너무 힘들어서 이일은 할수 없습니다."), focus: staff[i].node)
            return
        }
        staff[i].status = 7
        staff[i].checkpointDirection = ((direction % 8) + 8) % 8
        staff[i].actionTotal = Double(Rules.checkpointSetupMinutes)
        staff[i].actionDone = 0
        let line = Dialogue.pick(7110, ["2": GameModel.directionName(direction)],
                                 fallback: "알겠습니다. \(GameModel.directionName(direction))의 방향에 검문소를 설치 하겠습니다!")
        setNotice("\(staffName(i)) — \(line)")
    }

    /// 호환용: 방향 미지정 시 기본값(경찰서 → 현재 거점 방향).
    func commandCheckpoint(_ i: Int) {
        let idx = min(max(i, 0), max(staff.count - 1, 0))
        let d = compassDirection(from: scenario.policeNode, to: staff[idx].node)
        commandCheckpoint(i, direction: d)
    }

    private func finishCheckpointSetup(_ i: Int) {
        staff[i].status = 0
        let dir = staff[i].checkpointDirection ?? 0
        staff[i].checkpointDirection = nil
        let node = staff[i].node
        let p = shortestPath(from: scenario.policeNode, to: node)
        let travel = max(1.0, Double(p.cost) * Rules.travelMinutesPerPixel * Rules.squadSpeedFactor)
        var ck = CheckpointState(node: node, direction: dir, placedAt: elapsedMinutes,
                                 phase: p.nodes.isEmpty ? 2 : 1,
                                 squadNode: scenario.policeNode, squadPath: p.nodes,
                                 squadTravelTotal: p.nodes.isEmpty ? 0 : travel, squadTravelDone: 0,
                                 activeAt: 0, closeAt: 0, expectedReturnAt: 0, underlingName: nil)
        if p.nodes.isEmpty {
            ck.activeAt = elapsedMinutes
            ck.closeAt = elapsedMinutes + Rules.checkpointDurationMinutes
        }
        mech.checkpoint = ck
        let setup = Dialogue.pick(7110, ["2": GameModel.directionName(dir)],
                                  fallback: "알겠습니다. \(GameModel.directionName(dir))의 방향에 검문소를 설치 하겠습니다!")
        let depart = Dialogue.pick(7170, fallback: "경찰대, 검문소로 출발합니다.")
        enqueue("검문소 설치", image: "EVENT07",
                message: "\(setup)\n\(depart) (\(nodeLabel(node)) · \(GameModel.directionShortName(dir)) 방향)",
                focus: node, sfx: "PATOCAR")
        if ck.phase == 2 {
            enqueue("경찰대 검문 개시", image: "EVENT07",
                    message: Dialogue.pick(7380, ["5": nodeLabel(node)], fallback: "경찰대가 \(nodeLabel(node))에서 검문을 시작합니다."),
                    focus: node, sfx: "PATOCAR")
            if thief.node == node { resolveSquadCheck() }
        }
    }

    /// 경찰대 검문소 유닛의 이동·검문·자동 폐쇄·복귀·미도착 보고.
    private func processCheckpoint(minutes: Double) {
        guard var ck = mech.checkpoint else { return }
        switch ck.phase {
        case 1:
            let prev = ck.squadTravelDone
            ck.squadTravelDone = min(ck.squadTravelTotal, prev + minutes)
            if ck.squadTravelDone >= ck.squadTravelTotal - 0.0001 {
                ck.phase = 2
                ck.squadNode = ck.node
                ck.squadPath = []
                ck.activeAt = elapsedMinutes
                ck.closeAt = elapsedMinutes + Rules.checkpointDurationMinutes
                mech.checkpoint = ck
                enqueue("경찰대 검문 개시", image: "EVENT07",
                        message: Dialogue.pick(7380, ["5": nodeLabel(ck.node)], fallback: "경찰대가 \(nodeLabel(ck.node))에서 검문을 시작합니다."),
                        focus: ck.node, sfx: "PATOCAR")
                if thief.node == ck.node { resolveSquadCheck() }
                return
            }
        case 2:
            if elapsedMinutes >= ck.closeAt {
                ck.phase = 3
                let back = shortestPath(from: ck.node, to: scenario.policeNode)
                ck.squadPath = back.nodes
                ck.squadTravelTotal = max(1.0, Double(back.cost) * Rules.travelMinutesPerPixel * Rules.squadSpeedFactor)
                ck.squadTravelDone = 0
                ck.expectedReturnAt = elapsedMinutes + Int(ck.squadTravelTotal) + Rules.checkpointGraceMinutes
                mech.checkpoint = ck
                let notify = Dialogue.pick(7230, ["5": nodeLabel(ck.node)], fallback: "보고합니다. 현재 \(nodeLabel(ck.node))에서의 검문소를 폐쇠할 시간이 되었습니다.")
                let closeLine = Dialogue.pick(7120, fallback: "알겠습니다. 검문소를 폐쇠합니다. 서로 돌아오겠습니다.")
                let endLine = Dialogue.pick(7360, fallback: "경찰대 검문이 종료 되었습니다. 서로 돌아옵니다.")
                let carry = ck.underlingName != nil ? "\n" + Dialogue.pick(7370, fallback: "경찰대가 [Q]의 부하를 연행하며 서로 돌아 오고 있습니다.") : ""
                enqueue("검문소 자동 폐쇄", image: "EVENT07", message: "\(notify)\n\(closeLine)\n\(endLine)\(carry)", sfx: "PATOCAR")
                return
            }
        case 3:
            let prev = ck.squadTravelDone
            ck.squadTravelDone = min(ck.squadTravelTotal, prev + minutes)
            if ck.squadTravelDone >= ck.squadTravelTotal - 0.0001 {
                let late = elapsedMinutes > ck.expectedReturnAt
                let ul = ck.underlingName
                mech.checkpoint = nil
                if let ul = ul {
                    if let u = underlings.firstIndex(where: { $0.name == ul }) { underlings[u].captured = true }
                    enqueue("경찰대 복귀", image: "EVENT11",
                            message: "경찰대가 [Q]의 부하 \(ul)를 경찰서로 연행했습니다.", sfx: "HANKOU")
                } else if late {
                    let t: String
                    if Bool.random() {
                        t = Dialogue.message(7240, ["1": "경찰대", "5": nodeLabel(ck.node)],
                                             fallback: "보고합니다. %5에 도착예정인 %1형사가, 도착하지 않았습니다.")
                    } else {
                        t = Dialogue.pick(7210, ["1": "경찰대"], fallback: "경찰서에 도착예정인 %1형사가 도착하지 않았습니다.")
                    }
                    enqueue("미도착 보고", image: "EVENT07", message: t, sfx: "IBIKI")
                }
                return
            }
        default:
            break
        }
        mech.checkpoint = ck
    }

    /// [Q]가 검문 중인 검문소 거점으로 들어왔을 때의 판정.
    private func resolveSquadCheck() {
        guard let ck = mech.checkpoint, ck.phase == 2, phase == .playing, pendingPhase == nil else { return }
        let from = thief.prevNode ?? ck.node
        let matched = compassDirection(from: from, to: ck.node) == ck.direction
        let chance = matched ? Rules.squadCheckChanceMatched : Rules.squadCheckChanceMismatch
        if Double.random(in: 0..<1) < chance {
            triggerVictory(staffIndex: nil, bySquad: true)
            return
        }
        // 검문 실패: [Q]가 검문소를 파괴하고 도주. 동행 부하가 있으면 경찰대가 연행한다.
        var ck2 = ck
        if ck2.underlingName == nil,
           let u = underlings.firstIndex(where: { !$0.captured && $0.node == ck.node }),
           Double.random(in: 0..<1) < Rules.squadUnderlingChance {
            underlings[u].captured = true
            ck2.underlingName = underlings[u].name
        }
        ck2.phase = 3
        let back = shortestPath(from: ck.node, to: scenario.policeNode)
        ck2.squadPath = back.nodes
        ck2.squadTravelTotal = max(1.0, Double(back.cost) * Rules.travelMinutesPerPixel * Rules.squadSpeedFactor)
        ck2.squadTravelDone = 0
        ck2.expectedReturnAt = elapsedMinutes + Int(ck2.squadTravelTotal) + Rules.checkpointGraceMinutes
        mech.checkpoint = ck2
        let candidates = (adjacency[ck.node] ?? []).map { $0.to }.filter { $0 != from }
        let escape = candidates.randomElement() ?? ck.node
        thief.prevNode = thief.node
        thief.node = escape
        thief.path = []
        thief.stepTimer = Rules.thiefHopMinutes
        thief.dwell = 120
        if thief.visible { thief.lastKnownNode = escape }
        let carry = ck2.underlingName != nil ? "\n" + Dialogue.pick(7370, fallback: "경찰대가 [Q]의 부하를 연행하며 서로 돌아 오고 있습니다.") : ""
        let breakLine = Dialogue.pick(7420, fallback: "검문소가 파괴되었습니다. [Q]가 도주했습니다.")
        enqueue("검문소 파괴", image: "EVENT13",
                message: "\(breakLine)\(carry)\n[Q]는 \(nodeLabel(escape)) 방향으로 향하고 있습니다.",
                focus: escape, sfx: "IBIKI", bgm: "BAD")
    }

    /// 검문소 수동 폐쇄: 경찰대를 즉시 복귀시킨다.
    func closeCheckpointNow() {
        guard var ck = mech.checkpoint, ck.phase == 2 else { return }
        ck.phase = 3
        let back = shortestPath(from: ck.node, to: scenario.policeNode)
        ck.squadPath = back.nodes
        ck.squadTravelTotal = max(1.0, Double(back.cost) * Rules.travelMinutesPerPixel * Rules.squadSpeedFactor)
        ck.squadTravelDone = 0
        ck.expectedReturnAt = elapsedMinutes + Int(ck.squadTravelTotal) + Rules.checkpointGraceMinutes
        mech.checkpoint = ck
        let closeLine = Dialogue.pick(7130, fallback: "알겠습니다. 현재의 검문소를 폐쇠합니다. 서로 돌아 오겠습니다.")
        let endLine = Dialogue.pick(7360, fallback: "경찰대 검문이 종료 되었습니다. 서로 돌아옵니다.")
        enqueue("검문소 폐쇄", image: "EVENT07", message: "\(closeLine)\n\(endLine)", sfx: "PATOCAR")
    }

    /// 경찰대 상태 표시 문자열(경찰서 패널·상태 필용).
    var squadStatusText: String {
        guard let ck = mech.checkpoint else { return "대기" }
        switch ck.phase {
        case 1: return "검문소로 이동중"
        case 2: return "검문중 · \(GameModel.directionShortName(ck.direction))"
        case 3: return ck.underlingName == nil ? "경찰서로 복귀중" : "부하 연행 복귀중"
        default: return "대기"
        }
    }

    var squadStatusDetail: String {
        guard let ck = mech.checkpoint else { return "경찰서 대기중" }
        switch ck.phase {
        case 1: return "\(nodeLabel(ck.node)) 검문소로 출발 — 남은 \(Int(max(0, ck.squadTravelTotal - ck.squadTravelDone)))분"
        case 2: return "\(nodeLabel(ck.node)) 검문중 — 자동 폐쇄까지 \(max(0, ck.closeAt - elapsedMinutes))분"
        case 3: return "경찰서로 복귀중 — 남은 \(Int(max(0, ck.squadTravelTotal - ck.squadTravelDone)))분"
        default: return "경찰서 대기중"
        }
    }

    func commandArrest(_ i: Int) {
        guard canAct(i) else { return }
        let node = staff[i].node
        if thief.node == node {
            _ = attemptArrest(i)
            return
        }
        if let u = underlings.firstIndex(where: { !$0.captured && $0.node == node }) {
            captureUnderling(staffIndex: i, underlingIndex: u)
            return
        }
        enqueue("체포 불가", image: "EVENT08",
                message: "보스, \(nodeLabel(node))에는 [Q]가 없습니다.\n섣불리 사람을 체포하면 사표를 써야 합니다!", focus: node)
    }

    // MARK: 체포 판정 / 검문소

    /// [Q]와 같은 거점에 있는 형사가 체포를 시도한다. 성공 시 승리, 실패 시 [Q]가 인접 거점으로 도주한다.
    @discardableResult
    private func attemptArrest(_ i: Int) -> Bool {
        guard phase == .playing, pendingPhase == nil else { return false }
        let node = staff[i].node
        let helpers = staff.indices.filter { $0 != i && staff[$0].node == node && staff[$0].status == 0 }.count
        let chance = min(0.95, Rules.arrestBaseChance
                         + Double(helpers) * Rules.arrestPerExtraStaff
                         + Double(insight(i)) * Rules.arrestPerInsight)
        if Double.random(in: 0..<1) < chance {
            triggerVictory(staffIndex: i)
            return true
        }
        mech.arrestFailures += 1
        let candidates = (adjacency[node] ?? []).map { $0.to }.filter { to in
            !staff.contains(where: { $0.node == to })
        }
        let escape = candidates.randomElement() ?? node
        thief.prevNode = thief.node
        thief.node = escape
        thief.path = []
        thief.stepTimer = Rules.thiefHopMinutes
        thief.dwell = 120
        if thief.visible { thief.lastKnownNode = thief.node }
        let line = Dialogue.pick(7200, ["5": nodeLabel(node)], fallback: "보고합니다! \(nodeLabel(node))지역에서 [Q]의 체포에 실패하였습니다!")
        enqueue("체포 실패", image: "EVENT08",
                message: "\(line)\n[Q]가 \(nodeLabel(escape)) 방향으로 도주했습니다.",
                focus: escape, sfx: "IBIKI", bgm: "HANKOU")
        return false
    }

    /// 형사가 있는 거점에 [Q]가 들어오면 확률적으로 열기구를 타고 다른 거점으로 도주한다.
    private func balloonEscape() {
        let cur = thief.node
        let pool = (scenario.museumNodes + [scenario.hotelNode, scenario.hideoutNode] + scenario.exitNodes).filter { $0 != cur }
        let dest = pool.randomElement() ?? cur
        thief.prevNode = cur
        thief.node = dest
        thief.path = []
        thief.stepTimer = Rules.thiefHopMinutes
        thief.dwell = 180
        if thief.visible { thief.lastKnownNode = dest }
        let roll = Int.random(in: 0..<4)
        let line: String
        if roll == 0 {
            line = Dialogue.message(7250, fallback: "보고합니다. [Q]가 기구를 이용해서 도주했습니다!")
        } else if roll == 1 {
            line = Dialogue.message(7440, fallback: "[Q]가 기구를 타고 도주했습니다.")
        } else {
            line = Dialogue.pick(6600, ["5": nodeLabel(dest)], fallback: "보스, [Q]가 기구를 타고 \(nodeLabel(dest))지역으로 도주하였습니다.")
        }
        enqueue("기구 도주", image: "EVENT14",
                message: "\(line)\n[Q]의 행방: \(nodeLabel(dest)) · 급히 이동지시를 하십시요!",
                focus: dest, sfx: "BALLOON")
    }

    // MARK: 행동 판정

    private func resolveInvestigate(_ i: Int) {
        let node = staff[i].node
        let label = nodeLabel(node)
        // 1) 괴도Q가 이곳에 있다
        if thief.node == node {
            triggerVictory(staffIndex: i)
            return
        }
        // 2) 부하가 이곳에 있다
        if let u = underlings.firstIndex(where: { !$0.captured && $0.node == node }) {
            captureUnderling(staffIndex: i, underlingIndex: u)
            return
        }
        // 3) 아지트가 이곳에 있다
        if node == scenario.hideoutNode && !hideoutFound {
            hideoutFound = true
            let line = Dialogue.pick(3400, ["5": label], fallback: "보스, \(label)에서 아지트를 발견하였습니다.")
            enqueue("아지트 발견", image: "EVENT05",
                    message: "\(line)\n이제 탐지기가 [Q]를 놓치지 않습니다.",
                    focus: node, sfx: "HANNOU")
            return
        }
        // 4) 탐문 결과 — 원작 3100/3200/3300 블록 + ability3[1] 정보 입수 확률(seg11:0x3406)
        //    원작: `rand()%256 < ability3[1]`일 때만 3100 제보를 띄우며, 시각(game+0x2a+2)이 7~21시면 임계를 절반으로 줄인다.
        let roll = Double.random(in: 0..<1)
        let threshold = 0.32 + Double(insight(i)) * 0.055
        let hour = Int(elapsedMinutes / 60) % 24
        let tipChance = Double(def(i)?.tipRate ?? 0) / 256.0 * ((hour >= 7 && hour < 22) ? 0.5 : 1.0)
        if roll < threshold {
            let hop = firstHop(from: node, to: thief.node)
            let line = Dialogue.pick(3200, ["7": nodeLabel(hop)], fallback: "보스, 탐문결과 괴한은 \(nodeLabel(hop)) 방면에 있답니다.")
            enqueue("탐문 결과", image: "EVENT02", message: line, focus: hop)
        } else if roll < threshold + tipChance {
            if let u = underlings.first(where: { !$0.captured }) {
                let line = Dialogue.pick(3100, ["5": nodeLabel(u.node)], fallback: "보스, 이곳 \(nodeLabel(u.node)) 근처에 수상한 사람이 있다는 보고입니다.")
                enqueue("제보 입수", image: "EVENT12", message: line, focus: u.node)
            } else {
                let line = Dialogue.pick(3300, ["5": label], fallback: "보스, \(label) 지역에서는 유력한 정보를 입수할수 없습니다.")
                enqueue("탐문 결과", image: "EVENT03", message: line, focus: node)
            }
        } else if roll < threshold + tipChance + 0.40 {
            jamDetector(minutes: Int.random(in: Rules.detectorJamMinutes), announce: true)
        } else {
            let line = Dialogue.pick(3300, ["5": label], fallback: "보스, \(label) 지역에서는 유력한 정보를 입수할수 없습니다.")
            enqueue("탐문 결과", image: "EVENT03", message: line, focus: node)
        }
    }

    private func resolveSearch(_ i: Int) {
        let node = staff[i].node
        let label = nodeLabel(node)
        if thief.node == node {
            triggerVictory(staffIndex: i)
            return
        }
        if node == scenario.hideoutNode {
            hideoutFound = true
            let line = Dialogue.pick(3400, ["5": label], fallback: "보스, \(label)에서 아지트를 발견하였습니다.")
            enqueue("아지트 발견", image: "EVENT09",
                    message: "\(line)\n이제 탐지기가 [Q]를 놓치지 않습니다.",
                    focus: node, sfx: "HANNOU")
        } else {
            let line = Dialogue.pick(3500, ["5": label], fallback: "보스, \(label) 지역에서 아지트를 발견할수 없습니다.")
            enqueue("수색 결과", image: "EVENT10", message: line, focus: node)
        }
    }

    private func resolveInterrogate(_ i: Int) {
        let nm = staff[i].underlingName ?? "부하"
        // 원작 취조(seg11:0x713e): 3틱마다 `rand()%256 < ability3[2]`이면 자백(4000) → 아지트 공개,
        // 실패하면 4100("자백하지 않습니다")을 띄우고 부하는 그대로 두어 재시도할 수 있다.
        // 아지트를 이미 찾은 뒤에는 4200("심문 무의미")으로 끝낸다.
        if hideoutFound {
            staff[i].hasUnderling = false
            staff[i].underlingName = nil
            if let u = underlings.firstIndex(where: { $0.name == nm }) {
                underlings[u].interrogated = true
            }
            let line = Dialogue.pick(4200, ["4": nm], fallback: "보스, \(nm)는 더이상 심문할 필요가 없습니다.")
            enqueue("취조 완료", image: "EVENT12", message: line)
        } else if Int.random(in: 0..<256) < (def(i)?.confessRate ?? 0) {
            staff[i].hasUnderling = false
            staff[i].underlingName = nil
            if let u = underlings.firstIndex(where: { $0.name == nm }) {
                underlings[u].interrogated = true
            }
            hideoutFound = true
            let hl = nodeLabel(scenario.hideoutNode)
            let line = Dialogue.pick(4000, ["4": nm, "7": hl], fallback: "보스, \(nm)가 실토했습니다. 아지트의 위치는 \(hl) 지역입니다!")
            enqueue("자백", image: "EVENT12", message: line, focus: scenario.hideoutNode, sfx: "HANNOU")
        } else {
            let line = Dialogue.pick(4100, ["4": nm], fallback: "보스, \(nm)가 자백하지 않습니다.")
            enqueue("자백 실패", image: "EVENT12", message: line)
        }
    }

    // MARK: 괴도Q AI

    private func processThief(minutes: Double) {
        if thief.path.isEmpty {
            // 출구 도주 시도: 형사가 없으면 잠시 대기 후 출구로 도주(수사 실패)
            if scenario.exitNodes.contains(thief.node),
               !staff.contains(where: { $0.node == thief.node && [0, 2, 3, 4, 5].contains($0.status) }) {
                thief.dwell -= minutes
                if thief.dwell <= 0 {
                    let base = Dialogue.pick(8300, fallback: "이...이..이럴수가!  [Q]는 출구로 도주했다!    도대채 한일이뭐냐!")
                    let report = Dialogue.message(7260, fallback: "")
                    let msg = report.isEmpty ? base : report + "\n" + base
                    triggerDefeat(message: msg, title: "[Q] 출구 도주")
                }
                return
            }
            thief.dwell -= minutes
            if thief.dwell <= 0 { planThiefRoute() }
            return
        }
        thief.stepTimer -= minutes
        if thief.stepTimer <= 0 {
            let next = thief.path.removeFirst()
            thief.prevNode = thief.node
            thief.node = next
            thief.stepTimer = Rules.thiefHopMinutes
            if thief.visible { thief.lastKnownNode = thief.node }
            // 1) 경찰대 검문소 검문
            if let ck = mech.checkpoint, ck.phase == 2, ck.node == next {
                resolveSquadCheck()
                if pendingPhase != nil || phase != .playing || thief.node != next { return }
            }
            // 2) 같은 거점에 형사가 있으면 열기구로 도주할 수 있다
            let company = staff.contains { $0.node == next && [0, 2, 3, 4, 5].contains($0.status) }
            if company, Double.random(in: 0..<1) < Rules.balloonEscapeChance {
                balloonEscape()
                return
            }
            if thief.path.isEmpty {
                if scenario.exitNodes.contains(thief.node) {
                    thief.dwell = Double(Int.random(in: Rules.exitEscapeDwell))
                } else {
                    thief.dwell = Double(Int.random(in: Rules.thiefTargetDwell))
                }
                if scenario.museumNodes.contains(thief.node) || thief.node == scenario.hotelNode {
                    crimes += 1
                    enqueue("범행 발생", image: "EVENT01",
                            message: "보스! \(nodeLabel(thief.node))에서 괴도Q의 범행이 발생했습니다! (피해 \(crimes)건)\n" + Dialogue.pick(7050, fallback: "[Q]! 뭐 털렸어.. 빨리 경찰대를 급파하고 출구를 봉쇄해!"),
                            focus: thief.node, sfx: "PUCHI")
                } else if Double.random(in: 0..<1) < 0.55 {
                    let card = nodeLabel(thief.node).contains("선착장") ? "EVENT04" : "EVENT03"
                    enqueue("목격 정보", image: card,
                            message: "[Q]와 비슷한 인물이 \(nodeLabel(thief.node))에서 배회하고 있답니다. 보스.",
                            focus: thief.node)
                }
            }
        }
    }

    private func planThiefRoute() {
        let roll = Double.random(in: 0..<1)
        var target = scenario.hideoutNode
        if !scenario.exitNodes.isEmpty && elapsedMinutes >= 720 && roll > 0.80 {
            target = scenario.exitNodes.randomElement() ?? scenario.hideoutNode
        } else if roll < 0.28 {
            target = scenario.hideoutNode
        } else if roll < 0.70 {
            let pool = scenario.museumNodes + [scenario.hotelNode]
            target = pool.randomElement() ?? scenario.hideoutNode
        } else {
            let pool = scenario.nodes.filter { $0.cls >= 1795 && $0.cls <= 1805 }.map { $0.idx }
            target = pool.randomElement() ?? scenario.hideoutNode
        }
        if target == thief.node {
            thief.dwell = Double(Int.random(in: Rules.thiefIdleDwell))
            return
        }
        let r = route(from: thief.node, to: target)
        if r.blocked || r.nodes.isEmpty {
            // 대중교통 운행 종료 등으로 지금은 갈 수 없다 → 잠시 대기 후 재계획
            thief.dwell = Double(Int.random(in: 30...60))
            return
        }
        thief.target = target
        thief.path = r.nodes
        thief.stepTimer = Rules.thiefHopMinutes
        thief.dwell = 0
    }

    // MARK: 부하 AI

    private func processUnderlings(minutes: Double) {
        for u in underlings.indices where !underlings[u].captured {
            underlings[u].moveTimer -= minutes
            if underlings[u].moveTimer <= 0 {
                let cur = underlings[u].node
                if let e = (adjacency[cur] ?? []).randomElement() {
                    underlings[u].node = e.to
                }
                underlings[u].moveTimer = Double(Int.random(in: Rules.underlingMoveInterval))
            }
        }
    }

    // MARK: 탐지기

    private func processDetector(minutes: Double) {
        let functional = !mech.transmitterDead && !mech.detectorDead
        if functional && !hideoutFound {
            jamCheckTimer -= minutes
            if jamCheckTimer <= 0 {
                jamCheckTimer = 60
                if elapsedMinutes >= jamUntil && Double.random(in: 0..<1) < Rules.detectorJamChance {
                    jamDetector(minutes: Int.random(in: Rules.detectorJamMinutes), announce: true)
                }
            }
        }
        let jammed = !hideoutFound && elapsedMinutes < jamUntil
        let shouldSee = hideoutFound || (functional && !jammed)
        if shouldSee {
            if wasJammed && !hideoutFound {
                wasJammed = false
                thief.visible = true
                thief.lastKnownNode = thief.node
                let line = Dialogue.pick(1706, ["5": nodeLabel(thief.node)], fallback: "보스, [Q]의 탐지에 성공했습니다!")
                enqueue("탐지기 복구", image: "EVENT07", message: line, focus: thief.node, sfx: "U")
            } else {
                thief.visible = true
                thief.lastKnownNode = thief.node
            }
        } else {
            wasJammed = wasJammed && jammed
            thief.visible = false
        }
    }

    private func jamDetector(minutes: Int, announce: Bool) {
        if hideoutFound { return }
        if elapsedMinutes < jamUntil { return }
        jamUntil = elapsedMinutes + minutes
        wasJammed = true
        thief.visible = false
        thief.lastKnownNode = thief.node
        if announce {
            let line = Dialogue.pick(1806, ["5": nodeLabel(thief.node)], fallback: "보스, 탐지기에서 [Q]가 실종되었습니다!")
            enqueue("탐지기 이상", image: "EVENT06",
                    message: "\(line)\n탐문수사로 행방을 추적하십시요.", sfx: "IBIKI")
        }
    }

    // MARK: 주민신고

    private func processReports(minutes: Double) {
        reportTimer -= minutes
        guard reportTimer <= 0 else { return }
        reportTimer = Double(Int.random(in: Rules.residentReportInterval))
        guard phase == .playing, pendingPhase == nil, activeEvent == nil, events.isEmpty else { return }
        guard let spot = (adjacency[thief.node] ?? []).randomElement()?.to else { return }
        let hop = firstHop(from: spot, to: thief.node)
        let line = Dialogue.pick(7220, ["8": nodeLabel(spot), "7": nodeLabel(hop)],
                                 fallback: "\(nodeLabel(spot))에서 주민신고가 접수 되었습니다. 수상한 남자가 \(nodeLabel(hop))방향으로 이동했습니다.")
        enqueue("주민신고", image: "EVENT12", message: line, focus: spot)
    }

    // MARK: 피로 경고

    private func processFatigueWarnings(minutes: Double) {
        for i in staff.indices where staff[i].status == 0 && staff[i].stamina < Rules.fatigueWarnThreshold {
            fatigueWarnTimers[i] -= minutes
            if fatigueWarnTimers[i] <= 0 && activeEvent == nil && events.isEmpty {
                fatigueWarnTimers[i] = 240
                let line = Dialogue.pick(2400, ["3": staffName(i)], fallback: "보스, \(staffName(i))이 피로해 보입니다. 휴식명령을 내려주십시요.")
                enqueue("피로 경고", image: faceName(i), message: line, focus: staff[i].node)
                break
            }
        }
    }

    // MARK: 승리 / 패배

    private func triggerVictory(staffIndex i: Int?, bySquad: Bool = false) {
        guard phase == .playing, pendingPhase == nil else { return }
        pendingPhase = .victory
        let label = nodeLabel(thief.node)
        let who = bySquad ? "경찰대" : staffName(i ?? selectedStaff)
        arrestCredit = who
        log.append("[검거] \(who)가 \(label)에서 [Q]를 체포했습니다.")
        let msg: String
        if bySquad {
            msg = Dialogue.pick(7100, fallback: "보고합니다! 경찰대가 [Q]를 체포하였습니다!")
        } else {
            msg = Dialogue.pick(6800, ["5": label], fallback: "좋아! 보스, [Q]를 체포했습니다.")
        }
        let arrested = Dialogue.message(7460, fallback: "[괴도Q]가 체포되었습니다.")
        let groan = Dialogue.message(Bool.random() ? 8360 : 8370, fallback: "아..")
        enqueue("괴도Q 검거", image: "EVENT16",
                message: "\(msg)\n\(arrested)\n[괴도Q] \(groan)\n검거 장소: \(label) · 담당: \(who)",
                button: "좋았어!", focus: thief.node, sfx: "HANKOU", bgm: "TAIHO")
    }

    private func triggerDefeat(message: String, title: String = "수사 실패") {
        guard phase == .playing, pendingPhase == nil else { return }
        pendingPhase = .defeat
        defeatMessage = message
        defeatTitle = title
        log.append("[실패] \(message)")
        enqueue(title, image: "EVENT14", message: message, button: "…", sfx: "GAMEOVER", bgm: "GAMEOVER")
    }

    // MARK: 이벤트 큐

    func enqueue(_ title: String, image: String?, message: String, button: String = "알았다",
                 focus: Int? = nil, sfx: String? = nil, bgm: String? = nil) {
        let ev = GameEvent(title: title, image: image, message: message, button: button, focus: focus, sfx: sfx, bgm: bgm)
        log.append("[\(title)] \(message.replacingOccurrences(of: "\n", with: " "))")
        if activeEvent == nil {
            activeEvent = ev
            if let f = focus { self.focus(on: f) }
        } else {
            events.append(ev)
        }
    }

    func dismissEvent() {
        activeEvent = events.isEmpty ? nil : events.removeFirst()
        if let ev = activeEvent, let f = ev.focus { focus(on: f) }
        if activeEvent == nil, let p = pendingPhase {
            phase = p
            pendingPhase = nil
        }
    }

    // MARK: 포커스 / 알림

    func focus(on nodeIdx: Int) {
        focusNode = nodeIdx
        focusTick &+= 1
    }

    func setNotice(_ text: String) {
        notice = text
        noticeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                if self?.notice == text { self?.notice = nil }
            }
        }
        noticeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }

    // MARK: 위치 계산 (지도 렌더링용)

    func staffPosition(_ i: Int) -> CGPoint {
        let s = staff[i]
        guard s.status == 1 || s.status == 6, !s.path.isEmpty, s.travelTotal > 0 else {
            return node(s.node)?.point ?? .zero
        }
        let frac = min(1, max(0, s.travelDone / s.travelTotal))
        let seq = [s.node] + s.path
        var costs: [Double] = []
        for k in 0..<(seq.count - 1) {
            costs.append(Double(edgeCost(seq[k], seq[k + 1]) ?? 1))
        }
        let total = max(costs.reduce(0, +), 1)
        var remaining = frac * total
        for k in 0..<costs.count {
            if remaining <= costs[k] || k == costs.count - 1 {
                let t = costs[k] > 0 ? min(1, remaining / costs[k]) : 1
                if let r = scenario.routes?["\(seq[k])-\(seq[k + 1])"],
                   let p = pointAlongRoute(r, fraction: t) {
                    return p
                }
                let a = node(seq[k])?.point ?? .zero
                let b = node(seq[k + 1])?.point ?? .zero
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            remaining -= costs[k]
        }
        return node(seq.last ?? s.node)?.point ?? .zero
    }

    /// 선택된 형사의 이동 경로(현재 위치 + 남은 거점들). 이동중이 아니면 nil.
    /// 원작 경로 폴리라인이 있으면 도로를 따라가는 폴리라인으로 반환한다.
    func selectedRoute() -> [CGPoint]? {
        let s = selectedState
        guard s.status == 1 || s.status == 6, !s.path.isEmpty else { return nil }
        var pts: [CGPoint] = [staffPosition(selectedStaff)]
        var prev = s.node
        for n in s.path {
            if let r = scenario.routes?["\(prev)-\(n)"], r.count >= 2 {
                for p in r { pts.append(CGPoint(x: p[0], y: p[1])) }
            } else if let p = node(n)?.point {
                pts.append(p)
            }
            prev = n
        }
        return pts
    }

    /// 폴리라인 위의 진행률(0...1) 지점.
    private func pointAlongRoute(_ r: [[Int]], fraction: Double) -> CGPoint? {
        guard r.count >= 2 else { return nil }
        var segs: [Double] = []
        var total = 0.0
        for k in 0..<(r.count - 1) {
            let d = hypot(Double(r[k][0] - r[k + 1][0]), Double(r[k][1] - r[k + 1][1]))
            segs.append(d); total += d
        }
        guard total > 0 else { return nil }
        var remain = min(1, max(0, fraction)) * total
        for k in 0..<segs.count {
            if remain <= segs[k] || k == segs.count - 1 {
                let t = segs[k] > 0 ? min(1, remain / segs[k]) : 1
                let a = r[k], b = r[k + 1]
                return CGPoint(x: Double(a[0]) + Double(b[0] - a[0]) * t,
                               y: Double(a[1]) + Double(b[1] - a[1]) * t)
            }
            remain -= segs[k]
        }
        return nil
    }

    func staffStatusColor(_ i: Int) -> Color {
        switch staff[i].status {
        case 1, 6: return Color(red: 0.15, green: 0.4, blue: 0.95)
        case 2: return Color(red: 0.95, green: 0.6, blue: 0.1)
        case 3, 4, 5: return Color(red: 0.6, green: 0.25, blue: 0.85)
        case 7: return Color(red: 0.0, green: 0.55, blue: 0.62)
        default: return Color(red: 0.1, green: 0.65, blue: 0.3)
        }
    }

    // MARK: 지도 탭

    /// 지도에서 거점을 탭했을 때: 선택된 형사에게 그 거점으로 이동 명령.
    func tapNode(_ idx: Int) {
        guard phase == .playing, activeEvent == nil else { return }
        guard nodeByIndex[idx] != nil else { return }
        if showStreetMenu { showStreetMenu = false }
        commandMove(selectedStaff, to: idx)
    }

    // MARK: 저장 / 불러오기

    func snapshot() -> GameSnapshot {
        GameSnapshot(scenarioIndex: scenarioIndex, remainingSeconds: remainingSeconds, speedIndex: speedIndex,
                     staff: staff, thief: thief, underlings: underlings, hideoutFound: hideoutFound,
                     jamUntil: jamUntil, elapsedMinutes: elapsedMinutes, crimes: crimes, log: log,
                     selectedStaff: selectedStaff, mechanics: mech, arrestCredit: arrestCredit)
    }

    func restore(_ snap: GameSnapshot) {
        remainingSeconds = snap.remainingSeconds
        elapsedMinutes = snap.elapsedMinutes
        speedIndex = min(max(snap.speedIndex, 0), max(library.data.speedMultipliers.count - 1, 0))
        staff = snap.staff
        staffFatigue = Array(repeating: 0, count: snap.staff.count)
        staffIdleTicks = Array(repeating: 0, count: snap.staff.count)
        staffYawned = Array(repeating: false, count: snap.staff.count)
        staffRemark = nil
        thief = snap.thief
        underlings = snap.underlings
        hideoutFound = snap.hideoutFound
        jamUntil = snap.jamUntil
        crimes = snap.crimes
        log = snap.log
        mech = snap.mechanics ?? MechanicsState()
        arrestCredit = snap.arrestCredit
        if snap.mechanics == nil {
            let m = elapsedMinutes % 1440
            mech.subwayRunning = m >= Rules.subwayOpenMinute && m < Rules.subwayCloseMinute
            mech.ferryRunning = m >= Rules.ferryOpenMinute && m < Rules.ferryCloseMinute
        }
        selectedStaff = min(max(snap.selectedStaff, 0), max(snap.staff.count - 1, 0))
        phase = .playing
        pendingPhase = nil
        defeatMessage = nil
        defeatTitle = nil
        events = []
        activeEvent = nil
        showCheckpointPicker = false
        fatigueWarnTimers = Array(repeating: 0, count: max(staff.count, 1))
        wasJammed = elapsedMinutes < jamUntil
        syncStaminaFromFatigue()
    }

    @discardableResult
    func save(slot: Int) -> Bool {
        let ok = SaveManager.save(snapshot: snapshot(), scenarioIndex: scenarioIndex,
                                  scenarioTitle: scenario.title, slot: slot)
        setNotice(ok ? "제 \(slot)번 슬롯에 저장하였습니다." : "저장에 실패하였습니다.")
        return ok
    }

    func load(slot: Int) {
        guard let saved = SaveManager.load(slot: slot) else {
            setNotice("\(Dialogue.systemMessage(61209, fallback: "수사번호가 틀렸습니다. 다시 입력해 주십시요.")) (SLOT \(slot))")
            return
        }
        guard saved.scenarioIndex == scenarioIndex else {
            setNotice("\(Dialogue.systemMessage(61205, fallback: "동시에 지도의 수사를 재개할수 없습니다."))\n다른 수사 파일의 저장입니다. 타이틀의 [이어하기]를 이용하십시요.")
            return
        }
        restore(saved.state)
        showSaveLoad = nil
        setNotice("\(Dialogue.systemMessage(61211, fallback: "게임 준비가 완료 되었습니다.")) — 제 \(slot)번 슬롯을 불러왔습니다. (\(saved.scenarioTitle))")
    }

    // MARK: 디버그 훅 (시뮬레이터 검증용)

    func debugSkipEvents() {
        events = []
        activeEvent = nil
    }

    func debugForceVictory() {
        debugSkipEvents()
        if let i = staff.indices.first {
            staff[i].node = thief.node
            staff[i].status = 0
            staff[i].path = []
            selectedStaff = i
            log.append("[검거] \(staffName(i))가 \(nodeLabel(thief.node))에서 [Q]를 체포했습니다.")
        }
        pendingPhase = nil
        phase = .victory
    }

    func debugForceDefeat() {
        debugSkipEvents()
        remainingSeconds = 0
        pendingPhase = nil
        phase = .defeat
    }

    func debugAdvance(minutes: Int) {
        advance(minutes: Double(minutes))
    }

    /// 검증용 데모: 0번 형사를 Q 인근으로 이동시키고 시간을 진행시켜 이동/경로 표시를 확인한다.
    func debugDemoPlay() {
        if let target = scenario.nodes.filter({ $0.cls >= 1795 && $0.cls <= 1805 && $0.idx != scenario.policeNode }).sorted(by: { $0.idx < $1.idx }).first {
            commandMove(0, to: target.idx)
        }
        if staff.count > 1 {
            commandInvestigate(1)
        }
        debugAdvance(minutes: 40)
    }

    /// 검증용: 선택 형사에게 가까운 다른 거점을 목적지로 지정한다(이동은 진행하지 않음).
    func debugSetDest() {
        debugSkipEvents()
        let i = min(max(selectedStaff, 0), max(staff.count - 1, 0))
        guard let cur = node(staff[i].node) else { return }
        let cands = scenario.nodes.filter { $0.idx != cur.idx && abs($0.x - cur.x) < 260 && abs($0.y - cur.y) < 220 }
            .sorted { abs($0.x - cur.x) + abs($0.y - cur.y) < abs($1.x - cur.x) + abs($1.y - cur.y) }
        for c in cands.prefix(6) {
            commandMove(i, to: c.idx)
            if staff[i].dest != nil { break }
        }
    }

    /// 검증용: 선택 형사 자리에 검문소를 즉시 설치하고 경찰대를 출발시킨다.
    func debugPlaceCheckpoint(direction: Int = 2) {
        let i = min(max(selectedStaff, 0), max(staff.count - 1, 0))
        debugSkipEvents()
        staff[i].status = 0
        commandCheckpoint(i, direction: direction)
        debugSkipEvents()
        advance(minutes: Double(Rules.checkpointSetupMinutes))
        debugSkipEvents()
    }

    /// 검증용: 이벤트를 정리하며 게임 시간을 지정 시각(분)까지 진행시킨다.
    func debugSetElapsed(_ target: Int) {
        var guardCount = 0
        while elapsedMinutes < target && phase == .playing && guardCount < 400 {
            advance(minutes: 60)
            debugSkipEvents()
            guardCount += 1
        }
        debugSkipEvents()
    }
}
