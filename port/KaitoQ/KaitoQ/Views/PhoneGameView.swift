import SwiftUI
import UIKit

// MARK: - 아이폰 전용 게임 레이아웃 (가로가 긴 화면)

/// 가벼운 터치 햅틱. 시뮬레이터에서는 무해하게 무시된다.
enum PhoneHaptic {
    static func tap() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.impactOccurred()
    }
    static func success() {
        let g = UINotificationFeedbackGenerator()
        g.notificationOccurred(.success)
    }
}

/// `.ignoresSafeArea()`로 화면 가장자리까지 확장한 뷰에서도 실제 안전 영역(노치·홈 인디케이터) 여백을 얻는다.
@MainActor
enum PhoneSafeArea {
    static var insets: EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow }) ?? scenes.first?.windows.first
        let i = window?.safeAreaInsets ?? .zero
        return EdgeInsets(top: i.top, leading: i.left, bottom: i.bottom, trailing: i.right)
    }
}

/// 아이폰 가로 화면(예: 874x402pt)에 맞춘 게임 화면.
/// - 지도가 노치·홈 인디케이터 영역까지 화면 전체를 채운다(세로로 팬 가능).
/// - 상단: 타이틀·메뉴·상태(일차/시계/남은 시간/피해/Q 상태)·속도·줌 컨트롤
/// - 하단: 형사 7명 스트립(얼굴·상태·체력), 그 위에 선택 형사 명령 카드(접기 가능)
/// - 확대(핀치 1~3x)는 지도 레이어에만 적용되고 UI는 고정 크기를 유지한다.
struct PhoneGameRoot: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    let onExit: () -> Void
    @Binding var zoom: CGFloat

    @State private var pan: CGSize = .zero
    @State private var zoomBase: CGFloat = 1
    @State private var panBase: CGSize = .zero
    @State private var showMenu = false
    @State private var showHelp = false
    @State private var showGallery = false

    private static let minZoom: CGFloat = 1
    private static let maxZoom: CGFloat = 3
    private static let zoomStep: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            let full = geo.size
            let insets = PhoneSafeArea.insets
            let overlayOpen = showMenu || showHelp || model.activeEvent != nil || model.showSaveLoad != nil
                || model.showInfo != nil || model.showNodeList || model.showStreetMenu || model.showBoard
                || model.showCheckpointPicker || model.showFeatureMenu || showGallery
            let mapScale = max(full.width / MapViewport.mapW, full.height / MapViewport.mapH)

            ZStack(alignment: .topLeading) {
                Color.black

                // 1) 지도 레이어(화면 전체). 확대 배율은 지도에만 적용된다.
                MapViewport(viewSize: full, mapScale: mapScale, tapRadius: 30, markerBoost: 1.4)
                    .scaleEffect(zoom, anchor: .center)
                    .offset(pan)
                    .simultaneousGesture(
                        MagnifyGesture(minimumScaleDelta: 0.02)
                            .onChanged { value in
                                let z = clampZoom(zoomBase * value.magnification)
                                zoom = z
                                pan = clampedPan(pan, zoom: z, full: full)
                            }
                            .onEnded { _ in finishZoomChange(zoom: zoom, full: full) },
                        including: overlayOpen ? .none : .all
                    )
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 12)
                            .onChanged { value in
                                pan = clampedPan(CGSize(width: panBase.width + value.translation.width,
                                                        height: panBase.height + value.translation.height),
                                                 zoom: zoom, full: full)
                            }
                            .onEnded { _ in panBase = pan },
                        including: (zoom > 1.01 && !overlayOpen) ? .all : .none
                    )

                // 2) HUD 레이어(고정 크기)
                hudLayer(full: full, insets: insets)

                // 2.5) 원작 DET_03 지도 명도(DET_02 대비 −12.4%) — 패널·메뉴가 열리면 지도를 어둡게 덮는다.
                DarknessOverlay(darkness: overlayOpen ? PaletteFade.mapDim : 0.0)
                    .frame(width: full.width, height: full.height)

                // 3) 오버레이(메뉴·패널·이벤트)
                overlayLayer(full: full)
            }
            .frame(width: full.width, height: full.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .onAppear {
            let dbg = ProcessInfo.processInfo.environment["KAITOQ_DEBUG"]
            if dbg == "menu" { showMenu = true }
            if dbg == "help" { showHelp = true }
            if dbg == "gallery" { showGallery = true }
            if dbg == "feature" || dbg == "about" || dbg == "strings" || dbg == "dialogs" { model.showFeatureMenu = true }
            if dbg == "linknum" { model.showLinkNumbers = true }
            if dbg == "balloon" { model.debugSetDest() }
            if dbg == "board" { model.showBoard = true }
            else if model.showBoard { model.showBoard = false }   // 아이폰에서는 수사판을 메뉴에서 연다
        }
        .onChange(of: zoom) { _, z in
            zoomBase = z
            if z <= 1.01 { pan = .zero; panBase = .zero }
        }
    }

    // MARK: 레이어 구성

    @ViewBuilder
    private func hudLayer(full: CGSize, insets: EdgeInsets) -> some View {
        VStack(spacing: 0) {
            PhoneTopBar(zoom: zoom,
                        onExit: onExit,
                        onMenu: { showMenu = true },
                        onZoomOut: { applyZoom(zoom - Self.zoomStep, full: full) },
                        onZoomReset: { applyZoom(1, full: full) },
                        onZoomIn: { applyZoom(zoom + Self.zoomStep, full: full) })
                .padding(.top, insets.top + 6)
                .padding(.leading, insets.leading + 8)
                .padding(.trailing, insets.trailing + 8)

            PhoneMechStrip()
                .padding(.top, 4)
                .padding(.leading, insets.leading + 8)
                .padding(.trailing, insets.trailing + 8)

            if let notice = model.notice {
                PhoneNotice(text: notice)
                    .padding(.top, 6)
                    .transition(.opacity)
            }

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 0) {
                if model.showStaffCard {
                    PhoneStaffCard()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, insets.leading + 8)
            .padding(.trailing, insets.trailing + 8)
            .padding(.bottom, 6)

            PhoneStaffStrip()
                .padding(.leading, insets.leading + 8)
                .padding(.trailing, insets.trailing + 8)
                .padding(.bottom, insets.bottom + 6)
        }
        .frame(width: full.width, height: full.height, alignment: .top)
        .animation(.easeOut(duration: 0.18), value: model.showStaffCard)
        .animation(.easeOut(duration: 0.18), value: model.notice)
    }

    @ViewBuilder
    private func overlayLayer(full: CGSize) -> some View {
        ZStack {
            if showMenu {
                PhoneMenuPanel(onClose: { showMenu = false }, onExit: onExit,
                               onHelp: { showMenu = false; showHelp = true },
                               onGallery: { showMenu = false; showGallery = true })
            }
            if showGallery {
                OriginalAssetsView(onClose: { showGallery = false })
            }
            if model.showFeatureMenu {
                FeatureMenuView(compact: true)
            }
            if showHelp {
                PhoneHelpPanel(onClose: { showHelp = false })
            }
            if model.showBoard {
                PhoneBoardPanel()
            }
            if model.showStreetMenu {
                PhoneStreetPanel()
            }
            if model.showNodeList {
                PhoneNodeListPanel()
            }
            if model.showSaveLoad != nil {
                PhoneSaveLoadPanel(mode: model.showSaveLoad ?? .save)
            }
            if model.showInfo != nil {
                PhoneInfoPanel(kind: model.showInfo ?? .detector)
            }
            if model.showCheckpointPicker {
                CheckpointDirectionPicker(compact: true)
            }
            if let ev = model.activeEvent {
                PhoneEventDialog(event: ev) { model.dismissEvent() }
            }
        }
        .frame(width: full.width, height: full.height)
    }

    // MARK: 확대 / 팬

    private func clampZoom(_ z: CGFloat) -> CGFloat { min(max(z, Self.minZoom), Self.maxZoom) }

    private func clampedPan(_ p: CGSize, zoom z: CGFloat, full: CGSize) -> CGSize {
        let extraX = max(0, (full.width * z - full.width) / 2)
        let extraY = max(0, (full.height * z - full.height) / 2)
        return CGSize(width: min(max(p.width, -extraX), extraX),
                      height: min(max(p.height, -extraY), extraY))
    }

    private func applyZoom(_ z: CGFloat, full: CGSize) {
        let nz = clampZoom(z)
        let np = clampedPan(pan, zoom: nz, full: full)
        withAnimation(.easeInOut(duration: 0.18)) { zoom = nz; pan = np }
        zoomBase = nz
        panBase = np
        model.screenZoomed = nz > 1.01
    }

    private func finishZoomChange(zoom z: CGFloat, full: CGSize) {
        let nz = clampZoom(z)
        let np = clampedPan(pan, zoom: nz, full: full)
        zoom = nz
        pan = np
        zoomBase = nz
        panBase = np
        model.screenZoomed = nz > 1.01
    }
}

