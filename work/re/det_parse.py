import struct, json, os

REC = 0x90
BASE = 0x30

RARE = set("긣깛긨깑볙벞뺞긫귽긬긚쁀뿆떞궻뤵밺롎갂뭤돷밪뎩뢎븊뗟궶궢뢯뚿")

def dec(raw: bytes) -> str:
    if not raw: return ""
    if raw == b"\x8f\x6f\x8c\xfb": return "出口"
    if raw == b"\x82\xc8\x82\xb5": return ""
    try:
        t = raw.decode("cp949")
        if any(c in RARE for c in t):
            try: return raw.decode("shift_jis")
            except Exception: return t
        return t
    except Exception:
        try: return raw.decode("shift_jis")
        except Exception: return raw.decode("cp949", "replace")

def parse_map(path):
    d = open(path, "rb").read()
    title = dec(d[8:28].split(b"\0")[0])
    nodes = []
    i = 0
    while True:
        o = BASE + i * REC
        w = struct.unpack("<14H", d[o:o+28])
        if w[9] != i: break
        name = dec(d[o+0x56:o+0x6d].split(b"\0")[0])
        line = dec(d[o+0x6d:o+0x76].split(b"\0")[0])
        kind = dec(d[o+0x76:o+0x8d].split(b"\0")[0])
        deg = w[12]
        links = []
        for k in range(deg):
            a, b = struct.unpack("<HH", d[o+0x1a+k*4: o+0x1a+k*4+4])
            links.append([a, b])
        nodes.append(dict(idx=i, name=name, line=line, kind=kind,
                          cls=w[3], sub=w[4], flag=w[6], x=w[7], y=w[8],
                          deg=deg, links=links))
        i += 1
    return dict(title=title, nodes=nodes)

if __name__ == "__main__":
    out = {}
    for m in ["MP01","MP02","MP03","MP04","MP05"]:
        r = parse_map(f"image/fs/GAME/DATA/{m}INIT.DET")
        out[m] = r
        ks = sorted(set(x["kind"] for x in r["nodes"]))
        print(m, r["title"], "nodes:", len(r["nodes"]), "| kinds:", ks)
    json.dump(out, open("re/det_maps.json","w"), ensure_ascii=False, indent=1)
