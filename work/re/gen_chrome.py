"""DET.EXE NE 리소스의 MFC 프레임워크 크롬(툴바 비트맵·커서·아이콘)을 PNG로 추출한다.

- RT_BITMAP   (0x8002): 8종 — 8002(툴바 160x15), 809c(체커 8x8), f90d..f911(좌우 버튼 31x17 ×5상태), f912(12x10)
- RT_CURSOR   (0x8001): 27종 — 32x32/16x16 1bpp + AND 마스크, 앞 4바이트 = hotspot(x,y)
- RT_ICON     (0x8003): 1종 — 32x32 4bpp + AND 마스크
- RT_GROUP_*  (0x800c/0x800e): 그룹→리소스 ID 매핑(검증용)

출력: port/KaitoQ/KaitoQ/Resources/Images/MFCBMP_*.png, MFCCUR_*.png, MFCICON_*.png (×3 최근접 확대)
"""
import struct, sys, os
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ne_parse import NE

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
EXE = os.path.join(ROOT, "work", "image", "fs", "GAME", "DET.EXE")
OUT = os.path.join(ROOT, "port", "KaitoQ", "KaitoQ", "Resources", "Images")
SCALE = 3


def decode_dib(buf, with_mask=True):
    """BITMAPINFOHEADER DIB → RGBA Image. with_mask=True 이면 높이가 2배(XOR+AND)로 간주."""
    biSize, w, h, planes, bpp, comp, sizeimg, xppm, yppm, clrused, clrimp = struct.unpack("<IiiHHIIiiII", buf[:40])
    assert biSize == 40, biSize
    topdown = h < 0
    h = abs(h)
    real_h = h // 2 if with_mask else h
    npal = clrused if clrused else (1 << bpp if bpp <= 8 else 0)
    npal = min(npal, 256)
    pal = []
    off = 40
    for i in range(npal):
        b, g, r, _ = buf[off + i * 4: off + i * 4 + 4]
        pal.append((r, g, b))
    off += npal * 4
    stride = ((w * bpp + 31) // 32) * 4          # XOR(색상) 행 보폭
    mstride = ((w * 1 + 31) // 32) * 4            # AND(마스크) 행 보폭 — 항상 1bpp
    raw = buf[off:off + stride * real_h + (mstride * real_h if with_mask else 0)]
    if len(raw) < stride * real_h + (mstride * real_h if with_mask else 0):
        raise ValueError(f"short DIB data {len(raw)}")
    im = Image.new("RGBA", (w, real_h), (0, 0, 0, 0))
    px = im.load()
    mbase = stride * real_h
    for y in range(real_h):
        row_y = (real_h - 1 - y) if not topdown else y
        row = raw[row_y * stride:(row_y + 1) * stride]
        for x in range(w):
            if bpp == 1:
                idx = (row[x // 8] >> (7 - (x % 8))) & 1
            elif bpp == 4:
                b = row[x // 2]
                idx = (b >> 4) if x % 2 == 0 else (b & 0xF)
            elif bpp == 8:
                idx = row[x]
            elif bpp == 16:
                v = struct.unpack("<H", row[x * 2:x * 2 + 2])[0]
                r = ((v >> 10) & 31) * 255 // 31; g = ((v >> 5) & 31) * 255 // 31; b = (v & 31) * 255 // 31
                px[x, y] = (r, g, b, 255)
                continue
            elif bpp == 24:
                b, g, r = row[x * 3:x * 3 + 3]
                px[x, y] = (r, g, b, 255)
                continue
            else:
                raise ValueError(f"bpp {bpp}")
            r, g, b = pal[idx] if idx < len(pal) else (0, 0, 0)
            a = 255
            if with_mask:
                mrow_y = (real_h - 1 - y) if not topdown else y
                mrow = raw[mbase + mrow_y * mstride: mbase + (mrow_y + 1) * mstride]
                if (mrow[x // 8] >> (7 - (x % 8))) & 1:
                    a = 0
            px[x, y] = (r, g, b, a)
    return im


def main():
    ne = NE(EXE)
    os.makedirs(OUT, exist_ok=True)
    count = 0
    # 비트맵
    for r in ne.resources:
        if r['type'] == 0x8002:
            buf = ne.d[r['off']:r['off'] + r['len']]
            im = decode_dib(buf, with_mask=False)
            big = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
            big.save(os.path.join(OUT, f"MFCBMP_{r['id']:04x}.png"))
            count += 1
            print(f"MFCBMP_{r['id']:04x}.png {im.width}x{im.height}")
    # 커서
    for r in ne.resources:
        if r['type'] == 0x8001:
            buf = ne.d[r['off']:r['off'] + r['len']]
            hx, hy = struct.unpack("<HH", buf[:4])
            im = decode_dib(buf[4:], with_mask=True)
            big = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
            big.save(os.path.join(OUT, f"MFCCUR_{r['id']:04x}.png"))
            count += 1
            print(f"MFCCUR_{r['id']:04x}.png {im.width}x{im.height} hotspot=({hx},{hy})")
    # 아이콘
    for r in ne.resources:
        if r['type'] == 0x8003:
            buf = ne.d[r['off']:r['off'] + r['len']]
            im = decode_dib(buf, with_mask=True)
            big = im.resize((im.width * SCALE, im.height * SCALE), Image.NEAREST)
            big.save(os.path.join(OUT, f"MFCICON_{r['id']:04x}.png"))
            count += 1
            print(f"MFCICON_{r['id']:04x}.png {im.width}x{im.height}")
    # 그룹 매핑 검증
    for t, label in ((0x800c, "group_cursor"), (0x800e, "group_icon")):
        for r in ne.resources:
            if r['type'] == t:
                buf = ne.d[r['off']:r['off'] + r['len']]
                _, gtype, cnt = struct.unpack("<HHH", buf[:6])
                ids = []
                for i in range(cnt):
                    e = buf[6 + i * 14: 6 + (i + 1) * 14]
                    ids.append(struct.unpack("<H", e[12:14])[0])
                print(f"{label} {r['id']:#06x} type={gtype} count={cnt} -> {[hex(x) for x in ids]}")
    print("total", count)


if __name__ == "__main__":
    main()
