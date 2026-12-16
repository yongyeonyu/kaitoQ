#!/usr/bin/env python3
"""MSKR(도로) / MSKS(수역) / MSKT(교량·선로) 마스크로 각 간선의 지형을 판정해 maps.json 에 저장한다.

- 각 간선의 경로 폴리라인(없으면 노드 직선)을 2px 간격으로 샘플링해 세 마스크의 흑색 비율을 계산한다.
- MP02/MP05 의 MSKS 는 전체가 흑색(0)인 빈 마스크이므로 수역 판정에서 제외한다.
- 코드: r=도로(육상), b=교량·선로 일부(T>=0.3), t=선로 전용(T>=0.5 & R<0.25),
        s=수역 전용(S>=0.6 & R+T<0.25), u=마스크 밖
- 결과: maps.json 각 시나리오의 "terrain": {"min-max": "r"} (무방향, 키는 노드 idx 오름차순)
"""
import json, math
from PIL import Image

MAPS = "../port/KaitoQ/KaitoQ/Resources/Data/maps.json"
IMGDIR = "../port/KaitoQ/KaitoQ/Resources/Images"


def load_mask(mid, k):
    im = Image.open(f"{IMGDIR}/{mid}MSK{k}.png").convert("L")
    px = im.load()
    blk = sum(1 for y in range(0, 1024, 8) for x in range(0, 1280, 8) if px[x, y] < 128)
    ratio = blk / ((1280 // 8) * (1024 // 8))
    valid = not (ratio > 0.98 or ratio < 0.005)
    return px, valid


def sample_line(ax, ay, bx, by):
    steps = max(2, int(math.hypot(bx - ax, by - ay) // 2))
    return [(int(round(ax + (bx - ax) * i / steps)), int(round(ay + (by - ay) * i / steps)))
            for i in range(steps + 1)]


def classify(pts, masks, valid):
    n = 0
    c = {"R": 0, "S": 0, "T": 0}
    for x, y in pts:
        if not (0 <= x < 1280 and 0 <= y < 1024):
            continue
        n += 1
        for k in "RST":
            if valid[k] and masks[k][x, y] < 128:
                c[k] += 1
    if n == 0:
        return "u", {"R": 0.0, "S": 0.0, "T": 0.0}
    cov = {k: c[k] / n for k in "RST"}
    rt = cov["R"] + cov["T"]
    if valid["S"] and cov["S"] >= 0.6 and rt < 0.25:
        code = "s"
    elif cov["T"] >= 0.5 and cov["R"] < 0.25:
        code = "t"
    elif cov["T"] >= 0.3:
        code = "b"
    elif rt + (cov["S"] if valid["S"] else 0) >= 0.5:
        code = "r"
    else:
        code = "u"
    return code, cov


def main():
    maps = json.load(open(MAPS))
    total = {}
    for sc in maps["scenarios"]:
        mid = sc["map"]
        masks, valid = {}, {}
        for k in "RST":
            masks[k], valid[k] = load_mask(mid, k)
        nodes = sc["nodes"]
        coord = {n["idx"]: (n["x"], n["y"]) for n in nodes}
        routes = sc.get("routes") or {}
        terrain = {}
        stats = {}
        covsum = {"R": 0.0, "S": 0.0, "T": 0.0}
        cnt = 0
        for n in nodes:
            a = n["idx"]
            for (b, _lnk) in n["links"]:
                key = f"{min(a, b)}-{max(a, b)}"
                if key in terrain:
                    continue
                pts = routes.get(f"{a}-{b}") or routes.get(f"{b}-{a}")
                if not pts:
                    pts = sample_line(*coord[a], *coord[b])
                code, cov = classify(pts, masks, valid)
                terrain[key] = code
                stats[code] = stats.get(code, 0) + 1
                for k in "RST":
                    covsum[k] += cov[k]
                cnt += 1
        sc["terrain"] = terrain
        total[mid] = stats
        print(mid, "links", cnt, "terrain", stats, "masks valid", valid,
              "avg cov", {k: round(v / max(cnt, 1), 3) for k, v in covsum.items()})
    json.dump(maps, open(MAPS, "w"), ensure_ascii=False, separators=(",", ":"))
    print("total terrain", total)


if __name__ == "__main__":
    main()
