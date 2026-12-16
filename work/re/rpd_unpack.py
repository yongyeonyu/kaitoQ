import struct, sys, os

def unpack_rpd(data: bytes):
    h0, h1, h2, h3 = struct.unpack("<IIII", data[:16])
    payload_len = h0 - 8
    src = data[16:16+payload_len]
    ring = bytearray(0x1000)
    si = 0xff0
    out = bytearray()
    pos = 0; flags = 0; nbits = 0
    while len(out) < h1:
        if nbits == 0:
            if pos >= len(src): break
            flags = src[pos]; pos += 1; nbits = 8
        bit = flags & 1; flags >>= 1; nbits -= 1
        if bit:
            if pos >= len(src): break
            b = src[pos]; pos += 1
            out.append(b); ring[si] = b; si = (si + 1) & 0xfff
        else:
            if pos + 1 >= len(src): break
            b1 = src[pos]; b2 = src[pos+1]; pos += 2
            off = ((b2 & 0xF0) << 4) | b1
            length = (b2 & 0x0F) + 3
            for i in range(length):
                v = ring[(off + i) & 0xfff]
                out.append(v); ring[si] = v; si = (si + 1) & 0xfff
    return (h0,h1,h2,h3), bytes(out[:h1])

if __name__ == "__main__":
    for path in sys.argv[1:]:
        d = open(path, "rb").read()
        hdr, out = unpack_rpd(d)
        name = os.path.basename(path)
        print(f"{name}: hdr={hdr} out={len(out)} head={out[:32].hex()}")
        open("re/decoded/" + name.replace(".RPD", ".bin"), "wb").write(out)
