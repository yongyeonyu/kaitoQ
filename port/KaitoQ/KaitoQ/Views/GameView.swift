import SwiftUI
import UIKit

/// 원작 800x600 화면을 논리 좌표로 재현하고 iPad 화면에 맞춰 스케일하는 메인 게임 화면.
struct GameView: View {
    let onExitToTitle: () -> Void
    let onRetry: () -> Void
    /// 원작 숨김 가속기 Ctrl+Shift+A(0x8015): 5개 시나리오 데이터를 차례로 로드한 뒤 마지막(MP05)으로 개시.
    let onHiddenAllScenarios: () -> Void
    @EnvironmentObject var audio: AudioEngine
    @StateObject private var model: GameModel

    // 화면 확대(핀치·버튼) 상태
    @State private var zoom: CGFloat = 1
    @State private var zoomBase: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panBase: CGSize = .zero
    @State private var showGallery = false
    @State private var shortcutShare: ShareItem?

    private static let minZoom: CGFloat = 1
    private static let maxZoom: CGFloat = 3
    private static let zoomStep: CGFloat = 0.5

    init(scenarioIndex: Int, snapshot: GameSnapshot?,
         onExitToTitle: @escaping () -> Void, onRetry: @escaping () -> Void,
         onHiddenAllScenarios: @escaping () -> Void = {}) {
        self.onExitToTitle = onExitToTitle
        self.onRetry = onRetry
        self.onHiddenAllScenarios = onHiddenAllScenarios
        _model = StateObject(wrappedValue: GameModel(scenarioIndex: scenarioIndex, snapshot: snapshot))
    }

