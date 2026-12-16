import SwiftUI

/// 검문소 설치 방향 선택 오버레이.
/// 원작: "알겠습니다. %2의 방향에 검문소를 설치 하겠습니다!" → "경찰대, 검문소로 출발합니다."
/// 형사가 방향을 지정해 설치를 마치면 경찰대가 경찰서에서 출동해 검문을 시작하고,
/// 일정 시간 후 자동 폐쇄·복귀한다. 지정 방향으로 [Q]가 진입하면 검문 성공률이 높다.
struct CheckpointDirectionPicker: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    var compact: Bool = false

    private let rows: [[Int?]] = [[7, 0, 1], [6, nil, 2], [5, 4, 3]]
    private let arrows = ["↑", "↗", "→", "↘", "↓", "↙", "←", "↖"]

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { close() }

            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "검문소 설치 — 방향 지정")
                    VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                        if let ck = model.mech.checkpoint {
                            existing(ck)
                        } else {
                            newPicker
                        }
                    }
                    .padding(compact ? 8 : 10)
                }
            }
            .frame(width: compact ? 372 : 400)
        }
    }

    // MARK: 새 검문소 설치

    @ViewBuilder
    private var newPicker: some View {
        let i = min(max(model.selectedStaff, 0), max(model.staff.count - 1, 0))
        let node = model.staff.indices.contains(i) ? model.staff[i].node : 0
        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            HStack(spacing: 6) {
                Text(model.staffName(i))
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("· \(model.nodeLabel(node))")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text("[Q]가 들어올 방향을 지정하십시오. 경찰대가 경찰서에서 출동해 이 거점에 검문소를 설치·운영합니다.")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Theme.sub.opacity(0.82))
                .fixedSize(horizontal: false, vertical: true)

            directionGrid(nodeLabel: model.nodeLabel(node))

            VStack(alignment: .leading, spacing: 2) {
                Text("· 검문 유지 \(model.formatMinutes(GameModel.Rules.checkpointDurationMinutes)) 후 자동 폐쇄 → 경찰대 경찰서 복귀")
                Text("· 지정 방향 진입 시 검문 성공 \(Int(GameModel.Rules.squadCheckChanceMatched * 100))% · 다른 방향 \(Int(GameModel.Rules.squadCheckChanceMismatch * 100))%")
                Text("· 검문 실패 시 검문소가 파괴되고 [Q]가 도주합니다 (동행 부하는 경찰대가 연행)")
            }
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundColor(Theme.sub.opacity(0.72))
            .fixedSize(horizontal: false, vertical: true)

            WinButton(title: "취소", fontSize: 11, minHeight: compact ? 32 : 0) { close() }
        }
    }

    private func directionGrid(nodeLabel: String) -> some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { c in
                        if let d = rows[r][c] {
                            WinButton(title: "\(arrows[d]) \(GameModel.directionShortName(d))",
                                      fontSize: 11.5, highlight: d == defaultDirection, minHeight: compact ? 34 : 30) {
                                pick(d)
                            }
                        } else {
                            VStack(spacing: 1) {
                                Text("현재 위치")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundColor(Theme.sub.opacity(0.6))
                                Text(nodeLabel)
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundColor(Theme.accent)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            .frame(maxWidth: .infinity, minHeight: compact ? 34 : 30)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.card2))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    /// 기본 추천 방향: 경찰서에서 현재 거점으로 들어오는 방향.
    private var defaultDirection: Int {
        let i = min(max(model.selectedStaff, 0), max(model.staff.count - 1, 0))
        guard model.staff.indices.contains(i) else { return 0 }
        return model.compassDirection(from: model.scenario.policeNode, to: model.staff[i].node)
    }

    // MARK: 운영 중인 검문소

    @ViewBuilder
    private func existing(_ ck: CheckpointState) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("경찰대")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("· \(model.squadStatusText)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.blue)
            }
            Text(model.squadStatusDetail)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Theme.sub.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 2) {
                Text("· 설치 거점: \(model.nodeLabel(ck.node))")
                Text("· 지정 방향: \(GameModel.directionName(ck.direction)) \(arrows[ck.direction])")
                if let u = ck.underlingName {
                    Text("· 연행 중인 부하: \(u)")
                }
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(Theme.sub.opacity(0.8))

            if ck.phase == 2 {
                WinButton(title: "검문소 즉시 폐쇄 — 경찰대 복귀", fontSize: 11, minHeight: compact ? 32 : 0) {
                    audio.playSFX("KAN")
                    model.closeCheckpointNow()
                }
            }
            WinButton(title: "닫기", fontSize: 11, minHeight: compact ? 32 : 0) { close() }
        }
    }

    private func pick(_ d: Int) {
        let i = min(max(model.selectedStaff, 0), max(model.staff.count - 1, 0))
        audio.playSFX("KAN")
        model.commandCheckpoint(i, direction: d)
    }

    private func close() {
        model.showCheckpointPicker = false
    }
}
