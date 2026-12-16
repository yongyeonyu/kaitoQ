import SwiftUI
import UIKit

// MARK: - 모던 공통 컴포넌트 (다크 글래스 카드 · SF 타이포)

struct BevelBox<Content: View>: View {
    var fill: Color = Theme.card
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .glassCard(radius: 14, fill: fill)
    }
}

struct TitleStrip: View {
    let text: String
    var body: some View {
        HStack(spacing: 6) {
            Capsule().fill(Theme.accent).frame(width: 3, height: 12)
            Text(text)
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.text)
                .lineLimit(1)
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.045))
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 0.5) }
    }
}

struct WinButton: View {
    let title: String
    var fontSize: CGFloat = 11
    var enabled: Bool = true
    var highlight: Bool = false
    /// 터치 영역 최소 높이(아이폰 등 작은 화면에서 버튼을 키울 때 사용).
    var minHeight: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundColor(enabled ? (highlight ? Theme.accent : Theme.text) : Theme.sub.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: minHeight)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(highlight ? Theme.controlHi : Theme.control)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(highlight ? Theme.accent.opacity(0.8) : Theme.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

// MARK: - 상단 메뉴 바

struct TopBar: View {
    let onExit: () -> Void
    var zoom: CGFloat = 1
    var onZoomOut: () -> Void = {}
    var onZoomReset: () -> Void = {}
    var onZoomIn: () -> Void = {}
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        HStack(spacing: 4) {
            topButton("타이틀", action: onExit)
            topButton("저장") { model.showSaveLoad = .save; model.showStreetMenu = false }
            topButton("불러오기") { model.showSaveLoad = .load; model.showStreetMenu = false }
            topButton("수사판") { model.showBoard.toggle(); audio.playSFX("KAN") }
            topButton("거리 정보") { model.showStreetMenu.toggle(); audio.playSFX("KAN") }
            topButton("속도: \(model.speedName)") { model.cycleSpeed(); audio.playSFX("KAN") }
            topButton("음악 \(audio.musicEnabled ? "ON" : "OFF")") {
                audio.musicEnabled.toggle()
            }
            topButton("효과음 \(audio.sfxEnabled ? "ON" : "OFF")") { audio.sfxEnabled.toggle() }
            topButton("기능", highlight: model.showFeatureMenu) { model.showFeatureMenu.toggle(); audio.playSFX("KAN") }
            topButton("축소 −", action: onZoomOut)
            topButton(String(format: "%.1fx", zoom), highlight: zoom > 1.01, action: onZoomReset)
            topButton("확대 ＋", action: onZoomIn)
            Spacer(minLength: 4)
            Text("\(model.clockText) · 파노라마 탐정게임 괴도Q - [\(model.scenario.title)]")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.sub)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Theme.bar)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.stroke).frame(height: 0.5) }
    }

    private func topButton(_ title: String, highlight: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(highlight ? Theme.accent : Theme.text)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(highlight ? Theme.controlHi : Theme.control))
                .overlay(Capsule().stroke(highlight ? Theme.accent.opacity(0.75) : Theme.stroke, lineWidth: 0.8))
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - 하단 상태 바

struct BottomBar: View {
    @EnvironmentObject var model: GameModel

