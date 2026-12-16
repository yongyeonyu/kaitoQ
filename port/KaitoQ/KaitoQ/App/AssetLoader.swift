import UIKit

enum AssetLoader {
    /// 번들에 포함된 PNG/JPG 이미지를 로드한다. (고해상도 2x 에셋은 일부 JPEG로 패키징)
    static func uiImage(_ name: String) -> UIImage? {
        if let img = UIImage(named: name) { return img }
        for ext in ["png", "jpg", "jpeg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext),
               let data = try? Data(contentsOf: url),
               let img = UIImage(data: data) { return img }
        }
        return nil
    }
}
