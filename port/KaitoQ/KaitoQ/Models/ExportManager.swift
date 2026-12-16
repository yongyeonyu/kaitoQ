import Foundation
import UIKit

/// 원작 [기능] 메뉴의 파일 출력 항목을 iOS 방식으로 구현한다.
/// - `게임 데이타 EPS파일 작성`: 현재 수사 상황을 Encapsulated PostScript(.eps)로 출력
/// - `Map OffScreen의 내용 BMP파일 저장`: 지도(1280x1024)와 마커를 24비트 BMP로 출력
@MainActor
enum ExportManager {
    static var exportDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("exports", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f.string(from: Date())
    }

    // MARK: - EPS (게임 데이터)

    /// PostScript 문자열 리터럴용 이스케이프(ASCII만 사용).
    private static func ps(_ s: String) -> String {
        var out = ""
        for ch in s.unicodeScalars {
            if ch == "(" || ch == ")" || ch == "\\" {
                out.append("\\")
                out.append(Character(ch))
            } else if ch.value >= 32 && ch.value < 127 {
                out.append(Character(ch))
            } else {
                out.append("?")
            }
        }
        return out
    }

    static func writeEPS(model: GameModel) -> URL? {
        let sc = model.scenario
        var ascii: [String] = []
        var notes: [String] = []
        notes.append("시나리오: [\(sc.id)] \(sc.title)")
        ascii.append("SCENARIO: [\(sc.id)] \(sc.map)")
        let clock = String(format: "DAY %d %02d:%02d:%02d", model.clockDay, model.clockHour, model.clockMinute, model.clockSecond)
        ascii.append("ELAPSED CLOCK: \(clock)")
        ascii.append("REMAINING: \(model.remainingText)")
        ascii.append("CRIMES: \(model.crimes)   HIDEOUT: \(model.hideoutFound ? "FOUND" : "UNKNOWN")")
        ascii.append("TRANSMITTER: \(model.transmitterAlive ? "ON" : "OFF") \(model.transmitterMinutesLeft)min   DETECTOR: \(model.detectorAlive ? "ON" : "OFF") \(model.detectorMinutesLeft)min")
        ascii.append("SQUAD: \(model.squadStatusText)")
        ascii.append("Q: \(model.thief.visible ? "TRACKED" : "LOST") at node \(model.thief.node)  lastKnown \(model.thief.lastKnownNode)")
        ascii.append("")
        ascii.append("STAFF:")
        for (i, s) in model.staff.enumerated() {
            let line = String(format: "  %d. %@  status=%d stamina=%.0f%% node=%d %@", i + 1, model.staffName(i), s.status, s.stamina, s.node, model.nodeLabel(s.node))
            ascii.append(line)
            notes.append(line)
        }
        ascii.append("")
        ascii.append("UNDERLINGS:")
        for u in model.underlings {
            ascii.append("  \(u.name) captured=\(u.captured) interrogated=\(u.interrogated)")
        }
        ascii.append("")
        ascii.append("RECENT LOG:")
        for l in model.log.suffix(12) { ascii.append("  " + l) }

        var eps = "%!PS-Adobe-3.0 EPSF-3.0\n"
        eps += "%%BoundingBox: 0 0 595 842\n"
        eps += "%%Title: KaitoQ Game Data (\(sc.id))\n"
        eps += "%%Creator: KaitoQ iOS Port\n"
        eps += "%%CreationDate: \(Date())\n"
        eps += "%%Pages: 1\n%%EndComments\n"
        eps += "% ---- 게임 데이터 요약(한글 원문) ----\n"
        for n in notes { eps += "% \(n.replacingOccurrences(of: "\n", with: " "))\n" }
        eps += "/Courier findfont 9 scalefont setfont\n"
        var y = 810
        for line in ascii {
            eps += "36 \(y) moveto (\(ps(line))) show\n"
            y -= 13
            if y < 40 { break }
        }
        eps += "showpage\n%%EOF\n"
        let url = exportDirectory.appendingPathComponent("kaitoq_\(sc.map)_\(stamp()).eps")
        do {
            try eps.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            print("[Export] EPS write failed: \(error)")
            return nil
        }
    }

    // MARK: - BMP (Map OffScreen)