// MARK: - 공통 스타일 도우미

@MainActor
private enum PhoneStyle {
    static func shortStatus(_ status: Int) -> String {
        switch status {
        case 1: return "이동중"
        case 2: return "휴식중"
        case 3: return "탐문중"
        case 4: return "수색중"
        case 5: return "취조중"
        case 6: return "연행중"
        case 7: return "검문중"
        default: return "대기중"
        }
    }

    static func staminaColor(_ v: Double) -> Color {
        if v >= 60 { return Theme.green }
        if v >= 30 { return Theme.orange }
        return Theme.red
    }

    static func moodText(_ v: Double) -> String {
        if v >= 85 { return "현재점 최상 — 명령만 내리십시요" }
        if v >= 60 { return "현재점 보통" }
        if v >= 35 { return "현재점 피곤 — 휴식 권장" }
        if v >= 15 { return "현재점 지침 — 휴식이 필요합니다" }
        return "한계… 더이상 움직일수 없습니다"
    }

    static func activityText(_ model: GameModel, _ s: StaffState) -> String {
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
}

/// 이미지 실제 비율에 맞춰 테두리가 딱 맞도록 프레임을 계산해 그리는 헬퍼.
private struct PhoneImage: View {
    let name: String
    var maxW: CGFloat
    var maxH: CGFloat
    var border: Bool = true