    var body: some View {
        HStack(spacing: 6) {
            Text(model.remainingText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(mechSummary)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(model.transmitterAlive && model.detectorAlive ? Theme.green : Theme.red)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .layoutPriority(1)
            Spacer(minLength: 4)
            Text("선택: \(model.selectedName) · \(model.nodeLabel(model.selectedState.node))")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Theme.sub.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(model.speedName)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Theme.controlHi))
                .overlay(Capsule().stroke(Theme.accent.opacity(0.55), lineWidth: 0.7))
            Text("NUM")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.sub)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Theme.control))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 0.7))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Theme.bar)
        .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 0.5) }
    }

    private var mechSummary: String {
        func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }
        var parts: [String] = []
        parts.append(model.transmitterAlive ? "발신기 \(hhmm(model.transmitterMinutesLeft))" : "발신기 정지")
        parts.append(model.detectorAlive ? "탐지기 \(hhmm(model.detectorMinutesLeft))" : "탐지기 정지")
        parts.append("경찰대 \(model.squadStatusText)")
        if model.hasSubway { parts.append(model.mech.subwayRunning ? "전철 운행중" : "전철 종료") }
        if model.hasFerry { parts.append(model.mech.ferryRunning ? "선박 운행중" : "선박 종료") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 수사판 (좌상단)

struct BoardWindow: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: Dialogue.commandHint(32785, fallback: "수사판"))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(uiImage: AssetLoader.uiImage("CLKBK") ?? UIImage())
                            .resizable().interpolation(.none)
                            .frame(width: 46, height: 46)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("제 \(model.day)일")
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundColor(Theme.text)
                            Text(String(format: "%02d:%02d:%02d", model.hour, model.minute, model.second))
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundColor(Theme.accent)
                            HStack(spacing: 4) {
                                Image(uiImage: AssetLoader.uiImage("NEWS") ?? UIImage())
                                    .resizable().interpolation(.high).scaledToFit()
                                    .frame(height: 13)
                                Text("범행 피해 \(model.crimes)건 · 아지트 \(model.hideoutFound ? "발견" : "미발견")")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(Theme.sub.opacity(0.78))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        Spacer(minLength: 2)
                        VStack(spacing: 3) {
                            HStack(spacing: 3) {
                                boardIcon("RADARL1", .detector)
                                boardIcon("\(model.scenario.map)SAT", .mapInfo)
                            }
                            HStack(spacing: 3) {
                                boardIcon("EVENT09", .hideout)
                                boardIcon("DLGQMK", .about)
                            }
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 4), spacing: 3) {
                        ForEach(Array(model.staff.enumerated()), id: \.offset) { idx, _ in
                            Button {
                                model.selectStaff(idx)
                                audio.playSFX("KAN")
                            } label: {
                                HStack(spacing: 2) {
                                    Circle().fill(model.staffStatusColor(idx)).frame(width: 7, height: 7)
                                    Text(model.staffName(idx))
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(Theme.text)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2.5)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(model.selectedStaff == idx ? Theme.controlHi : Theme.card2))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(model.selectedStaff == idx ? Theme.accent.opacity(0.7) : Theme.stroke, lineWidth: 0.7))
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                    }
                }
                .padding(6)
            }
        }
        .frame(width: 256)
    }

    private func boardIcon(_ name: String, _ info: InfoOverlay) -> some View {
        Button {
            model.showInfo = info
            audio.playSFX("OPEN")
        } label: {
            Image(uiImage: AssetLoader.uiImage(name) ?? UIImage())
                .resizable().interpolation(.high).scaledToFill()
                .frame(width: 24, height: 24).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.stroke, lineWidth: 0.8))
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - 경찰서 패널 (우상단)

struct PolicePanel: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "경찰서")
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(model.staff.enumerated()), id: \.offset) { idx, s in
                        Button {
                            model.selectStaff(idx)
                            audio.playSFX("KAN")
                        } label: {
                            HStack(spacing: 3) {
                                Image(uiImage: AssetLoader.uiImage(model.faceName(idx)) ?? UIImage())
                                    .resizable().interpolation(.high).scaledToFill()
                                    .frame(width: 22, height: 17).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                Text(model.staffName(idx))
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(model.statusText(s))
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundColor(model.staffStatusColor(idx))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .frame(width: 140, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(model.selectedStaff == idx ? Theme.controlHi : Color.clear))
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                    Rectangle().fill(Theme.stroke).frame(height: 0.5)
                    ForEach(Array(model.underlings.enumerated()), id: \.offset) { _, u in
                        HStack(spacing: 3) {
                            Text(u.name)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.accent)
                            Spacer(minLength: 2)
                            Text(u.interrogated ? "취조완료" : (u.captured ? "구속" : "행방불명"))
                                .font(.system(size: 8))
                                .foregroundColor(Theme.sub.opacity(0.72))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                    }
                    Rectangle().fill(Theme.stroke).frame(height: 0.5)
                    HStack(spacing: 3) {
                        Text("괴도 Q")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(Theme.text)
                        Spacer(minLength: 2)
                        Text(model.thief.visible ? "탐지중" : "실종")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundColor(model.thief.visible ? Theme.green : .red)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                    HStack(spacing: 3) {
                        Text("경찰대")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Theme.text)
                        Spacer(minLength: 2)
                        Text(model.squadStatusText)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundColor(model.mech.checkpoint == nil ? Theme.sub.opacity(0.85) : Theme.blue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1)
                }
                .padding(5)
            }
        }
        .frame(width: 150)
    }
}

