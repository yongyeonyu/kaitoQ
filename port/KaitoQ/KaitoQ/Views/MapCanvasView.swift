import SwiftUI
import UIKit

/// 1280x1024 파노라마 지도(MPxx)를 지정한 뷰포트에서 드래그 팬으로 탐색하는 원작풍 맵 뷰.
/// 거점 탭 → 선택된 형사에게 이동 명령. 선택 형사의 경로·형사 마커·괴도Q 표식·아지트 표식을 오버레이한다.
///
/// 기본값(viewSize 800x552, mapScale 1)은 iPad 800x600 논리 캔버스용이며,
/// 아이폰 레이아웃에서는 화면 크기를 viewSize로, 지도 배율을 mapScale로 넘겨 화면 전체를 채운다.
struct MapViewport: View {
    @EnvironmentObject var model: GameModel

    /// 표시 영역 크기(표시 좌표계, pt).
    var viewSize: CGSize = CGSize(width: 800, height: 552)
    /// 지도 1px을 표시 좌표계에서 몇 pt로 그릴지. 1이면 원본 크기.
    var mapScale: CGFloat = 1
    /// 거점 탭 판정 반경(표시 pt).
    var tapRadius: CGFloat = 36
    /// 마커·핀·배지 크기 보정 배율(작은 화면에서 마커를 조금 더 크게 보이게 한다).
    var markerBoost: CGFloat = 1

    static let mapW: CGFloat = 1280
    static let mapH: CGFloat = 1024

    @State private var pan: CGPoint = .zero
    @State private var lastPan: CGPoint = .zero

    private var scaledW: CGFloat { Self.mapW * mapScale }
    private var scaledH: CGFloat { Self.mapH * mapScale }

    var body: some View {
        // GeometryReader로 뷰포트 크기를 고정해야 1280x1024 지도 레이어가 중앙 정렬되지 않고
        // 좌상단(0,0) 기준으로 배치된다(팬/탭 좌표 계산의 전제).
        GeometryReader { _ in
            ZStack(alignment: .topLeading) {
                Color.black
                ZStack(alignment: .topLeading) {
                    Image(uiImage: AssetLoader.uiImage(model.scenario.map) ?? UIImage())
                        .resizable()
                        .interpolation(.high)
                        .frame(width: Self.mapW, height: Self.mapH)
                    MapOverlayCanvas(boost: markerBoost)
                        .frame(width: Self.mapW, height: Self.mapH)
                }
                .frame(width: Self.mapW, height: Self.mapH, alignment: .topLeading)
                .scaleEffect(mapScale, anchor: .topLeading)
                .frame(width: scaledW, height: scaledH, alignment: .topLeading)
                .offset(x: -pan.x, y: -pan.y)
            }
            .frame(width: viewSize.width, height: viewSize.height, alignment: .topLeading)
        }
        .frame(width: viewSize.width, height: viewSize.height, alignment: .topLeading)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 10)
                .onChanged { value in
                    pan = clamp(CGPoint(x: lastPan.x - value.translation.width,
                                        y: lastPan.y - value.translation.height))
                }
                .onEnded { _ in lastPan = pan },
            including: model.screenZoomed ? .none : .all
        )
        .onTapGesture { location in
            handleTap(location)
        }
        .onAppear {
            center(on: model.focusNode ?? model.selectedState.node, animated: false)
        }
        .onChange(of: model.focusTick) { _, _ in
            if let f = model.focusNode {
                center(on: f, animated: true)
            }
        }
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, 0), max(0, scaledW - viewSize.width)),
                y: min(max(p.y, 0), max(0, scaledH - viewSize.height)))
    }

    private func center(on nodeIdx: Int, animated: Bool) {
        guard let n = model.node(nodeIdx) else { return }
        let target = clamp(CGPoint(x: CGFloat(n.x) * mapScale - viewSize.width / 2,
                                   y: CGFloat(n.y) * mapScale - viewSize.height / 2))
        if animated {
            withAnimation(.easeInOut(duration: 0.35)) { pan = target }
            lastPan = target
        } else {
            pan = target
            lastPan = target
        }
    }

    private func handleTap(_ location: CGPoint) {
        guard model.phase == .playing, model.activeEvent == nil else { return }
        let mapPoint = CGPoint(x: (location.x + pan.x) / mapScale, y: (location.y + pan.y) / mapScale)
        var bestIdx: Int? = nil
        var bestDist = CGFloat.greatestFiniteMagnitude
        for n in model.scenario.nodes {
            let dx = CGFloat(n.x) - mapPoint.x
            let dy = CGFloat(n.y) - mapPoint.y
            let d = dx * dx + dy * dy
            if d < bestDist {
                bestDist = d
                bestIdx = n.idx
            }
        }
        let r = tapRadius / mapScale
        if let idx = bestIdx, bestDist <= r * r {
            model.tapNode(idx)
        }
    }
}

/// 지도 위에 그려지는 거점 점, 이동 경로, 형사 마커, 괴도Q 핀, 아지트 표식.
struct MapOverlayCanvas: View {
    @EnvironmentObject var model: GameModel
    /// 마커·핀·배지 크기 보정 배율(기본 1 = iPad 기준 크기).
    var boost: CGFloat = 1