    var body: some View {
        if let ui = AssetLoader.uiImage(name) {
            let a = max(ui.size.width, 1) / max(ui.size.height, 1)
            let w = min(maxW, maxH * a)
            let h = w / a
            Image(uiImage: ui)
                .resizable().interpolation(.high)
                .frame(width: w, height: h)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    if border {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    }
                }
        }
    }
}

// MARK: - 모던 터치 버튼 (라운드 글래스)

private struct PhoneActionButton: View {
    let title: String
    var fontSize: CGFloat = 12.5
    var height: CGFloat = 36
    var enabled: Bool = true
    var highlight: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            PhoneHaptic.tap()
            action()
        } label: {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .foregroundColor(enabled ? (highlight ? Theme.accent : Theme.text) : Theme.sub.opacity(0.5))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: height)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(highlight ? Theme.controlHi : (enabled ? Theme.control : Theme.control.opacity(0.35)))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(highlight ? Theme.accent.opacity(0.85) : Theme.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

private struct PhoneIconButton: View {
    let system: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            PhoneHaptic.tap()
            action()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: system).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .foregroundColor(Theme.text)
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(Capsule(style: .continuous).fill(Theme.bar))
            .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - 상단 바

private struct PhoneTopBar: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    let zoom: CGFloat
    let onExit: () -> Void
    let onMenu: () -> Void
    let onZoomOut: () -> Void
    let onZoomReset: () -> Void
    let onZoomIn: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            PhoneIconButton(system: "chevron.left", title: "타이틀", action: onExit)
            PhoneIconButton(system: "line.3.horizontal", title: "메뉴", action: onMenu)

            statusPill

            Button {
                PhoneHaptic.tap()
                model.cycleSpeed()
                audio.playSFX("KAN")
            } label: {
                Text("속도 \(model.speedName)")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundColor(Theme.accent)
                    .lineLimit(1)
                    .padding(.horizontal, 11)
                    .frame(height: 38)
                    .background(Capsule(style: .continuous).fill(Theme.bar))
                    .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
            }
            .buttonStyle(.plain)

            zoomCluster
        }
    }

    private var statusPill: some View {
        HStack(spacing: 8) {
            Text("제\(model.clockDay)일")
                .font(.system(size: 12.5, weight: .bold, design: .rounded))
                .foregroundColor(Theme.text)
            Text(String(format: "%02d:%02d:%02d", model.clockHour, model.clockMinute, model.clockSecond))
                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.accent)
            Text("피해 \(model.crimes)")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(Theme.sub)
            Text(model.hideoutFound ? "아지트 발견" : "아지트 미발견")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(model.hideoutFound ? Theme.green : Theme.sub)
            Spacer(minLength: 2)
            HStack(spacing: 4) {
                Circle()
                    .fill(model.thief.visible ? Theme.green : Theme.red)
                    .frame(width: 7, height: 7)
                Text(model.thief.visible ? "Q 탐지중" : "Q 실종")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(model.thief.visible ? Theme.green : Theme.red)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 38)
        .background(Capsule(style: .continuous).fill(Theme.bar))
        .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
    }

    private var zoomCluster: some View {
        HStack(spacing: 2) {
            zoomButton("minus", enabled: zoom > 1.01, action: onZoomOut)
            Button {
                PhoneHaptic.tap()
                onZoomReset()
            } label: {
                Text(String(format: "%.1fx", zoom))
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .foregroundColor(zoom > 1.01 ? Theme.accent : Theme.text)
                    .frame(width: 46, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(zoom > 1.01 ? Theme.controlHi : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            zoomButton("plus", enabled: zoom < 2.99, action: onZoomIn)
        }
        .padding(.horizontal, 3)
        .frame(height: 38)
        .background(Capsule(style: .continuous).fill(Theme.bar))
        .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 3)
    }

    private func zoomButton(_ system: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            PhoneHaptic.tap()
            action()
        } label: {
            Image(systemName: system)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(enabled ? Theme.text : Theme.sub.opacity(0.5))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
    }
}

// MARK: - 원작 메커니즘 상태 스트립 (발신기·탐지기 수명 / 경찰대 / 대중교통)

private struct PhoneMechStrip: View {
    @EnvironmentObject var model: GameModel

    private func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

    var body: some View {
        HStack(spacing: 4) {
            pill(icon: "antenna.radiowaves.left.and.right",
                 text: model.transmitterAlive ? "발신기 \(hhmm(model.transmitterMinutesLeft))" : "발신기 정지",
                 color: model.transmitterAlive
                    ? (model.transmitterMinutesLeft <= GameModel.Rules.transmitterWarnMinutes ? Theme.orange : Theme.green)
                    : Theme.red)
            pill(icon: "battery.50",
                 text: model.detectorAlive ? "탐지기 \(hhmm(model.detectorMinutesLeft))" : "탐지기 정지",
                 color: model.detectorAlive
                    ? (model.detectorMinutesLeft <= GameModel.Rules.detectorLifetimeMinutes / 4 ? Theme.orange : Theme.green)
                    : Theme.red)
            Button {
                PhoneHaptic.tap()
                model.showCheckpointPicker = true
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "shield.lefthalf.filled").font(.system(size: 9.5, weight: .bold))
                    Text(squadText).font(.system(size: 10, weight: .bold)).lineLimit(1)
                }
                .foregroundColor(squadColor)
                .padding(.horizontal, 9)
                .frame(height: 22)
                .background(Capsule(style: .continuous).fill(Theme.bar))
                .overlay(Capsule(style: .continuous).stroke(squadColor.opacity(0.55), lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle())
            if model.hasSubway {
                pill(icon: "tram.fill", text: model.mech.subwayRunning ? "전철 운행중" : "전철 종료",
                     color: model.mech.subwayRunning ? Theme.green : Theme.sub)
            }
            if model.hasFerry {
                pill(icon: "ferry.fill", text: model.mech.ferryRunning ? "선박 운행중" : "선박 종료",
                     color: model.mech.ferryRunning ? Theme.green : Theme.sub)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var squadText: String {
        guard let ck = model.mech.checkpoint else { return "경찰대 대기" }
        return "경찰대 \(model.squadStatusText) @\(model.nodeLabel(ck.node))"
    }
    private var squadColor: Color {
        guard let ck = model.mech.checkpoint else { return Theme.sub }
        return ck.phase == 2 ? Theme.blue : Theme.accent
    }

    private func pill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold, design: .rounded)).lineLimit(1)
        }
        .foregroundColor(color)
        .padding(.horizontal, 9)
        .frame(height: 22)
        .background(Capsule(style: .continuous).fill(Theme.bar))
        .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

// MARK: - 공지 배너

private struct PhoneNotice: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
            .foregroundColor(Theme.text)
            .lineLimit(2)
            .minimumScaleFactor(0.75)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bar))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.accent.opacity(0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 4)
            .padding(.horizontal, 30)
            .allowsHitTesting(false)
    }
}

