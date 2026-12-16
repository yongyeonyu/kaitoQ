import struct, os, sys, json

class NE:
    def __init__(self, path):
        self.d = open(path,'rb').read()
        e = struct.unpack("<I", self.d[0x3c:0x40])[0]
        self.e = e
        self.hdr = e
        self.entry_off, self.entry_len = struct.unpack("<HH", self.d[e+4:e+8])
        self.flags = struct.unpack("<H", self.d[e+0xc:e+0xe])[0]
        self.autodata = struct.unpack("<H", self.d[e+0xe:e+0x10])[0]
        self.heap, self.stack = struct.unpack("<HH", self.d[e+0x10:e+0x14])
        self.cs, self.ip = struct.unpack("<HH", self.d[e+0x14:e+0x18])
        self.ss, self.sp = struct.unpack("<HH", self.d[e+0x18:e+0x1c])
        self.nseg, self.nmod = struct.unpack("<HH", self.d[e+0x1c:e+0x20])
        self.nonres_size, self.seg_off_field, self.res_off, self.rname_off = struct.unpack("<HHHH", self.d[e+0x20:e+0x28])
        self.modref_off, self.imp_off = struct.unpack("<HH", self.d[e+0x28:e+0x2c])
        self.nonres_off = struct.unpack("<I", self.d[e+0x2c:e+0x30])[0]
        self.mov_entry_count, self.align_shift, self.targ_os_w = struct.unpack("<HHH", self.d[e+0x30:e+0x36])
        self.target_os = self.d[e+0x36]; self.os_flags = self.d[e+0x37]
        self.gangload_off, self.gangload_len, self.winver = struct.unpack("<HHH", self.d[e+0x38:e+0x3e])
        self._segments(); self._names(); self._imports(); self._resources()

    def _segments(self):
        self.segs = []
        base = self.hdr + self.res_off if False else None
        seg_off = self.hdr + self.seg_off_field
        self.seg_off = seg_off
        for i in range(self.nseg):
            sect, length, flags, minalloc = struct.unpack("<HHHH", self.d[seg_off+i*8:seg_off+i*8+8])
            self.segs.append(dict(idx=i+1, sect=sect, fileoff=sect<<self.align_shift, len=length, flags=flags, minalloc=minalloc))
        # reloc counts
        for s in self.segs:
            if s['flags'] & 0x0100:
                o = s['fileoff'] + s['len']
                s['nreloc'] = struct.unpack("<H", self.d[o:o+2])[0]
                s['reloc_off'] = o + 2
            else:
                s['nreloc'] = 0

    def _names(self):
        def pstr(o):
            n = self.d[o]; return self.d[o+1:o+1+n].decode('cp949','replace')
        # resident names
        o = self.hdr + self.rname_off
        self.resident = []
        while True:
            n = self.d[o]
            if n == 0: break
            name = self.d[o+1:o+1+n].decode('latin1')
            ordv = struct.unpack("<H", self.d[o+1+n:o+3+n])[0]
            self.resident.append((ordv, name)); o += 3 + n
        self.module_name = self.resident[0][1] if self.resident else ""
        # module refs
        self.modrefs = []
        base = self.hdr + self.imp_off
        for i in range(self.nmod):
            off = struct.unpack("<H", self.d[self.hdr+self.modref_off+i*2:self.hdr+self.modref_off+i*2+2])[0]
            self.modrefs.append(pstr(base+off))
        # non-resident names
        self.nonres = []
        o = self.nonres_off
        while o < len(self.d):
            n = self.d[o]
            if n == 0: break
            name = self.d[o+1:o+1+n].decode('latin1')
            ordv = struct.unpack("<H", self.d[o+1+n:o+3+n])[0]
            self.nonres.append((ordv, name)); o += 3 + n
        self.exports = self.resident[1:] + self.nonres

    def _imports(self):
        o = self.entry_off; end = o + self.entry_len
        self.entries = []
        ordinal = 1
        while o < end:
            cnt = self.d[o]; o += 1
            if cnt == 0: break
            seg = self.d[o]; o += 1
            if seg == 0:
                ordinal += cnt; continue
            if seg == 0xFF:
                for _ in range(cnt):
                    fl = self.d[o]; i3f = struct.unpack("<H", self.d[o+1:o+3])[0]; snum = self.d[o+3]; eo = struct.unpack("<H", self.d[o+4:o+6])[0]
                    self.entries.append(dict(ord=ordinal, flags=fl, seg=snum, off=eo)); o += 6; ordinal += 1
            else:
                for _ in range(cnt):
                    fl = self.d[o]; eo = struct.unpack("<H", self.d[o+1:o+3])[0]
                    self.entries.append(dict(ord=ordinal, flags=fl, seg=seg, off=eo)); o += 3; ordinal += 1

    def _resources(self):
        o = self.hdr + self.res_off
        self.res_align = struct.unpack("<H", self.d[o:o+2])[0]; o += 2
        self.resources = []
        while True:
            tid = struct.unpack("<H", self.d[o:o+2])[0]
            if tid == 0: break
            cnt = struct.unpack("<H", self.d[o+2:o+4])[0]
            o += 8
            for _ in range(cnt):
                foff, length, rflags, rid = struct.unpack("<HHHH", self.d[o:o+8])
                self.resources.append(dict(type=tid, count=cnt, off=foff<<self.res_align, len=length<<self.res_align, flags=rflags, id=rid))
                o += 12
            # type name string after entries
            if not (tid & 0x8000):
                o += 2  # ??? placeholder
                n = self.d[o]; o += 1 + n
            o += 0

if __name__ == "__main__":
    ne = NE(sys.argv[1])
    print("module:", ne.module_name, "| segments:", ne.nseg, "| modrefs:", ne.modrefs)
    print("entry: CS=%04x IP=%04x | SS=%04x SP=%04x | autodata seg=%d | align_shift=%d" % (ne.cs, ne.ip, ne.ss, ne.sp, ne.autodata, ne.align_shift))
    print("winver:", hex(ne.winver), "target_os:", ne.target_os, "flags:", hex(ne.flags))
    print("exports:", ne.exports)
    print("entry table:", [(e['ord'], e['seg'], hex(e['off']), e['flags']) for e in ne.entries])
    print("segments:")
    for s in ne.segs:
        print("  %2d sect=%5d off=%7d len=%6d flags=%04x reloc=%4d" % (s['idx'], s['sect'], s['fileoff'], s['len'], s['flags'], s['nreloc']))
    print("resources:", len(ne.resources))
    from collections import Counter
    c = Counter(r['type'] for r in ne.resources)
    print({hex(k):v for k,v in c.items()})
