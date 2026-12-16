import sys, struct
sys.path.insert(0, "re")
from ne_parse import NE
from capstone import *

class NEDis:
    def __init__(self, path):
        self.ne = NE(path)
        self.d = self.ne.d
        self.relocs = {}   # (seg, off) -> (src, flags, t1, t2)
        self.seg_relocs = {}
        for s in self.ne.segs:
            rl = {}
            if s['nreloc']:
                o = s['reloc_off']
                for i in range(s['nreloc']):
                    src, fl, chain, t1, t2 = struct.unpack("<BBHHH", self.d[o+i*8:o+i*8+8])
                    cur = chain; guard = 0
                    while cur != 0xFFFF and cur < s['len'] and guard < 4000:
                        rl[cur] = (src, fl, t1, t2)
                        cur = struct.unpack("<H", self.d[s['fileoff']+cur:s['fileoff']+cur+2])[0]
                        guard += 1
            self.seg_relocs[s['idx']] = rl
        # map file offset -> (seg, off)
        self.cs = Cs(CS_ARCH_X86, CS_MODE_16)
        self.cs.detail = True
        # module names
        self.imports = self.ne.modrefs
        self.imp_names_off = self.ne.hdr + self.ne.imp_off
        self.imp_table_base = self.ne.hdr + self.ne.imp_off
        # imported names table base: compute from first modref
        m0 = struct.unpack("<H", self.d[self.ne.hdr+self.ne.modref_off:self.ne.hdr+self.ne.modref_off+2])[0]
        self.imp_base = self.imp_table_base  # offsets are relative to table start (offset 0 = empty string)
    def seg_of_fileoff(self, fo):
        for s in self.ne.segs:
            if s['fileoff'] <= fo < s['fileoff'] + max(s['len'],1) and s['len']:
                return s['idx'], fo - s['fileoff']
        return None, None
    def import_name(self, mod_idx, fl, t2):
        mod = self.imports[mod_idx-1] if 0 < mod_idx <= len(self.imports) else f"?mod{mod_idx}"
        if fl & 1:  # ordinal
            return f"{mod}!ord_{t2}"
        elif fl & 2:  # name offset
            o = self.imp_base + t2
            n = self.d[o]
            return f"{mod}!{self.d[o+1:o+1+n].decode('latin1')}"
        return mod
    def annot(self, seg, off):
        r = self.seg_relocs.get(seg, {}).get(off)
        if not r: return None
        src, fl, t1, t2 = r
        kind = fl & 3
        if kind == 0:
            return f"seg{t1}:{t2:04x}" if src in (2,3) else f"seg{t1}"
        elif kind in (1,2):
            return self.import_name(t1, fl, t2)
        else:
            return f"off seg{t1}+{t2:04x}" if t1 else f"osfix {t1}:{t2:04x}"
    def disasm(self, seg_idx, start, count=60):
        s = self.ne.segs[seg_idx-1]
        code = self.d[s['fileoff']+start: s['fileoff']+s['len']]
        out = []
        for ins in self.cs.disasm(code, start):
            ann = []
            # scan relocs within instruction bytes
            for i in range(ins.address, ins.address+ins.size):
                a = self.annot(seg_idx, i)
                if a: ann.append(f"[{i:04x}]={a}")
            out.append(f"  {ins.address:04x}: {ins.bytes.hex():<18} {ins.mnemonic} {ins.op_str}   {' '.join(ann)}")
            count -= 1
            if count <= 0: break
        return "\n".join(out)

if __name__ == "__main__":
    nd = NEDis("image/fs/GAME/DET.EXE")
    seg = int(sys.argv[1]); off = int(sys.argv[2], 16); n = int(sys.argv[3]) if len(sys.argv)>3 else 50
    print(nd.disasm(seg, off, n))