// MARK: - 하단 형사 스트립

private struct PhoneStaffStrip: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.staff.enumerated()), id: \.offset) { idx, s in
                chip(idx: idx, s: s)
            }
        }
    }

    private func chip(idx: Int, s: StaffState) -> some View {
        let selected = model.selectedStaff == idx
        return Button {
            PhoneHaptic.tap()
            audio.playSFX("KAN")
            if selected {
                withAnimation(.easeOut(duration: 0.18)) { model.showStaffCard.toggle() }
            } else {
                model.selectStaff(idx)
                withAnimation(.easeOut(duration: 0.18)) { model.showStaffCard = true }
            }
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 4) {
                    Image(uiImage: AssetLoader.uiImage(model.faceName(idx)) ?? UIImage())
                        .resizable().interpolation(.high).scaledToFill()
                        .frame(width: 30, height: 23).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(model.staffName(idx))
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        HStack(spacing: 3) {
                            Circle().fill(model.staffStatusColor(idx)).frame(width: 6, height: 6)
                            Text(PhoneStyle.shortStatus(s.status))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(model.staffStatusColor(idx))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16))
                        Capsule().fill(PhoneStyle.staminaColor(s.stamina))
                            .frame(width: max(1, g.size.width * CGFloat(min(100, max(0, s.stamina)) / 100)))
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Theme.controlHi : Theme.bar)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? Theme.accent : Theme.stroke, lineWidth: selected ? 1.5 : 1)
            )
            .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - 선택 형사 명령 카드

