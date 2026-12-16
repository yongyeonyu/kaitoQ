import struct, os, sys

IMG = "image/image.img"
PART_OFF = 32*512
data = open(IMG, "rb").read()
bs = data[PART_OFF:PART_OFF+512]
bps = struct.unpack("<H", bs[11:13])[0]
spc = bs[13]
reserved = struct.unpack("<H", bs[14:16])[0]
nfats = bs[16]
rootents = struct.unpack("<H", bs[17:19])[0]
fatsz = struct.unpack("<H", bs[22:24])[0]
total = struct.unpack("<I", bs[32:36])[0]

fat_off = PART_OFF + reserved*bps
root_off = fat_off + nfats*fatsz*bps
root_size = rootents*32
data_off = root_off + root_size
data_secs = total - (reserved + nfats*fatsz) - root_size//bps
max_cluster = data_secs // spc + 2
fat = list(struct.unpack("<%dH" % (fatsz*bps//2), data[fat_off:fat_off+fatsz*bps]))

def chain(c):
    out = []
    seen = set()
    while 2 <= c < 0xFFF8 and c not in seen:
        seen.add(c); out.append(c); c = fat[c]
    return out

def read_cluster(c):
    off = data_off + (c-2)*spc*bps
    return data[off:off+spc*bps]

def read_chain(start):
    return b"".join(read_cluster(c) for c in chain(start))

def parse_dir(raw, base=""):
    entries = []
    lfn = []
    for i in range(0, len(raw), 32):
        e = raw[i:i+32]
        if e[0] == 0: break
        if e[0] == 0xE5: continue
        attr = e[11]
        if attr == 0x0F:
            lfn.append(e); continue
        name = e[0:8].decode("cp949", "replace").rstrip()
        ext = e[8:11].decode("cp949", "replace").rstrip()
        short = name + ("."+ext if ext else "")
        longname = ""
        if lfn:
            parts = b"".join(x[1:11]+x[14:26]+x[28:32] for x in reversed(lfn))
            longname = parts.decode("utf-16-le", "replace").split("\x00")[0]
        lfn = []
        if short in (".", ".."): continue
        cluster = struct.unpack("<H", e[26:28])[0]
        size = struct.unpack("<I", e[28:32])[0]
        isdir = bool(attr & 0x10)
        entries.append((longname or short, short, attr, cluster, size, isdir))
    return entries

def walk(raw, path, out):
    for longname, short, attr, cluster, size, isdir in parse_dir(raw):
        p = os.path.join(path, longname)
        if isdir:
            os.makedirs(p, exist_ok=True)
            walk(read_chain(cluster) if cluster >= 2 else b"", p, out)
        else:
            blob = read_chain(cluster)[:size] if cluster >= 2 else b""
            with open(p, "wb") as f: f.write(blob)
            out.append((p, size, short, attr))

out = []
os.makedirs("image/fs", exist_ok=True)
root = data[root_off:root_off+root_size]
walk(root, "image/fs", out)
for p, size, short, attr in sorted(out):
    print(f"{size:>10}  {attr:02x}  {p}   [{short}]")
print("files:", len(out), "clusters:", max_cluster)