// MARK: - 선택 형사 카드 (하단 중앙)

struct StaffCardWindow: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        let s = model.selectedState
        let i = model.selectedStaff
        let def = model.selectedDef
        let idle = s.status == 0 && model.phase == .playing

        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "\(model.staffName(i))  ·  \(model.statusText(s))")
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(uiImage: AssetLoader.uiImage(model.faceName(i)) ?? UIImage())
                            .resizable().interpolation(.high)
                            .frame(width: 96, height: 75)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(def?.role ?? "")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Theme.sub.opacity(0.65))
                            Text(model.nodeLabel(s.node))
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(activityText(s))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Theme.accent)
                                .lineLimit(2)
                                .minimumScaleFactor(0.75)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 3) {
                                Text("체력")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundColor(Theme.text)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.14))
                                        Capsule().fill(staminaColor(s.stamina))
                                            .frame(width: max(2, g.size.width * CGFloat(min(100, max(0, s.stamina)) / 100)))
                                    }
                                }
                                .frame(height: 8)
                                Text("\(Int(s.stamina))%")
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.text)
                                    .frame(width: 28, alignment: .trailing)
                            }
                            Text(model.remarkText(i) ?? (model.conditionLine(i).isEmpty ? moodText(s.stamina) : model.conditionLine(i)))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(Theme.sub.opacity(0.8))
                            Text(model.staffCostLine(i))
                                .font(.system(size: 8, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.sub.opacity(0.65))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                    }
                    HStack(spacing: 4) {
                        WinButton(title: "탐문수사", fontSize: 10, enabled: idle && s.stamina >= GameModel.Rules.minStaminaToInvestigate) {
                            model.commandInvestigate(i); audio.playSFX("KAN")
                        }
                        WinButton(title: "아지트 수색", fontSize: 10, enabled: idle && !model.hideoutFound) {
                            model.commandSearchHideout(i); audio.playSFX("KAN")
                        }
                        WinButton(title: "휴식", fontSize: 10, enabled: (s.status == 0 || s.status == 2) && (s.node == model.scenario.hotelNode || s.node == model.scenario.policeNode)) {
                            model.commandRest(i); audio.playSFX("KAN")
                        }
                    }
                    HStack(spacing: 4) {
                        WinButton(title: "체포", fontSize: 10, enabled: idle) {
                            model.commandArrest(i); audio.playSFX("HANKOU")
                        }
                        WinButton(title: "취조", fontSize: 10, enabled: idle && s.node == model.scenario.policeNode && s.hasUnderling) {
                            model.commandInterrogate(i); audio.playSFX("KAN")
                        }
                        WinButton(title: "검문소", fontSize: 10, enabled: idle && s.stamina >= GameModel.Rules.minStaminaToAct) {
                            model.requestCheckpoint(i); audio.playSFX("KAN")
                        }
                    }
                    WinButton(title: s.status == 0 ? "대기중" : "명령취소 — \(model.statusText(s))", fontSize: 10, enabled: s.status != 0) {
                        model.commandCancel(i); audio.playSFX("CLOSE")
                    }
                    Text("지도의 거점을 탭하거나 [거리 정보]에서 목적지를 지시하십시요.")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundColor(Theme.sub.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(6)
            }
        }
        .frame(width: 262)
    }

    private func activityText(_ s: StaffState) -> String {
        switch s.status {
        case 1:
            let remain = Int(max(0, s.travelTotal - s.travelDone))
            return "이동중 → \(model.nodeLabel(s.dest ?? s.node)) (남은 \(remain)분)"
        case 2:
            return "휴식중… 체력 회복 (\(Int(s.stamina))%)"
        case 3:
            return "탐문수사중… (남은 \(Int(max(0, s.actionTotal - s.actionDone)))분)"
        case 4:
            return "아지트 수색중… (남은 \(Int(max(0, s.actionTotal - s.actionDone)))분)"
        case 5:
            return "취조중… (남은 \(Int(max(0, s.actionTotal - s.actionDone)))분)"
        case 6:
            return "\(s.underlingName ?? "부하") 연행중 → 경찰서"
        case 7:
            return "검문소 설치중… (남은 \(Int(max(0, s.actionTotal - s.actionDone)))분)"
        default:
            return "대기중 — 지도를 탭해 목적지 지정"
        }
    }

    private func staminaColor(_ v: Double) -> Color {
        if v >= 60 { return Theme.green }
        if v >= 30 { return Theme.orange }
        return Theme.red
    }

    private func moodText(_ v: Double) -> String {
        if v >= 85 { return "현재점 최상 — 명령만 내리십시요" }
        if v >= 60 { return "현재점 보통" }
        if v >= 35 { return "현재점 피곤 — 휴식 권장" }
        if v >= 15 { return "현재점 지침 — 휴식이 필요합니다" }
        return "한계… 더이상 움직일수 없습니다"
    }
}