private struct PhoneStaffCard: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        let s = model.selectedState
        let i = model.selectedStaff
        let def = model.selectedDef
        let idle = s.status == 0 && model.phase == .playing

        BevelBox {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    TitleStrip(text: "\(model.staffName(i))  ·  \(model.statusText(s))")
                    Button {
                        PhoneHaptic.tap()
                        withAnimation(.easeOut(duration: 0.18)) { model.showStaffCard = false }
                        audio.playSFX("CLOSE")
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(Theme.sub)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.control))
                    }
                    .buttonStyle(PressScaleStyle())
                    .padding(.trailing, 8)
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(uiImage: AssetLoader.uiImage(model.faceName(i)) ?? UIImage())
                            .resizable().interpolation(.high)
                            .frame(width: 60, height: 47)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(def?.role ?? "")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Theme.sub.opacity(0.65))
                            Text(model.nodeLabel(s.node))
                                .font(.system(size: 14, weight: .heavy))
                                .foregroundColor(Theme.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(PhoneStyle.activityText(model, s))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(Theme.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            HStack(spacing: 4) {
                                Text("체력")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(Theme.text)
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.14))
                                        Capsule().fill(PhoneStyle.staminaColor(s.stamina))
                                            .frame(width: max(2, g.size.width * CGFloat(min(100, max(0, s.stamina)) / 100)))
                                    }
                                }
                                .frame(height: 9)
                                Text("\(Int(s.stamina))%")
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(Theme.text)
                                    .frame(width: 34, alignment: .trailing)
                            }
                            Text(model.remarkText(i) ?? (model.conditionLine(i).isEmpty ? PhoneStyle.moodText(s.stamina) : model.conditionLine(i)))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Theme.sub.opacity(0.8))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(model.staffCostLine(i))
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(Theme.sub.opacity(0.65))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                    }
                    HStack(spacing: 5) {
                        PhoneActionButton(title: "탐문수사", enabled: idle && s.stamina >= GameModel.Rules.minStaminaToInvestigate) {
                            model.commandInvestigate(i); audio.playSFX("KAN")
                        }
                        PhoneActionButton(title: "아지트 수색", enabled: idle && !model.hideoutFound) {
                            model.commandSearchHideout(i); audio.playSFX("KAN")
                        }
                        PhoneActionButton(title: "휴식", enabled: (s.status == 0 || s.status == 2) && (s.node == model.scenario.hotelNode || s.node == model.scenario.policeNode)) {
                            model.commandRest(i); audio.playSFX("KAN")
                        }
                    }
                    HStack(spacing: 5) {
                        PhoneActionButton(title: "체포", enabled: idle) {
                            model.commandArrest(i); audio.playSFX("HANKOU")
                        }
                        PhoneActionButton(title: "취조", enabled: idle && s.node == model.scenario.policeNode && s.hasUnderling) {
                            model.commandInterrogate(i); audio.playSFX("KAN")
                        }
                        PhoneActionButton(title: "검문소", enabled: idle && s.stamina >= GameModel.Rules.minStaminaToAct) {
                            model.requestCheckpoint(i); audio.playSFX("KAN")
                        }
                    }
                    if s.status != 0 {
                        PhoneActionButton(title: "명령취소 — \(model.statusText(s))", height: 34) {
                            model.commandCancel(i); audio.playSFX("CLOSE")
                        }
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 356)
    }
}

// MARK: - 공통 오버레이 컨테이너

private struct PhoneOverlay<Content: View>: View {
    var onBackdropTap: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture { onBackdropTap?() }
            content()
        }
    }
}

// MARK: - 메뉴 패널

private struct PhoneMenuPanel: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    let onClose: () -> Void
    let onExit: () -> Void
    let onHelp: () -> Void
    let onGallery: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        PhoneOverlay(onBackdropTap: onClose) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "메뉴")
                    LazyVGrid(columns: columns, spacing: 8) {
                        item("수사판") { model.showBoard = true; onClose() }
                        item("거리 정보") { model.showStreetMenu = true; onClose() }
                        item("동명 일람") { model.showNodeList = true; onClose() }
                        item("저장") { model.showSaveLoad = .save; onClose() }
                        item("불러오기") { model.showSaveLoad = .load; onClose() }
                        item("탐지기") { model.showInfo = .detector; onClose() }
                        item("지역도") { model.showInfo = .mapInfo; onClose() }
                        item("아지트") { model.showInfo = .hideout; onClose() }
                        item("호텔 정보") { model.showInfo = .hotel; onClose() }
                        item("지역 정보") { model.showInfo = .museum; onClose() }
                        item("괴도Q에 대하여") { model.showInfo = .about; onClose() }
                        item("연결 번호 \(model.showLinkNumbers ? "ON" : "OFF")", highlight: model.showLinkNumbers) { model.showLinkNumbers.toggle() }
                        item("괴도 표시 \(model.qFaceMarker ? "얼굴" : "핀")", highlight: model.qFaceMarker) { model.toggleQMarker() }
                        item("기능 (EPS/BMP)") { model.showFeatureMenu = true; onClose() }
                        item("원작 자료") { onGallery() }
                        item("타이틀로") { onClose(); onExit() }
                        item("음악 \(audio.musicEnabled ? "ON" : "OFF")") {
                            audio.musicEnabled.toggle()
                        }
                        item("효과음 \(audio.sfxEnabled ? "ON" : "OFF")") { audio.sfxEnabled.toggle() }
                        item("조작 안내") { onHelp() }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    PhoneActionButton(title: "닫기", fontSize: 13, height: 40, highlight: true) { onClose() }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
            .frame(width: 520)
        }
    }

    private func item(_ title: String, highlight: Bool = false, action: @escaping () -> Void) -> some View {
        PhoneActionButton(title: title, fontSize: 13, height: 40, highlight: highlight, action: action)
    }
}