    var body: some View {
        Canvas { ctx, _ in
            let b = boost
            // 1) 거점 점 (전철역·도로·다리·배·출구)
            for n in model.scenario.nodes {
                let p = CGPoint(x: n.x, y: n.y)
                let r: CGFloat = (n.isExit ? 5 : (n.isBridgeOrBoat ? 3.5 : 3)) * b
                let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(Color.black.opacity(0.35)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(Color.white.opacity(0.6)), lineWidth: 1)
            }

            // 2) 선택 형사의 이동 경로 (점선)
            if let route = model.selectedRoute(), route.count >= 2 {
                var path = Path()
                path.move(to: route[0])
                for p in route.dropFirst() { path.addLine(to: p) }
                ctx.stroke(path,
                           with: .color(Color(red: 1.0, green: 0.9, blue: 0.2).opacity(0.95)),
                           style: StrokeStyle(lineWidth: 4 * b, lineCap: .round, lineJoin: .round, dash: [10 * b, 7 * b]))
            }

            // 3) 목적지 링
            if let dest = model.selectedState.dest, let n = model.node(dest) {
                let p = CGPoint(x: n.x, y: n.y)
                let rr = 16 * b
                let rect = CGRect(x: p.x - rr, y: p.y - rr, width: rr * 2, height: rr * 2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(Color.red.opacity(0.95)), lineWidth: 3 * b)
            }

            // 3.5) 목적지 풍선 (원작 KOKOBAL1 "이곳입니까?")
            if let dest = model.selectedState.dest, let n = model.node(dest),
               let balloon = AssetLoader.uiImage("KOKOBAL1") {
                let w: CGFloat = 150 * b
                let h = w * balloon.size.height / max(balloon.size.width, 1)
                let rect = CGRect(x: CGFloat(n.x) - w / 2, y: CGFloat(n.y) - 54 * b - h, width: w, height: h)
                ctx.draw(Image(uiImage: balloon), in: rect)
            }

            // 3.6) 연결 번호 표시 (원작 [기능] 메뉴)
            if model.showLinkNumbers {
                for n in model.scenario.nodes {
                    for link in n.links where link.count >= 2 {
                        let a = n.idx, nb = link[0], num = link[1]
                        if a > nb { continue }
                        let pts = model.scenario.routes?["\(a)-\(nb)"] ?? model.scenario.routes?["\(nb)-\(a)"]
                        let mid: CGPoint
                        if let pts = pts, pts.count >= 2 {
                            let m = pts[pts.count / 2]
                            mid = CGPoint(x: m[0], y: m[1])
                        } else if let nbNode = model.node(nb) {
                            mid = CGPoint(x: (CGFloat(n.x) + CGFloat(nbNode.x)) / 2, y: (CGFloat(n.y) + CGFloat(nbNode.y)) / 2)
                        } else { continue }
                        let label = Text("\(num)").font(.system(size: 8 * b, weight: .bold, design: .monospaced)).foregroundStyle(Theme.blue)
                        let resolved = ctx.resolve(label)
                        let size = resolved.measure(in: CGSize(width: 60 * b, height: 20 * b))
                        let rr = CGRect(x: mid.x - size.width / 2 - 3, y: mid.y - size.height / 2 - 1, width: size.width + 6, height: size.height + 2)
                        let p = Path(roundedRect: rr, cornerRadius: 3 * b)
                        ctx.fill(p, with: .color(Color.black.opacity(0.82)))
                        ctx.stroke(p, with: .color(Theme.blue.opacity(0.75)), lineWidth: 0.8)
                        ctx.draw(resolved, at: mid)
                    }
                }
            }

            // 4) 아지트 표식 (발견 시)
            if model.hideoutFound, let h = model.node(model.scenario.hideoutNode) {
                drawBadge(&ctx, text: "아지트", at: CGPoint(x: CGFloat(h.x), y: CGFloat(h.y) - 28 * b),
                          fill: Color(red: 0.86, green: 0.22, blue: 0.22), textColor: .white)
            }

            // 5) 괴도Q 표식 (탐지기)
            let qIdx = model.thief.visible ? model.thief.node : model.thief.lastKnownNode
            if let qn = model.node(qIdx) {
                drawQPin(&ctx, at: CGPoint(x: qn.x, y: qn.y), visible: model.thief.visible)
            }

            // 6) 형사 마커 (같은 거점에 겹친 형사들은 작은 원형으로 펼쳐 표시)
            let rawPositions = model.staff.indices.map { model.staffPosition($0) }
            var positions = rawPositions
            for i in rawPositions.indices {
                let same = rawPositions.indices.filter {
                    hypot(rawPositions[$0].x - rawPositions[i].x, rawPositions[$0].y - rawPositions[i].y) < 1
                }
                if same.count > 1, let k = same.firstIndex(of: i) {
                    let ang = Double(k) / Double(same.count) * 2 * Double.pi - Double.pi / 2
                    positions[i] = CGPoint(x: rawPositions[i].x + 30 * b * CGFloat(cos(ang)),
                                           y: rawPositions[i].y + 30 * b * CGFloat(sin(ang)))
                }
            }
            // 선택된 형사를 마지막에 그려 항상 위에 보이게 한다.
            let order = model.staff.indices.sorted { a, b in
                (model.selectedStaff == a ? 1 : 0) < (model.selectedStaff == b ? 1 : 0)
            }
            for i in order {
                let p = positions[i]
                let selected = model.selectedStaff == i
                let r: CGFloat = 12 * b
                if selected {
                    let ring = CGRect(x: p.x - r - 5 * b, y: p.y - r - 5 * b, width: (r + 5 * b) * 2, height: (r + 5 * b) * 2)
                    ctx.stroke(Path(ellipseIn: ring), with: .color(.yellow), lineWidth: 3 * b)
                }
                let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(model.staffStatusColor(i)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 2 * b)
                ctx.draw(Text("\(i + 1)").font(.system(size: 12 * b, weight: .heavy)).foregroundStyle(.white), at: p)
                if selected {
                    drawBadge(&ctx, text: model.staffName(i), at: CGPoint(x: p.x, y: p.y - 27 * b),
                              fill: Color.black.opacity(0.82), textColor: Theme.accent)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawBadge(_ ctx: inout GraphicsContext, text: String, at p: CGPoint, fill: Color, textColor: Color) {
        let resolved = ctx.resolve(Text(text).font(.system(size: 10 * boost, weight: .bold)).foregroundStyle(textColor))
        let size = resolved.measure(in: CGSize(width: 240 * boost, height: 40 * boost))
        let rect = CGRect(x: p.x - size.width / 2 - 5, y: p.y - size.height / 2 - 2,
                          width: size.width + 10, height: size.height + 4)
        let path = Path(roundedRect: rect, cornerRadius: 4)
        ctx.fill(path, with: .color(fill))
        ctx.stroke(path, with: .color(.white.opacity(0.85)), lineWidth: 1)
        ctx.draw(resolved, at: p)
    }

    private func drawQPin(_ ctx: inout GraphicsContext, at p: CGPoint, visible: Bool) {
        let b = boost
        let fill = visible ? Color(red: 1.0, green: 0.86, blue: 0.1) : Theme.control
        // 원작 명령 '괴도 표시 바꿈'(Ctrl+Q): 기본 Q 핀 ↔ 괴도Q 얼굴 아이콘(FACE80) 전환.
        if model.qFaceMarker, let face = AssetLoader.uiImage("FACE80") {
            let r: CGFloat = 19 * b
            let head = CGRect(x: p.x - r, y: p.y - 44 * b - r, width: r * 2, height: r * 2)
            var tri = Path()
            tri.move(to: CGPoint(x: p.x - 6 * b, y: p.y - 16 * b))
            tri.addLine(to: CGPoint(x: p.x + 6 * b, y: p.y - 16 * b))
            tri.addLine(to: CGPoint(x: p.x, y: p.y - 4 * b))
            tri.closeSubpath()
            ctx.fill(tri, with: .color(fill))
            ctx.stroke(tri, with: .color(.black), lineWidth: 1.5)
            let circle = Path(ellipseIn: head)
            ctx.drawLayer { layer in
                layer.clip(to: circle)
                layer.draw(Image(uiImage: face), in: head)
            }
            ctx.stroke(circle, with: .color(fill.opacity(visible ? 1 : 0.6)), lineWidth: 3 * b)
            ctx.stroke(circle, with: .color(.black), lineWidth: 1.2)
            if !visible {
                ctx.draw(Text("실종").font(.system(size: 9 * b, weight: .heavy)).foregroundStyle(.red),
                         at: CGPoint(x: p.x, y: p.y - 68 * b))
            }
            return
        }
        let head = CGRect(x: p.x - 15 * b, y: p.y - 44 * b, width: 30 * b, height: 30 * b)
        var tri = Path()
        tri.move(to: CGPoint(x: p.x - 6 * b, y: p.y - 16 * b))
        tri.addLine(to: CGPoint(x: p.x + 6 * b, y: p.y - 16 * b))
        tri.addLine(to: CGPoint(x: p.x, y: p.y - 4 * b))
        tri.closeSubpath()
        ctx.fill(tri, with: .color(fill))
        ctx.stroke(tri, with: .color(.black), lineWidth: 1.5)
        ctx.fill(Path(ellipseIn: head), with: .color(fill))
        ctx.stroke(Path(ellipseIn: head), with: .color(.black), lineWidth: 2)
        ctx.draw(Text(visible ? "Q" : "?").font(.system(size: 17 * b, weight: .heavy)).foregroundStyle(.black),
                 at: CGPoint(x: p.x, y: p.y - 29 * b))
        if !visible {
            ctx.draw(Text("실종").font(.system(size: 9 * b, weight: .heavy)).foregroundStyle(.red),
                     at: CGPoint(x: p.x, y: p.y - 56 * b))
        }
    }
}
