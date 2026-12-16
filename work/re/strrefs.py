import sys, struct, json
sys.path.insert(0, "re")
from ne_parse import NE
ne = NE("image/fs/GAME/DET.EXE")
d = ne.d
TABLE = {int(k): v for k, v in json.load(open("re/det_strings.json")).items()}

def seg_of(off):
    for s in ne.segs:
        if s['len'] and s['fileoff'] <= off < s['fileoff']+s['len']:
            return s['idx'], off - s['fileoff']
    return None, None

def refs(sid):
    """Find code references to a string id. Returns list of (seg, off, kind)."""
    out = []
    pats = [(b'\x68', 'push'), (b'\x81\xc2', 'add_dx'), (b'\xb8', 'mov_ax'), (b'\xba', 'mov_dx'), (b'\xb9', 'mov_cx'), (b'\xbb', 'mov_bx'), (b'\xbe', 'mov_si'), (b'\xbf', 'mov_di')]
    for s in ne.segs[:54]:
        code = d[s['fileoff']:s['fileoff']+s['len']]
        for p, kind in pats:
            i = 0
            while True:
                j = code.find(p + struct.pack('<H', sid), i)
                if j < 0: break
                out.append((s['idx'], j, kind))
                i = j + 1
    return out

def datarefs(sid):
    """Data-segment word occurrences (tables)."""
    out = []
    pat = struct.pack('<H', sid)
    for s in ne.segs:
        if s['idx'] < 54 or not s['len']: continue
        seg = d[s['fileoff']:s['fileoff']+s['len']]
        i = 0
        while True:
            j = seg.find(pat, i)
            if j < 0: break
            out.append((s['idx'], j))
            i = j + 2
    return out

if __name__ == "__main__":
    ids = [int(x) for x in sys.argv[1:]]
    for sid in ids:
        print(f"[{sid}] {TABLE.get(sid,'?')!r}")
        for seg, off, kind in refs(sid):
            print(f"   code seg{seg} off {off:#06x} ({kind})")
        for seg, off in datarefs(sid):
            print(f"   data seg{seg} off {off:#06x}")