// MARK: - 수사판 패널

private struct PhoneBoardPanel: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        PhoneOverlay(onBackdropTap: { model.showBoard = false }) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: Dialogue.commandHint(32785, fallback: "수사판"))
                    VStack(alignment: .leading, spacing: 6) {
                        header
                        VStack(spacing: 3) {
                            ForEach(Array(model.staff.enumerated()), id: \.offset) { idx, s in
                                staffRow(idx: idx, s: s)
                            }
                        }
                        infoRow
                        HStack {
                            Spacer()
                            PhoneActionButton(title: "닫기", height: 32) {
                                model.showBoard = false
                                audio.playSFX("CLOSE")
                            }
                            .frame(width: 110)
                            Spacer()
                        }
                    }
                    .padding(10)
                }
            }
            .frame(width: 560)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(uiImage: AssetLoader.uiImage("CLKBK") ?? UIImage())
                .resizable().interpolation(.none)
                .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text("제 \(model.day)일")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text(String(format: "%02d:%02d:%02d", model.hour, model.minute, model.second))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.accent)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Image(uiImage: AssetLoader.uiImage("NEWS") ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(height: 15)
                Text("범행 피해 \(model.crimes)건")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundColor(Theme.text)
                Text("아지트 \(model.hideoutFound ? "발견" : "미발견")")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(model.hideoutFound ? Theme.green : Theme.accent)
            }
        }
    }

    private func staffRow(idx: Int, s: StaffState) -> some View {
        let selected = model.selectedStaff == idx
        return Button {
            PhoneHaptic.tap()
            model.selectStaff(idx)
            model.showStaffCard = true
            model.showBoard = false
            audio.playSFX("KAN")
        } label: {
            HStack(spacing: 6) {
                Image(uiImage: AssetLoader.uiImage(model.faceName(idx)) ?? UIImage())
                    .resizable().interpolation(.high).scaledToFill()
                    .frame(width: 28, height: 21).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(model.staffName(idx))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .frame(width: 62, alignment: .leading)
                HStack(spacing: 3) {
                    Circle().fill(model.staffStatusColor(idx)).frame(width: 7, height: 7)
                    Text(model.statusText(s))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(model.staffStatusColor(idx))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: 96, alignment: .leading)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.16))
                        Capsule().fill(PhoneStyle.staminaColor(s.stamina))
                            .frame(width: max(1, g.size.width * CGFloat(min(100, max(0, s.stamina)) / 100)))
                    }
                }
                .frame(height: 7)
                Text("\(Int(s.stamina))%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.text)
                    .frame(width: 36, alignment: .trailing)
                Text(model.nodeLabel(s.node))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Theme.sub.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 118, alignment: .leading)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.controlHi : Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(selected ? Theme.accent.opacity(0.7) : Theme.stroke, lineWidth: 0.7))
        }
        .buttonStyle(PressScaleStyle())
    }

    private var infoRow: some View {
        HStack(spacing: 5) {
            infoButton("탐지기", .detector)
            infoButton("지역도", .mapInfo)
            infoButton("아지트", .hideout)
            infoButton("호텔", .hotel)
            infoButton("지역 정보", .museum)
            infoButton("ABOUT", .about)
        }
    }

    private func infoButton(_ title: String, _ info: InfoOverlay) -> some View {
        PhoneActionButton(title: title, fontSize: 11.5, height: 32) {
            model.showBoard = false
            model.showInfo = info
            audio.playSFX("OPEN")
        }
    }
}

// MARK: - 거리 정보 패널

private struct PhoneStreetPanel: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    struct Item: Hashable {
        let title: String
        let node: Int?
    }

    var body: some View {
        PhoneOverlay(onBackdropTap: { model.showStreetMenu = false }) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "거리 정보 — \(model.selectedName) → 목적지")
                    VStack(spacing: 6) {
                        ScrollView {
                            VStack(spacing: 4) {
                                ForEach(items, id: \.self) { item in
                                    Button { tap(item) } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: "arrowtriangle.right.fill")
                                                .font(.system(size: 9))
                                                .foregroundColor(Theme.red)
                                            Text(item.title)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(Theme.text)
                                                .lineLimit(1)
                                            Spacer(minLength: 0)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card2))
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                                    }
                                    .buttonStyle(PressScaleStyle())
                                }
                            }
                        }
                        .frame(height: 224)
                        PhoneActionButton(title: "닫기", height: 34) {
                            model.showStreetMenu = false
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 110)
                    }
                    .padding(10)
                }
            }
            .frame(width: 430)
        }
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
        PhoneHaptic.tap()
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

// MARK: - 동명 일람 패널

