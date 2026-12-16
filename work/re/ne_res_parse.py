import struct, sys, json, os
sys.path.insert(0,"re")
from ne_parse import NE
ne = NE("image/fs/GAME/DET.EXE")

def read_sz(d, o, cp="cp949"):
    e = d.index(b"\0", o)
    return d[o:e].decode(cp, "replace"), e+1

def parse_menu(d, o=0):
    ver, hdr = struct.unpack("<HH", d[o:o+4]); o += 4 + hdr
    out=[]
    while o < len(d):
        opt, mid = struct.unpack("<HH", d[o:o+4]); o += 4
        if opt & 0x10:  # popup
            if mid == 0 and d[o] == 0:
                o += 1; break
            name, o = read_sz(d, o)
            out.append(f"[POPUP {name!r}]"); continue
        name, o = read_sz(d, o)
        out.append(f"  {mid}: {name!r} opt={opt:#x}")
    return out

def parse_dialog(d):
    style = struct.unpack("<I", d[:4])[0]
    n = d[4]
    x,y,cx,cy = struct.unpack("<HHHH", d[5:13])
    o = 13
    # menu, class, caption
    if d[o] == 0xFF: o += 3
    else: menu, o = read_sz(d, o)
    if d[o] == 0xFF: o += 3
    else: cls, o = read_sz(d, o)
    cap, o = read_sz(d, o)
    res = dict(style=hex(style), n=n, rect=(x,y,cx,cy), caption=cap, items=[])
    if style & 0x40:  # DS_SETFONT
        pt = struct.unpack("<H", d[o:o+2])[0]; o += 2
        font, o = read_sz(d, o)
        res['font'] = (font, pt)
    o = (o + 3) & ~3
    for i in range(n):
        o = (o + 3) & ~3
        ix,iy,icx,icy, iid = struct.unpack("<HHHHH", d[o:o+10])
        istyle = struct.unpack("<I", d[o+10:o+14])[0]
        o += 14
        if d[o] == 0xFF:
            cls = f"#{struct.unpack('<H', d[o+1:o+3])[0]}"; o += 3
        else:
            cls, o = read_sz(d, o)
        text, o = read_sz(d, o)
        extra = struct.unpack("<H", d[o:o+2])[0]; o += 2 + extra
        res['items'].append(dict(id=iid, cls=cls, text=text, style=hex(istyle), rect=(ix,iy,icx,icy)))
    return res

strings = {}
for r in ne.resources:
    d = ne.d[r['off']:r['off']+r['len']]
    if r['type'] == 0x8006:
        o = 0; base = (r['id'] - 0x8001) * 16 if r['id'] >= 0x8001 else 0
        idx = 0
        while o + 1 <= len(d):
            ln = struct.unpack("<H", d[o:o+2])[0]; o += 2
            if ln == 0: idx += 1; continue
            s = d[o:o+ln].decode("cp949", "replace"); o += ln
            strings[r['id']*16 + idx] = s
            idx += 1

out = {"strings": {str(k): v for k, v in sorted(strings.items())}}
for r in ne.resources:
    d = ne.d[r['off']:r['off']+r['len']]
    if r['type'] == 0x8004:
        out['menu'] = parse_menu(d)
    if r['type'] == 0x8005:
        try:
            out.setdefault('dialogs', {})[str(r['id'])] = parse_dialog(d)
        except Exception as e:
            out.setdefault('dialogs', {})[str(r['id'])] = {"error": str(e), "hex": d[:64].hex()}
json.dump(out, open("re/ne_resources.json","w"), ensure_ascii=False, indent=1)
print("MENU:"); print("\n".join(out.get('menu', [])))
print("\nSTRINGS (non-empty):")
for k,v in sorted(strings.items()):
    if v.strip(): print(f"  [{k}] {v!r}")
print("\nDIALOGS:")
for k,v in sorted(out.get('dialogs',{}).items(), key=lambda kv:int(kv[0],16)):
    if 'error' in v: print(k, "ERR", v['error'], v['hex'][:60]); continue
    print(f"  dlg {k}: cap={v['caption']!r} rect={v['rect']} font={v.get('font')} n={v['n']}")
    for it in v['items']:
        print(f"     id={it['id']} cls={it['cls']} text={it['text']!r} style={it['style']} rect={it['rect']}")