// MARK: - 거리 정보 메뉴 (좌하단)

struct StreetMenu: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    struct Item: Hashable {
        let title: String
        let node: Int?
    }

    var body: some View {
        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "거리 정보")
                VStack(spacing: 3) {
                    Text("\(model.selectedName) → 목적지")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Theme.sub.opacity(0.78))
                    ScrollView {
                        VStack(spacing: 3) {
                            ForEach(items, id: \.self) { item in
                                Button {
                                    tap(item)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "arrowtriangle.right.fill")
                                            .font(.system(size: 7))
                                            .foregroundColor(Theme.red)
                                        Text(item.title)
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundColor(Theme.text)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.65)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 5)
                                    .frame(width: 148)
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.control))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 0.8))
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                    }
                    .frame(height: 186)
                }
                .padding(6)
            }
        }
        .frame(width: 164)
    }

    private var items: [Item] {
        var list: [Item] = []
        for (k, n) in model.scenario.exitNodes.enumerated() {
            list.append(Item(title: "출구 \(k + 1)", node: n))
        }
        list.append(Item(title: "호텔 (\(model.nodeLabel(model.scenario.hotelNode)))", node: model.scenario.hotelNode))
        for m in model.scenario.museumNodes {
            list.append(Item(title: model.museumTitle(m), node: m))
        }
        list.append(Item(title: "동명 일람", node: nil))
        return list
    }

    private func tap(_ item: Item) {
        audio.playSFX("KAN")
        if let n = item.node {
            model.commandMove(model.selectedStaff, to: n)
            model.showStreetMenu = false
        } else {
            model.showNodeList = true
            model.showStreetMenu = false
        }
    }
}

// MARK: - 동명 일람 (전체 거점 목록)

struct NodeListView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "동명 일람 — \(model.selectedName)")
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.scenario.nodes) { n in
                            Button {
                                model.commandMove(model.selectedStaff, to: n.idx)
                                model.showNodeList = false
                                audio.playSFX("KAN")
                            } label: {
                                HStack(spacing: 4) {
                                    Text("\(n.idx)")
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundColor(Theme.sub.opacity(0.5))
                                        .frame(width: 22, alignment: .trailing)
                                    Text(n.full)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(Theme.text)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    if model.selectedState.node == n.idx {
                                        Text("현재").font(.system(size: 8, weight: .bold)).foregroundColor(Theme.blue)
                                    } else if model.selectedState.dest == n.idx {
                                        Text("목적").font(.system(size: 8, weight: .bold)).foregroundColor(Theme.red)
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .frame(width: 244, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(model.selectedState.dest == n.idx ? Theme.controlHi : Theme.card2))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.stroke, lineWidth: 0.6))
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                    }
                    .padding(5)
                }
                HStack {
                    Spacer()
                    WinButton(title: "닫기", fontSize: 10) { model.showNodeList = false }
                        .frame(width: 70)
                    Spacer()
                }
                .padding(5)
            }
            .frame(width: 260, height: 330)
        }
        .frame(width: 260, height: 330)
    }
}