private struct PhoneNodeListPanel: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        PhoneOverlay(onBackdropTap: { model.showNodeList = false }) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "동명 일람 — \(model.selectedName)")
                    VStack(spacing: 6) {
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(model.scenario.nodes) { n in
                                    Button {
                                        PhoneHaptic.tap()
                                        model.commandMove(model.selectedStaff, to: n.idx)
                                        model.showNodeList = false
                                        audio.playSFX("KAN")
                                    } label: {
                                        HStack(spacing: 6) {
                                            Text("\(n.idx)")
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundColor(Theme.sub.opacity(0.5))
                                                .frame(width: 28, alignment: .trailing)
                                            Text(n.full)
                                                .font(.system(size: 12.5, weight: .semibold))
                                                .foregroundColor(Theme.text)
                                                .lineLimit(1)
                                            Spacer(minLength: 2)
                                            if model.selectedState.node == n.idx {
                                                Text("현재").font(.system(size: 10.5, weight: .bold)).foregroundColor(Theme.blue)
                                            } else if model.selectedState.dest == n.idx {
                                                Text("목적").font(.system(size: 10.5, weight: .bold)).foregroundColor(Theme.red)
                                            }
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(model.selectedState.dest == n.idx ? Theme.controlHi : Theme.card2))
                                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 0.6))
                                    }
                                    .buttonStyle(PressScaleStyle())
                                }
                            }
                            .padding(5)
                        }
                        .frame(height: 250)
                        PhoneActionButton(title: "닫기", height: 34) {
                            model.showNodeList = false
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 110)
                    }
                    .padding(10)
                }
            }
            .frame(width: 520)
        }
    }
}

// MARK: - 저장 / 불러오기 패널

private struct PhoneSaveLoadPanel: View {
    let mode: SaveLoadMode
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine
    @State private var refresh = 0

    var body: some View {
        PhoneOverlay(onBackdropTap: { model.showSaveLoad = nil }) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: mode == .save ? Dialogue.commandHint(32770, fallback: "게임 데이타 세이브") : Dialogue.commandHint(32769, fallback: "게임 데이타 로드"))
                    VStack(spacing: 6) {
                        Text(mode == .save ? "저장할 슬롯을 선택하십시요." : "불러올 슬롯을 선택하십시요.")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                        ForEach(1...SaveManager.slotCount, id: \.self) { slot in
                            slotRow(slot)
                        }
                        PhoneActionButton(title: "닫기", height: 34) {
                            model.showSaveLoad = nil
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 110)
                        .padding(.top, 2)
                    }
                    .padding(12)
                }
                .id(refresh)
            }
            .frame(width: 500)
        }
    }

    private func slotRow(_ slot: Int) -> some View {
        Button {
            tap(slot)
        } label: {
            HStack(spacing: 10) {
                Text("SLOT \(slot)")
                    .font(.system(size: 12.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(Theme.text)
                    .frame(width: 64, alignment: .leading)
                if let s = SaveManager.summary(slot: slot) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.title).font(.system(size: 12.5, weight: .bold)).foregroundColor(Theme.text)
                        Text("\(s.remainingText) · \(s.dateText)")
                            .font(.system(size: 10.5)).foregroundColor(Theme.sub.opacity(0.7))
                    }
                } else {
                    Text("— 빈 슬롯 —")
                        .font(.system(size: 12)).foregroundColor(Theme.sub.opacity(0.5))
                }
                Spacer(minLength: 4)
                Image(systemName: mode == .save ? "square.and.arrow.down" : "folder")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Theme.sub.opacity(0.7))
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.card2))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(PressScaleStyle())
    }

    private func tap(_ slot: Int) {
        PhoneHaptic.tap()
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

// MARK: - 정보 패널 (탐지기 / 지역도 / 아지트 / ABOUT / 호텔 / 박물관 / 크레딧)

private struct PhoneInfoPanel: View {
    let kind: InfoOverlay
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var audio: AudioEngine

    var body: some View {
        PhoneOverlay(onBackdropTap: { model.showInfo = nil }) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: title)
                    VStack(spacing: 8) {
                        content
                        PhoneActionButton(title: "닫기", height: 34) {
                            model.showInfo = nil
                            audio.playSFX("CLOSE")
                        }
                        .frame(width: 110)
                    }
                    .padding(10)
                }
            }
            .frame(width: 560)
        }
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
                    PhoneImage(name: "RADARL2", maxW: 120, maxH: 120)
                    PhoneImage(name: "RADARL1", maxW: 88, maxH: 88)
                }
                Text("지도 위의 노란 Q 표식이 괴도Q의 현재 위치입니다.\n아지트를 발견하기 전에는 탐지기가 수시로 [Q]를 놓칩니다.\n실종 중에는 마지막 목격 지점에 회색 ? 표식이 남습니다.\n\n탐문수사로 행방을 추적하고, 부하를 검거해 취조하면\n아지트의 소재가 밝혀집니다.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: 510, alignment: .leading)

        case .mapInfo:
            VStack(spacing: 5) {
                PhoneImage(name: "\(model.scenario.map)SAT", maxW: 230, maxH: 152)
                Text("거점 \(model.scenario.nodeCount)개 · 전철역·도로·다리·선착장으로 연결된 수사 구역")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
            }

        case .hideout:
            HStack(alignment: .top, spacing: 12) {
                PhoneImage(name: "EVENT09", maxW: 132, maxH: 124)
                VStack(alignment: .leading, spacing: 6) {
                    if model.hideoutFound {
                        Text("아지트: \(model.nodeFullLabel(model.scenario.hideoutNode))")
                            .font(.system(size: 13.5, weight: .heavy)).foregroundColor(Theme.accent)
                        Text("탐지기가 [Q]를 놓치지 않게 되었습니다. 지도 위의 붉은 [아지트] 표식을 확인하십시요.")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("아직 아지트를 찾지 못했습니다.")
                            .font(.system(size: 13.5, weight: .heavy)).foregroundColor(Theme.text)
                        Text("탐문수사·아지트 수색·부하 취조로 소재를 밝혀내십시요.")
                            .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(width: 330, alignment: .leading)
            }

        case .about:
            HStack(alignment: .top, spacing: 10) {
                QFaceView(width: 92)
                PhoneImage(name: "DLGABOUT", maxW: 150, maxH: 94)
                Text(model.library.data.about)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(Theme.text)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: 240, alignment: .leading)
            }

        case .credits:
            HStack(alignment: .top, spacing: 12) {
                PhoneImage(name: "CREDIT", maxW: 58, maxH: 228)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.library.data.credits, id: \.self) { line in
                        Text(line).font(.system(size: 12.5, weight: .semibold)).foregroundColor(Theme.text)
                    }
                    Text("리소스: 원작 RPD/DET/NE 실행 파일에서 복원").font(.system(size: 10.5)).foregroundColor(Theme.sub.opacity(0.7))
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
                PhoneImage(name: "\(model.scenario.map)INF", maxW: 92, maxH: 216)
                VStack(alignment: .leading, spacing: 6) {
                    Text("호텔 — \(model.nodeFullLabel(model.scenario.hotelNode))")
                        .font(.system(size: 13.5, weight: .heavy)).foregroundColor(Theme.text)
                    Text("형사들이 휴식할수 있는 곳입니다.\n체력이 떨어지면 호텔이나 경찰서에서 휴식 명령을 내리십시요.")
                        .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 340, alignment: .leading)
            }

        case .museum:
            VStack(spacing: 5) {
                PhoneImage(name: "\(model.scenario.map)INFO", maxW: 360, maxH: 176)
                Text("괴도Q의 표적이 되는 박물관·기념관·미술관 정보입니다.")
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.text)
            }
        }
    }
}