    var body: some View {
        GeometryReader { geo in
            // 가로가 세로보다 1.6배 이상 긴 화면(아이폰 가로)은 전용 레이아웃을 쓴다.
            let compact = geo.size.width / max(geo.size.height, 1) > 1.6
            if compact {
                if model.phase == .playing {
                    PhoneGameRoot(onExit: onExitToTitle, zoom: $zoom)
                } else if model.phase == .victory {
                    EndingView(onReturn: onExitToTitle)
                } else {
                    GameOverView(onRetry: onRetry, onReturn: onExitToTitle)
                }
            } else {
                padBody(size: CGSize(width: geo.size.width, height: max(1, geo.size.height - 24)))
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .padding(.top, 24)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .background(shortcutOverlay)
        .sheet(item: $shortcutShare) { item in
            ShareSheet(items: [item.url])
        }
        .environmentObject(model)
        .onAppear {
            audio.playBGM("RHYTHM")
            audio.playSFX("OPENING")
            runDebugHooks()
        }
        .onChange(of: model.activeEvent?.id) { _, _ in
            if let ev = model.activeEvent {
                if let b = ev.bgm {
                    audio.playBGM(b)
                    if ev.sfx == nil { audio.playSFX("OPEN") }
                } else if ev.title == "Q의 전화" {
                    audio.playBGM("DENWA")
                    audio.playSFX("DENWA2")
                } else {
                    audio.playBGM(model.thief.visible ? "RHYTHM" : "RHYTHM_B")
                    audio.playSFX(ev.image == "EVENT06" || ev.image == "EVENT07" ? "PATOCAR" : "OPEN")
                }
                if let s = ev.sfx { audio.playSFX(s) }
            } else {
                audio.playBGM(model.thief.visible ? "RHYTHM" : "RHYTHM_B")
            }
        }
        .onChange(of: model.phase) { _, phase in
            if phase == .victory {
                audio.playBGM("HAPPY")
            } else if phase == .defeat {
                audio.playBGM("GAMEOVER")
            }
        }
    }

    /// iPad/넓은 화면용 800x600 논리 캔버스 레이아웃(기존 레이아웃).
    private func padBody(size: CGSize) -> some View {
        let fit = min(size.width / 800.0, size.height / 600.0)
        let scale = fit * zoom
        return ZStack {
            Color.black
            if model.phase == .playing {
                content(size: size, fit: fit)
                    .frame(width: 800, height: 600)
                    .scaleEffect(scale)
                    .offset(pan)
                    .frame(width: size.width, height: size.height)
            } else if model.phase == .victory {
                EndingView(onReturn: onExitToTitle)
            } else {
                GameOverView(onRetry: onRetry, onReturn: onExitToTitle)
            }
            if model.phase == .playing {
                zoomHUD(size: size, fit: fit)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .simultaneousGesture(
            MagnifyGesture(minimumScaleDelta: 0.02)
                .onChanged { value in
                    let z = clampZoom(zoomBase * value.magnification)
                    zoom = z
                    pan = clampedPan(pan, zoom: z, size: size, fit: fit)
                }
                .onEnded { _ in
                    finishZoomChange(zoom: zoom, size: size, fit: fit)
                }
        )
        .highPriorityGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    pan = clampedPan(CGSize(width: panBase.width + value.translation.width,
                                            height: panBase.height + value.translation.height),
                                     zoom: zoom, size: size, fit: fit)
                }
                .onEnded { _ in panBase = pan },
            including: (zoom > 1.01 && model.phase == .playing) ? .all : .none
        )
    }

    // MARK: 확대 / 팬 도우미

    /// 확대 상태에서도 항상 보이는 우하단 고정 줌 컨트롤(화면 배율과 무관하게 고정 크기).
    private func zoomHUD(size: CGSize, fit: CGFloat) -> some View {
        HStack(spacing: 0) {
            zoomHUDButton("minus", enabled: zoom > Self.minZoom + 0.01) {
                applyZoom(zoom - Self.zoomStep, size: size, fit: fit)
            }
            Button {
                applyZoom(1, size: size, fit: fit)
            } label: {
                Text(String(format: "%.1fx", zoom))
                    .font(.system(size: 13, weight: .heavy, design: .monospaced))
                    .foregroundColor(zoom > 1.01 ? .yellow : .white)
                    .frame(width: 54, height: 36)
            }
            .buttonStyle(.plain)
            zoomHUDButton("plus", enabled: zoom < Self.maxZoom - 0.01) {
                applyZoom(zoom + Self.zoomStep, size: size, fit: fit)
            }
        }
        .background(Theme.bar)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(.trailing, 10)
        .padding(.bottom, 52)
    }

    private func zoomHUDButton(_ systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .heavy))
                .foregroundColor(enabled ? .white : Color.white.opacity(0.5))
                .frame(width: 40, height: 36)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func clampZoom(_ z: CGFloat) -> CGFloat { min(max(z, Self.minZoom), Self.maxZoom) }

    /// 확대 배율에 맞춰 팬 오프셋을 화면 밖으로 나가지 않도록 제한한다.
    private func clampedPan(_ p: CGSize, zoom z: CGFloat, size: CGSize, fit: CGFloat) -> CGSize {
        let extraX = max(0, (800 * fit * z - size.width) / 2)
        let extraY = max(0, (600 * fit * z - size.height) / 2)
        return CGSize(width: min(max(p.width, -extraX), extraX),
                      height: min(max(p.height, -extraY), extraY))
    }

    private func applyZoom(_ z: CGFloat, size: CGSize, fit: CGFloat) {
        let nz = clampZoom(z)
        let np = clampedPan(pan, zoom: nz, size: size, fit: fit)
        withAnimation(.easeInOut(duration: 0.18)) { zoom = nz; pan = np }
        zoomBase = nz
        panBase = np
        model.screenZoomed = nz > 1.01
    }

    private func finishZoomChange(zoom z: CGFloat, size: CGSize, fit: CGFloat) {
        let nz = clampZoom(z)
        let np = clampedPan(pan, zoom: nz, size: size, fit: fit)
        zoom = nz
        pan = np
        zoomBase = nz
        panBase = np
        model.screenZoomed = nz > 1.01
    }

    private func content(size: CGSize, fit: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black
            MapViewport()
                .frame(width: 800, height: 552)
                .offset(y: 24)

            if model.showBoard {
                BoardWindow().offset(x: 6, y: 28)
            }
            PolicePanel().offset(x: 644, y: 28)
            if model.showStaffCard {
                StaffCardWindow().offset(x: 292, y: 344)
            }
            if model.showStreetMenu {
                StreetMenu().offset(x: 6, y: 332)
            }
            if model.showNodeList {
                NodeListView().offset(x: 178, y: 110)
            }

            TopBar(onExit: onExitToTitle,
                   zoom: zoom,
                   onZoomOut: { applyZoom(zoom - Self.zoomStep, size: size, fit: fit) },
                   onZoomReset: { applyZoom(1, size: size, fit: fit) },
                   onZoomIn: { applyZoom(zoom + Self.zoomStep, size: size, fit: fit) })
                .frame(width: 800, height: 24)
            BottomBar()
                .frame(width: 800, height: 24)
                .offset(y: 576)

            if let notice = model.notice {
                VStack {
                    Spacer()
                    NoticeBar(text: notice)
                        .padding(.bottom, 30)
                }
                .frame(width: 800, height: 600)
                .allowsHitTesting(false)
            }

            // 원작 지도 팔레트 명도 변주(DET_00..03): 모달(이벤트·기능 메뉴·저장/불러오기·정보)이
            // 열려 있는 동안 지도를 DET_03 수준으로 어둡게 한다.
            let modalOpen = model.activeEvent != nil || model.showFeatureMenu || model.showSaveLoad != nil
                || model.showInfo != nil || model.showCheckpointPicker || showGallery
            DarknessOverlay(darkness: modalOpen ? PaletteFade.mapDim : 0.0)
                .frame(width: 800, height: 600)

            if let ev = model.activeEvent {
                EventDialog(event: ev) { model.dismissEvent() }
            }
            if let mode = model.showSaveLoad {
                SaveLoadPanel(mode: mode)
            }
            if let info = model.showInfo {
                InfoPanelOverlay(kind: info)
            }
            if model.showCheckpointPicker {
                CheckpointDirectionPicker()
            }
            if model.showFeatureMenu {
                FeatureMenuView(compact: false)
            }
            if showGallery {
                OriginalAssetsView(onClose: { showGallery = false })
            }
        }
        .frame(width: 800, height: 600, alignment: .topLeading)
        .background(Color.black)
    }

