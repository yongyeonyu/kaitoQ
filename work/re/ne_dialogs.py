"""DET.EXE NE 리소스에서 Win16 다이얼로그 템플릿(RT_DIALOG)·메뉴(RT_MENU)·버전 정보를 추출한다.
실측으로 확인한 Win16 템플릿 레이아웃:
  DLGTEMPLATE: style(DWORD) · cdit(BYTE) · x,y,cx,cy(int16×4) · menu(sz_or_ord) · title(sz_or_ord)
               · [fontSize(WORD) · fontFace(sz)]
  DLGITEMTEMPLATE: x,y,cx,cy(int16×4) · id(WORD) · unknown(WORD, 보통 0x000B=11/0x0001) · style(WORD)
               · class(BYTE: 0x80 BUTTON, 0x81 EDIT, 0x82 STATIC, 0x83 LISTBOX, 0x84 SCROLLBAR, 0x85 COMBOBOX)
               · text(sz) · extra(BYTE, 보통 0)
결과: re/det_dialogs.json + 요약 출력.
"""
import sys, struct, json
sys.path.insert(0, "re")
from ne_parse import NE

CLASS_NAMES = {0x80: "BUTTON", 0x81: "EDIT", 0x82: "STATIC", 0x83: "LISTBOX", 0x84: "SCROLLBAR", 0x85: "COMBOBOX"}

def read_sz_or_ord(b, o):
    v = struct.unpack("<H", b[o:o+2])[0]
    if v == 0:
        return "", o + 2
    if v == 0xFFFF:
        return f"#{struct.unpack('<H', b[o+2:o+4])[0]}", o + 4
    e = b.index(0, o)
    return b[o:e].decode("cp949", "replace"), e + 1

def parse_dialog(b):
    style = struct.unpack("<I", b[:4])[0]
    cdit = b[4]
    x, y, cx, cy = struct.unpack("<hhhh", b[5:13])
    menu, o = read_sz_or_ord(b, 13)
    title, o = read_sz_or_ord(b, o)
    font = None
    if o + 2 <= len(b):
        fs = struct.unpack("<H", b[o:o+2])[0]
        if 0 < fs < 40 and o + 2 < len(b):
            try:
                e = b.index(0, o + 2)
                cand = b[o+2:e].decode("cp949", "replace")
                if 0 < len(cand) <= 20 and all(ord(ch) > 0x20 for ch in cand):
                    font = dict(size=fs, face=cand); o = e + 1
            except Exception:
                pass
    items = []
    for _ in range(cdit):
        if o + 16 > len(b):
            items.append(dict(error="eof", off=o)); break
        ix, iy, icx, icy, iid, unk, ist = struct.unpack("<hhhhhHH", b[o:o+14]); o += 14
        icls = b[o]; o += 1
        e = b.index(0, o)
        txt = b[o:e].decode("cp949", "replace"); o = e + 1
        ex = b[o]; o += 1
        items.append(dict(id=iid, cls=CLASS_NAMES.get(icls, hex(icls)), clsId=icls, x=ix, y=iy, cx=icx, cy=icy,
                          unknown=unk, style=ist, text=txt, extra=ex))
    return dict(style=style, cdit=cdit, x=x, y=y, cx=cx, cy=cy, menu=menu, title=title, font=font, items=items, end=o, len=len(b))

def parse_menu(b):
    """Win16 MENU resource (RT_MENU 0x8004).

    Header: 4 bytes (WORD version=0, WORD offset=0); items start at 4.
    Each item: WORD flags; if MF_POPUP (0x0010) -> CP949 NUL string + children
    follow recursively; else WORD id + CP949 NUL string. MF_END (0x0080) marks
    the LAST sibling at the current level (it may sit on a popup item itself,
    after its children). A zero-flags/zero-id/empty-string record is a separator.
    """
    ver, off = struct.unpack("<HH", b[:4])
    pos = off if 4 <= off < len(b) else 4

    def read_cstr(p):
        e = b.index(0, p)
        # 0x1E is the Win16 mnemonic-underline marker for '&'
        return b[p:e].decode("cp949", "replace").replace("\x1e", "&"), e + 1

    def parse_level(p):
        items = []
        while p + 2 <= len(b):
            flags, = struct.unpack("<H", b[p:p + 2]); p += 2
            if flags & 0x10:  # MF_POPUP
                text, p = read_cstr(p)
                children, p = parse_level(p)
                it = dict(flags=flags, text=text, children=children)
            else:
                mid, = struct.unpack("<H", b[p:p + 2]); p += 2
                text, p = read_cstr(p)
                if flags == 0 and mid == 0 and text == "":
                    it = dict(kind="sep")
                else:
                    it = dict(flags=flags, text=text, id=mid)
            items.append(it)
            if flags & 0x80:  # MF_END: last sibling at this level
                break
        return items, p

    items, end = parse_level(pos)
    return dict(version=ver, items=items, end=end, len=len(b))

def main():
    ne = NE("image/fs/GAME/DET.EXE")
    d = ne.d
    by = {}
    for r in ne.resources:
        by.setdefault(r["type"], []).append(r)
    out = {"dialogs": [], "menu": None, "version": None, "accelerators": None}
    for r in sorted(by.get(0x8005, []), key=lambda r: r["id"]):
        b = d[r["off"]:r["off"] + r["len"]]
        try:
            dl = parse_dialog(b)
            dl["id"] = r["id"]
            out["dialogs"].append(dl)
        except Exception as e:
            out["dialogs"].append(dict(id=r["id"], error=f"{type(e).__name__}: {e}"))
    for r in by.get(0x8004, []):
        try:
            m = parse_menu(d[r["off"]:r["off"] + r["len"]])
            out["menu"] = m
            json.dump(m["items"], open("re/det_menu.json", "w"), ensure_ascii=False, indent=1)
        except Exception as e:
            out["menu"] = dict(error=str(e), hex=d[r["off"]:r["off"] + 64].hex())
    for r in by.get(0x8010, []):
        raw = d[r["off"]:r["off"] + r["len"]]
        # VS_VERSIONINFO: extract UTF-16 strings
        strs = []
        i = 0
        while i + 2 <= len(raw):
            # find key "StringFileInfo" etc.
            try:
                s = raw[i:i+2].decode("utf-16le")
            except Exception:
                s = ""
            i += 2
        import re
        for m in re.finditer(rb"(?:[\x20-\x7e]\x00){3,}", raw):
            strs.append(m.group().decode("utf-16le", "replace"))
        out["version"] = strs
    for r in by.get(0x8009, []):
        out["accelerators"] = d[r["off"]:r["off"] + r["len"]].hex()
    json.dump(out, open("re/det_dialogs.json", "w"), ensure_ascii=False, indent=1)
    for dl in out["dialogs"]:
        if "error" in dl:
            print(dl["id"], "ERR", dl["error"]); continue
        print(f"--- dialog id={dl['id']} title={dl['title']!r} rect=({dl['x']},{dl['y']},{dl['cx']},{dl['cy']}) items={dl['cdit']} font={dl['font']} parsed={dl['end']}/{dl['len']}")
        for it in dl["items"]:
            if "error" in it: print("    ERR", it); continue
            print(f"    id={it['id']:5d} {it['cls']:<8} ({it['x']},{it['y']},{it['cx']},{it['cy']}) {it['text']!r}")
    print("MENU:", json.dumps(out["menu"], ensure_ascii=False))
    print("VERSION:", out["version"])
    print("ACCEL:", (out["accelerators"] or "")[:120])

if __name__ == "__main__":
    main()