// MARK: - 이벤트 다이얼로그

private struct PhoneEventDialog: View {
    let event: GameEvent
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: event.title)
                    VStack(spacing: 10) {
                        if let img = event.image {
                            PhoneImage(name: img, maxW: 250, maxH: 132)
                        }
                        Text(event.message)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                        PhoneActionButton(title: event.button, fontSize: 14, height: 40, highlight: true, action: onDismiss)
                            .frame(width: 170)
                    }
                    .padding(14)
                }
            }
            .frame(width: 500)
        }
    }
}

// MARK: - 조작 안내 패널

private struct PhoneHelpPanel: View {
    let onClose: () -> Void

    var body: some View {
        PhoneOverlay(onBackdropTap: onClose) {
            BevelBox {
                VStack(spacing: 0) {
                    TitleStrip(text: "조작 안내")
                    VStack(alignment: .leading, spacing: 5) {
                        row("목표", "제한 시간 안에 괴도Q를 검거하십시오. 노란 Q 표식을 추적하고, 부하를 검거해 취조하면 아지트가 드러납니다.")
                        row("지도 탭", "거점을 탭하면 선택된 형사가 그곳으로 이동합니다. 지도를 드래그하면 화면을 옮깁니다.")
                        row("형사 선택", "하단 칩을 탭해 형사를 선택합니다. 선택된 칩을 다시 탭하면 명령 카드를 접거나 폅니다.")
                        row("명령", "명령 카드에서 탐문수사·아지트 수색·휴식·체포·취조·검문소·명령취소를 내립니다.")
                        row("확대", "핀치 또는 상단 − / ＋ 버튼(0.5x 단위)으로 지도를 1~3x 확대합니다. 확대 중에는 드래그로 화면을 움직이고, 배율을 탭하면 1.0x로 돌아옵니다.")
                        row("메뉴", "수사판·거리 정보·동명 일람·저장/불러오기·탐지기·지역도·아지트·호텔 정보를 엽니다.")
                        PhoneActionButton(title: "닫기", height: 34) { onClose() }
                            .frame(width: 110)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 2)
                    }
                    .padding(10)
                }
            }
            .frame(width: 560)
        }
    }

    private func row(_ key: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(key)
                .font(.system(size: 12, weight: .heavy))
                .foregroundColor(Theme.accent)
                .frame(width: 62, alignment: .leading)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.text)
                .lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}
