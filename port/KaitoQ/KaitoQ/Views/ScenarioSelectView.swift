import SwiftUI
import UIKit

/// 5개 수사 파일(시나리오) 선택 화면. 원작의 지역 지도(MP01~MP05)를 미리보기로 보여준다.
struct ScenarioSelectView: View {
    let onStart: (Int) -> Void
    let onBack: () -> Void
    @EnvironmentObject var audio: AudioEngine
    @State private var selected: Int = 0

    private var scenarios: [Scenario] { GameLibrary.shared.scenarios }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width / max(geo.size.height, 1) > 1.6
            ZStack {
                Color.black
                if compact {
                    phoneContent(geo)
                } else {
                    let scale = min(geo.size.width / 800.0, geo.size.height / 600.0)
                    content
                        .frame(width: 800, height: 600)
                        .scaleEffect(scale)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { audio.playBGM("TITLE") }
    }

    // MARK: - 아이폰 가로 화면용 레이아웃

    private func phoneContent(_ geo: GeometryProxy) -> some View {
        let insets = PhoneSafeArea.insets
        return BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "\(Dialogue.systemMessage(61204, fallback: "지도 선택")) — \(Dialogue.systemMessage(61206, fallback: "파노라마 탐정게임 괴도Q"))")
                HStack(alignment: .top, spacing: 10) {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(Array(scenarios.enumerated()), id: \.offset) { idx, sc in
                                Button {
                                    selected = idx
                                    audio.playSFX("KAN")
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(uiImage: AssetLoader.uiImage(sc.map) ?? UIImage())
                                            .resizable().interpolation(.high).scaledToFill()
                                            .frame(width: 72, height: 54).clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("FILE \(idx + 1)  [\(sc.id)]")
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .foregroundColor(Theme.sub.opacity(0.6))
                                            Text(sc.title)
                                                .font(.system(size: 14, weight: .heavy))
                                                .foregroundColor(Theme.text)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                            Text("거점 \(sc.nodeCount)개 · 박물관 \(sc.museumNodes.count)곳")
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundColor(Theme.sub.opacity(0.7))
                                        }
                                        Spacer(minLength: 2)
                                        if selected == idx {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(Theme.green)
                                        }
                                    }
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected == idx ? Theme.controlHi : Theme.card2))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected == idx ? Theme.accent.opacity(0.75) : Theme.stroke, lineWidth: 1))
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                        .padding(6)
                    }
                    .frame(width: 340)
                    .frame(maxHeight: .infinity)

                    phoneDetail
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .padding(8)
            }
        }
        .padding(.leading, insets.leading + 8)
        .padding(.trailing, insets.trailing + 8)
        .padding(.top, insets.top + 4)
        .padding(.bottom, insets.bottom + 4)
    }

    @ViewBuilder
    private var phoneDetail: some View {
        if scenarios.isEmpty {
            Text("수사 파일 데이터를 불러오지 못했습니다.")
                .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let sc = scenarios[min(selected, scenarios.count - 1)]
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 10) {
                    Image(uiImage: AssetLoader.uiImage(sc.map) ?? UIImage())
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(width: 196, height: 148)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(sc.title)
                            .font(.system(size: 18, weight: .black, design: .rounded))
                            .foregroundColor(Theme.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(sc.synopsis)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .lineSpacing(1)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    phoneInfoRow("거점", "\(sc.nodeCount)개 (전철역·도로·다리·선착장)")
                    phoneInfoRow("경찰서", sc.nodes.first(where: { $0.idx == sc.policeNode })?.full ?? "-")
                    phoneInfoRow("호텔", sc.nodes.first(where: { $0.idx == sc.hotelNode })?.full ?? "-")
                    phoneInfoRow("표적지", "박물관·기념관·미술관 \(sc.museumNodes.count)곳")
                    phoneInfoRow("제한 시간", "제 5일 3시간 50분 30초")
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    WinButton(title: "뒤로", fontSize: 14, minHeight: 38) {
                        audio.playSFX("CLOSE")
                        onBack()
                    }
                    .frame(width: 130)
                    WinButton(title: "수사 개시", fontSize: 15, highlight: true, minHeight: 38) {
                        audio.playSFX("OPEN")
                        onStart(selected)
                    }
                    .frame(width: 200)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func phoneInfoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(key)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Theme.sub.opacity(0.65))
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
    }

    private var content: some View {
        BevelBox {
            VStack(spacing: 0) {
                TitleStrip(text: "\(Dialogue.systemMessage(61204, fallback: "지도 선택")) — \(Dialogue.systemMessage(61206, fallback: "파노라마 탐정게임 괴도Q"))")
                HStack(alignment: .top, spacing: 10) {
                    // 좌측: 시나리오 목록
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(Array(scenarios.enumerated()), id: \.offset) { idx, sc in
                                Button {
                                    selected = idx
                                    audio.playSFX("KAN")
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(uiImage: AssetLoader.uiImage(sc.map) ?? UIImage())
                                            .resizable().interpolation(.high).scaledToFill()
                                            .frame(width: 64, height: 51).clipped()
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("FILE \(idx + 1)  [\(sc.id)]")
                                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                                .foregroundColor(Theme.sub.opacity(0.6))
                                            Text(sc.title)
                                                .font(.system(size: 12, weight: .heavy))
                                                .foregroundColor(Theme.text)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.7)
                                            Text("거점 \(sc.nodeCount)개 · 박물관 \(sc.museumNodes.count)곳")
                                                .font(.system(size: 9, weight: .semibold))
                                                .foregroundColor(Theme.sub.opacity(0.7))
                                        }
                                        Spacer(minLength: 2)
                                        if selected == idx {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundColor(Theme.green)
                                        }
                                    }
                                    .padding(5)
                                    .frame(width: 292, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(selected == idx ? Theme.controlHi : Theme.card2))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(selected == idx ? Theme.accent.opacity(0.75) : Theme.stroke, lineWidth: 1))
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                        }
                        .padding(6)
                    }
                    .frame(width: 310, height: 500)

                    // 우측: 상세 정보
                    detailPanel
                }
                .padding(10)
            }
            .frame(width: 800, height: 600)
        }
        .frame(width: 800, height: 600)
    }

    @ViewBuilder
    private var detailPanel: some View {
        if scenarios.isEmpty {
            VStack {
                Spacer()
                Text("수사 파일 데이터를 불러오지 못했습니다.")
                    .font(.system(size: 13, weight: .bold)).foregroundColor(Theme.text)
                Spacer()
            }
            .frame(width: 450, height: 500)
        } else {
            let sc = scenarios[min(selected, scenarios.count - 1)]
            VStack(spacing: 8) {
                Image(uiImage: AssetLoader.uiImage(sc.map) ?? UIImage())
                    .resizable().interpolation(.high).scaledToFit()
                    .frame(width: 300, height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                Text(sc.title)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundColor(Theme.accent)
                Text(sc.synopsis)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                VStack(alignment: .leading, spacing: 3) {
                    infoRow("거점", "\(sc.nodeCount)개 (전철역·도로·다리·선착장)")
                    infoRow("경찰서", sc.nodes.first(where: { $0.idx == sc.policeNode })?.full ?? "-")
                    infoRow("호텔", sc.nodes.first(where: { $0.idx == sc.hotelNode })?.full ?? "-")
                    infoRow("표적지", "박물관·기념관·미술관 \(sc.museumNodes.count)곳")
                    infoRow("제한 시간", "제 5일 3시간 50분 30초")
                }
                .padding(8)
                .frame(width: 420, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                HStack(spacing: 8) {
                    WinButton(title: "뒤로", fontSize: 13) {
                        audio.playSFX("CLOSE")
                        onBack()
                    }
                    .frame(width: 120)
                    WinButton(title: "수사 개시", fontSize: 14, highlight: true) {
                        audio.playSFX("OPEN")
                        onStart(selected)
                    }
                    .frame(width: 180)
                }
                .padding(.top, 2)
            }
            .frame(width: 450, height: 500)
        }
    }

    private func infoRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(key)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(Theme.sub.opacity(0.65))
                .frame(width: 54, alignment: .leading)
            Text(value)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
    }
}