    /// 원작 가속기 테이블(DET.EXE 0x8009, 28레코드) — 하드웨어 키보드용 단축키.
    /// - Ctrl+1..6 → 0x8005..0x800a 게임 속도 6단계
    /// - Ctrl+Shift+0..6 → 0x8016..0x801c 형사 0..6 선택(원작: 형사별 강조 플래그 토글)
    /// - Ctrl+Shift+N → 0x800b 연결 번호 표시 / Ctrl+Q → 0x8010 괴도 표시 바꿈
    /// - Ctrl+L(0x8001)·Ctrl+Shift+L(0x8014 `*.DET` 대화상자) → 불러오기 / Ctrl+S(0x8002) 저장
    /// - Ctrl+M(0x8004) 게임 데이타 EPS 작성 / Ctrl+N(0x8000) 새로운 게임 시작(타이틀 복귀)
    /// - Ctrl+Shift+A(0x8015, 숨김) 5개 시나리오 데이터를 차례로 로드한 뒤 마지막 시나리오(MP05)로 개시
    private var shortcutOverlay: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { i in
                shortcutButton("\(i + 1)", [.control]) {
                    model.setSpeed(i)
                    audio.playSFX("KAN")
                }
            }
            ForEach(0..<7, id: \.self) { i in
                shortcutButton("\(i)", [.control, .shift]) {
                    model.shortcutSelectStaff(i)
                    audio.playSFX("KAN")
                }
            }
            shortcutButton("n", [.control, .shift]) {
                model.showLinkNumbers.toggle()
                audio.playSFX("KAN")
            }
            shortcutButton("q", [.control]) {
                model.toggleQMarker()
                audio.playSFX("KAN")
            }
            shortcutButton("n", [.control]) { onExitToTitle() }
            shortcutButton("l", [.control]) { openSaveLoad(.load) }
            shortcutButton("l", [.control, .shift]) { openSaveLoad(.load) }
            shortcutButton("s", [.control]) { openSaveLoad(.save) }
            shortcutButton("m", [.control]) { exportEPS() }
            shortcutButton("a", [.control, .shift]) {
                audio.playSFX("KAN")
                model.runHiddenAllScenarios()
                onHiddenAllScenarios()
            }
        }
        .allowsHitTesting(false)
    }

    private func shortcutButton(_ key: String, _ mods: SwiftUI.EventModifiers,
                                action: @escaping () -> Void) -> some View {
        Button("", action: action)
            .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: mods)
            .opacity(0)
            .frame(width: 1, height: 1)
    }

    private func openSaveLoad(_ mode: SaveLoadMode) {
        guard model.phase == .playing else { return }
        audio.playSFX("KAN")
        model.showFeatureMenu = false
        model.showSaveLoad = mode
    }

    private func exportEPS() {
        audio.playSFX("KAN")
        if let url = ExportManager.writeEPS(model: model) {
            shortcutShare = ShareItem(url: url)
            print("[Export] EPS \(url.path)")
        }
    }

    /// 시뮬레이터 검증용 디버그 훅 (환경변수 KAITOQ_DEBUG)
    private func runDebugHooks() {
        let env = ProcessInfo.processInfo.environment
        guard let dbg = env["KAITOQ_DEBUG"] else { return }
        switch dbg {
        case "game":
            model.debugSkipEvents()
        case "victory", "origending":
            model.debugForceVictory()
        case "defeat":
            model.debugForceDefeat()
        case "street":
            model.debugSkipEvents()
            model.showStreetMenu = true
        case "nodes":
            model.debugSkipEvents()
            model.showNodeList = true
        case "save":
            model.debugSkipEvents()
            model.showSaveLoad = .save
        case "play":
            model.debugSkipEvents()
            model.debugDemoPlay()
        case "route":
            model.debugSkipEvents()
            model.debugDemoPlay()
            model.debugSkipEvents()
        case "staffcost":
            model.debugSkipEvents()
            model.debugLogStaffCosts()
        case "fatigue":
            model.debugSkipEvents()
            model.debugLogFatigue()
        case "refuse":
            model.debugShowRefusal()
        case "banter":
            model.debugShowBanter()
        case "hidden":
            if model.scenarioIndex != 4 {
                model.runHiddenAllScenarios()
                onHiddenAllScenarios()
            }
        case "info":
            model.debugSkipEvents()
            model.showInfo = .detector
        case "checkpoint":
            model.debugSkipEvents()
            model.debugPlaceCheckpoint(direction: 2)
            model.debugAdvance(minutes: 90)
        case "picker":
            model.debugSkipEvents()
            model.requestCheckpoint(0)
        case "squad":
            model.debugSkipEvents()
            model.debugPlaceCheckpoint(direction: 2)
            model.debugAdvance(minutes: 420)
        case "squadclose":
            model.debugSkipEvents()
            model.debugPlaceCheckpoint(direction: 2)
            model.debugAdvance(minutes: 520)
        case "transit":
            model.debugSkipEvents()
            model.debugSetElapsed(5 * 60 + 30)
        case "lifetime":
            model.debugSkipEvents()
            model.debugSetElapsed(GameModel.Rules.transmitterLifetimeMinutes - 150)
        case "dead":
            model.debugSkipEvents()
            model.debugSetElapsed(GameModel.Rules.transmitterLifetimeMinutes + 30)
        case "zoom":
            model.debugSkipEvents()
            zoom = 1.5; zoomBase = 1.5; model.screenZoomed = true
        case "zoom2":
            model.debugSkipEvents()
            zoom = 2.0; zoomBase = 2.0; model.screenZoomed = true
        case "menu", "board", "card", "help":
            model.debugSkipEvents()
        case "dosave":
            model.debugSkipEvents()
            model.debugAdvance(minutes: 95)
            _ = model.save(slot: 1)
            model.showSaveLoad = .load
        case "feature", "about", "strings", "dialogs":
            model.debugSkipEvents()
            model.showFeatureMenu = true
        case "linknum":
            model.debugSkipEvents()
            model.showLinkNumbers = true
        case "qface":
            model.debugSkipEvents()
            model.qFaceMarker = true
        case "keys":
            model.debugSkipEvents()
            model.shortcutSelectStaff(2)
            model.showLinkNumbers = true
            model.toggleQMarker()
        case "gallery":
            model.debugSkipEvents()
            showGallery = true
        case "balloon":
            model.debugSetDest()
        case "export":
            model.debugSkipEvents()
            if let a = ExportManager.writeEPS(model: model) { print("[Export] EPS \(a.path)") }
            if let b = ExportManager.writeMapBMP(model: model) { print("[Export] BMP \(b.path)") }
        default:
            break
        }
    }
}