// MARK: - 알림 바

struct NoticeBar: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.bar))
            .overlay(Capsule().stroke(Theme.accent.opacity(0.7), lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

// MARK: - 정보 패널 (탐지기 / 지역도 / 아지트 / ABOUT / 호텔 / 박물관 / 크레딧)

struct InfoPanelOverlay: View {
    let kind: InfoOverlay
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .onTapGesture { model.showInfo = nil }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: title)
                    VStack(spacing: 8) {
                        content
                        WinButton(title: "닫기", fontSize: 11) {
                            model.showInfo = nil
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 90)
                    }
                    .padding(12)
                }
            }
            .frame(width: 520)
        }
        .frame(width: 800, height: 600)
    }

    private var title: String {
        switch kind {
        case .detector: return "탐지기"
        case .mapInfo: return "지역도 — \(model.scenario.title)"
        case .hideout: return "아지트"
        case .about: return "괴도Q에 대하여"
        case .credits: return "크레딧"
        case .hotel: return "호텔 정보"
        case .museum: return "지역 정보"
        }
    }

    @ViewBuilder
    private var content: some View {
        switch kind {
        case .detector:
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Image(uiImage: AssetLoader.uiImage("RADARL2") ?? UIImage())
                        .resizable().interpolation(.high).scaledToFit().frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .opacity(0.85)
                    Image(uiImage: AssetLoader.uiImage("RADARL1") ?? UIImage())
                        .resizable().interpolation(.high).scaledToFit().frame(width: 112, height: 112)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("탐지기").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.text)
                    Text("지도 위의 노란 Q 표식이 괴도Q의 현재 위치입니다.\n아지트를 발견하기 전에는 탐지기가 수시로 [Q]를 놓칩니다.\n실종 중에는 마지막 목격 지점에 회색 ? 표식이 남습니다.\n\n탐문수사로 행방을 추적하고, 부하를 검거해 취조하면\n아지트의 소재가 밝혀집니다.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Theme.text)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: 440, alignment: .leading)

        case .mapInfo:
            VStack(spacing: 6) {
                Image(uiImage: AssetLoader.uiImage("\(model.scenario.map)SAT") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit().frame(width: 280, height: 248)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                Text("거점 \(model.scenario.nodeCount)개 · 전철역·도로·다리·선착장으로 연결된 수사 구역")
                    .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.text)
            }

        case .hideout:
            VStack(spacing: 6) {
                Image(uiImage: AssetLoader.uiImage("EVENT09") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit().frame(width: 170, height: 160)
                if model.hideoutFound {
                    Text("아지트: \(model.nodeFullLabel(model.scenario.hideoutNode))")
                        .font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.accent)
                    Text("탐지기가 [Q]를 놓치지 않게 되었습니다. 지도 위의 붉은 [아지트] 표식을 확인하십시요.")
                        .font(.system(size: 11, weight: .medium)).foregroundColor(Theme.text)
                } else {
                    Text("아직 아지트를 찾지 못했습니다.")
                        .font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.text)
                    Text("탐문수사·아지트 수색·부하 취조로 소재를 밝혀내십시요.")
                        .font(.system(size: 11, weight: .medium)).foregroundColor(Theme.text)
                }
            }

        case .about:
            VStack(spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    QFaceView(width: 104)
                    Image(uiImage: AssetLoader.uiImage("DLGABOUT") ?? UIImage())
                        .resizable().interpolation(.high).scaledToFit().frame(width: 210, height: 129)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                Text(model.library.data.about)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 420)

        case .credits:
            HStack(alignment: .top, spacing: 12) {
                Image(uiImage: AssetLoader.uiImage("CREDIT") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit().frame(width: 66, height: 300)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.library.data.credits, id: \.self) { line in
                        Text(line).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
                    }
                    Text("리소스: 원작 RPD/DET/NE 실행 파일에서 복원").font(.system(size: 10)).foregroundColor(Theme.sub.opacity(0.7))
                    HStack(spacing: 10) {
                        Image(uiImage: AssetLoader.uiImage("FLIPFLOP") ?? UIImage())
                            .resizable().interpolation(.high).scaledToFit().frame(height: 24)
                        Image(uiImage: AssetLoader.uiImage("ASCII") ?? UIImage())
                            .resizable().interpolation(.high).scaledToFit().frame(height: 18)
                    }
                    .padding(.top, 4)
                }
            }

        case .hotel:
            HStack(alignment: .top, spacing: 12) {
                Image(uiImage: AssetLoader.uiImage("\(model.scenario.map)INF") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit().frame(width: 118, height: 300)
                VStack(alignment: .leading, spacing: 6) {
                    Text("호텔 — \(model.nodeFullLabel(model.scenario.hotelNode))")
                        .font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.text)
                    Text("형사들이 휴식할수 있는 곳입니다.\n체력이 떨어지면 호텔이나 경찰서에서 휴식 명령을 내리십시요.")
                        .font(.system(size: 11, weight: .medium)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 230, alignment: .leading)
            }

        case .museum:
            VStack(spacing: 6) {
                Image(uiImage: AssetLoader.uiImage("\(model.scenario.map)INFO") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit().frame(width: 440, height: 248)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                Text("괴도Q의 표적이 되는 박물관·기념관·미술관 정보입니다.")
                    .font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.text)
            }
        }
    }
}