    static func writeMapBMP(model: GameModel) -> URL? {
        let W = 1280, H = 1024
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: W, height: H))
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            if let map = AssetLoader.uiImage(model.scenario.map) {
                map.draw(in: CGRect(x: 0, y: 0, width: W, height: H))
            }
            // 거점 점
            for n in model.scenario.nodes {
                let r: CGFloat = n.isExit ? 5 : 3
                let rect = CGRect(x: CGFloat(n.x) - r, y: CGFloat(n.y) - r, width: r * 2, height: r * 2)
                cg.setFillColor(UIColor.black.withAlphaComponent(0.35).cgColor)
                cg.fillEllipse(in: rect)
                cg.setStrokeColor(UIColor.white.withAlphaComponent(0.7).cgColor)
                cg.setLineWidth(1)
                cg.strokeEllipse(in: rect)
            }
            // 괴도Q 표식
            let qIdx = model.thief.visible ? model.thief.node : model.thief.lastKnownNode
            if let qn = model.node(qIdx) {
                let c = CGPoint(x: CGFloat(qn.x), y: CGFloat(qn.y) - 26)
                let color = model.thief.visible ? UIColor(red: 1.0, green: 0.86, blue: 0.1, alpha: 1) : UIColor(white: 0.8, alpha: 1)
                cg.setFillColor(color.cgColor)
                cg.fillEllipse(in: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30))
                cg.setStrokeColor(UIColor.black.cgColor)
                cg.setLineWidth(2)
                cg.strokeEllipse(in: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30))
                let t = model.thief.visible ? "Q" : "?" as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 17, weight: .heavy), .foregroundColor: UIColor.black]
                let sz = t.size(withAttributes: attrs)
                t.draw(at: CGPoint(x: c.x - sz.width / 2, y: c.y - sz.height / 2), withAttributes: attrs)
            }
            // 형사 마커
            for i in model.staff.indices {
                let p = model.staffPosition(i)
                let r: CGFloat = 12
                let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
                cg.setFillColor(UIColor(model.staffStatusColor(i)).cgColor)
                cg.fillEllipse(in: rect)
                cg.setStrokeColor(UIColor.white.cgColor)
                cg.setLineWidth(2)
                cg.strokeEllipse(in: rect)
                let t = "\(i + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12, weight: .heavy), .foregroundColor: UIColor.white]
                let sz = t.size(withAttributes: attrs)
                t.draw(at: CGPoint(x: p.x - sz.width / 2, y: p.y - sz.height / 2), withAttributes: attrs)
            }
            // 워터마크
            let mark = "KaitoQ [\(model.scenario.map)] \(model.clockText)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: UIColor.white.withAlphaComponent(0.85)]
            mark.draw(at: CGPoint(x: 12, y: 10), withAttributes: attrs)
        }
        guard let cg = img.cgImage else { return nil }
        let url = exportDirectory.appendingPathComponent("kaitoq_map_\(model.scenario.map)_\(stamp()).bmp")
        return writeBMP(cg, width: W, height: H, to: url) ? url : nil
    }

    private static func writeBMP(_ image: CGImage, width: Int, height: Int, to url: URL) -> Bool {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        let cs = CGColorSpaceCreateDeviceRGB()
        let ok = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard ok else { return false }
        // 24비트 BGR, 행은 4바이트 정렬, 아래에서 위로 저장
        let rowSize = (width * 3 + 3) & ~3
        let pixelBytes = rowSize * height
        var out = Data()
        func le16(_ v: UInt16) { out.append(UInt8(v & 0xff)); out.append(UInt8((v >> 8) & 0xff)) }
        func le32(_ v: UInt32) { out.append(UInt8(v & 0xff)); out.append(UInt8((v >> 8) & 0xff)); out.append(UInt8((v >> 16) & 0xff)); out.append(UInt8((v >> 24) & 0xff)) }
        out.append(contentsOf: [0x42, 0x4d])          // "BM"
        le32(UInt32(14 + 40 + pixelBytes))
        le32(0); le32(UInt32(14 + 40))
        le32(40); le32(UInt32(width)); le32(UInt32(height))
        le16(1); le16(24); le32(0); le32(UInt32(pixelBytes))
        le32(2835); le32(2835); le32(0); le32(0)
        var row = [UInt8](repeating: 0, count: rowSize)
        for y in stride(from: height - 1, through: 0, by: -1) {
            let base = y * bytesPerRow
            for x in 0..<width {
                let p = base + x * 4
                row[x * 3] = pixels[p]       // B
                row[x * 3 + 1] = pixels[p + 1] // G
                row[x * 3 + 2] = pixels[p + 2] // R
            }
            out.append(contentsOf: row)
        }
        do {
            try out.write(to: url, options: .atomic)
            return true
        } catch {
            print("[Export] BMP write failed: \(error)")
            return false
        }
    }
}