// MARK: - 저장 / 불러오기 패널

struct SaveLoadPanel: View {
    let mode: SaveLoadMode
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    @State private var refresh = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .onTapGesture { model.showSaveLoad = nil }
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: mode == .save ? Dialogue.commandHint(32770, fallback: "게임 데이타 세이브") : Dialogue.commandHint(32769, fallback: "게임 데이타 로드"))
                    VStack(spacing: 6) {
                        Text(mode == .save ? "저장할 슬롯을 선택하십시요." : "불러올 슬롯을 선택하십시요.")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.text)
                        ForEach(1...SaveManager.slotCount, id: \.self) { slot in
                            Button {
                                tap(slot)
                            } label: {
                                HStack(spacing: 8) {
                                    Text("SLOT \(slot)")
                                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                                        .foregroundColor(Theme.text)
                                        .frame(width: 58, alignment: .leading)
                                    if let s = SaveManager.summary(slot: slot) {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(s.title).font(.system(size: 11, weight: .bold)).foregroundColor(Theme.text)
                                            Text("\(s.remainingText) · \(s.dateText)")
                                                .font(.system(size: 9)).foregroundColor(Theme.sub.opacity(0.7))
                                        }
                                    } else {
                                        Text("— 빈 슬롯 —")
                                            .font(.system(size: 10)).foregroundColor(Theme.sub.opacity(0.5))
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: mode == .save ? "square.and.arrow.down" : "folder")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(Theme.sub.opacity(0.7))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(width: 380)
                                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card2))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                        WinButton(title: "닫기", fontSize: 11) {
                            model.showSaveLoad = nil
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 90)
                        .padding(.top, 2)
                    }
                    .padding(14)
                }
                .id(refresh)
            }
            .frame(width: 430)
        }
        .frame(width: 800, height: 600)
    }

    private func tap(_ slot: Int) {
        if mode == .save {
            if model.save(slot: slot) {
                audio.playSFX("HANNOU")
                refresh += 1
            }
        } else {
            model.load(slot: slot)
            audio.playSFX("OPEN")
        }
    }
}

// MARK: - 이벤트 다이얼로그 (괴도Q 전화 / 탐문 결과 / 범행 발생 등)

struct EventDialog: View {
    let event: GameEvent
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: event.title)
                    VStack(spacing: 10) {
                        if let img = event.image, let ui = AssetLoader.uiImage(img) {
                            Image(uiImage: ui)
                                .resizable().interpolation(.high).scaledToFit()
                                .frame(maxWidth: 280, maxHeight: 170)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                        }
                        Text(event.message)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                        WinButton(title: event.button, fontSize: 12, action: onDismiss)
                            .frame(width: 130)
                    }
                    .padding(16)
                }
            }
            .frame(width: 430)
        }
        .frame(width: 800, height: 600)
    }
}
