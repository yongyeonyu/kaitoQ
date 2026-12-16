#!/usr/bin/env python3
"""DET 잔여 영역의 '연결 경로 폴리라인' 레코드를 파싱해 maps.json 각 시나리오에 routes를 추가한다.

레코드 구조(MP01 0x9038에서 확인, 100바이트 고정):
  +0x00 u16 cls(769) / +0x02 0 / +0x04 0 / +0x06 링크번호 / +0x08 시작노드 / +0x0A 도착노드
  +0x0C u16 / +0x0E u16 / +0x10 0xFFFF / +0x12 u16
  +0x14 부터 (x,y) u16 쌍 20개 (도로를 따라 4px 간격, 미사용 점은 마지막 좌표 반복)

레코드는 20점 고정이라 긴 간선은 시작/끝이 노드에서 최대 27px 잘려 있다.
시작·끝이 노드 좌표와 30px 이내이면 노드 좌표를 양 끝에 보정해 전체 경로로 복원한다.
지도 밖 출구(원본 DET 좌표가 1280/1024 이상인 센티널 노드)는 폴리라인 끝점을 노드 좌표로 삼는다.
"""
import json, math, struct

MAPS = "../port/KaitoQ/KaitoQ/Resources/Data/maps.json"
DET_MAPS = "re/det_maps.json"


def parse_routes(path, nodes, out_idx):
    d = open(path, "rb").read()
    coord = {x["idx"]: [x["x"], x["y"]] for x in nodes}
    pat = b"\x01\x03\x00\x00\x00\x00"
    best = (0, -1)
    for o in range(0, len(d) - 100, 2):
        if d[o:o + 6] != pat:
            continue
        run = 0
        p = o
        while p + 100 <= len(d) and d[p:p + 6] == pat:
            run += 1
            p += 100
        if run > best[0]:
            best = (run, o)
    run, base = best

    # 1차: 레코드에서 원시 폴리라인 추출 + 지도 밖 출구 노드 좌표를 폴리라인 끝점에 스냅
    records = []
    for k in range(run):
        r = d[base + k * 100: base + k * 100 + 100]
        _, _, _, link, a, b, _, _ = struct.unpack("<8H", r[:16])
        if a not in coord or b not in coord:
            continue
        pts = struct.unpack("<40H", r[20:100])
        wp = [[pts[i], pts[i + 1]] for i in range(0, 40, 2)
              if pts[i] < 1280 and pts[i + 1] < 1024]
        while len(wp) > 1 and wp[-1] == wp[-2]:
            wp.pop()
        if len(wp) < 2:
            continue
        records.append((link, a, b, wp))

    for _, a, b, wp in records:
        if a in out_idx:
            coord[a] = list(wp[0])
        if b in out_idx:
            coord[b] = list(wp[-1])

    # 2차: 노드 좌표 보정 + 양 끝 정렬
    routes = {}
    good = 0
    for link, a, b, wp in records:
        ax, ay = coord[a]; bx, by = coord[b]
        if math.hypot(wp[0][0] - ax, wp[0][1] - ay) > 30 or math.hypot(wp[-1][0] - bx, wp[-1][1] - by) > 30:
            continue
        if math.hypot(wp[0][0] - ax, wp[0][1] - ay) > 0.5:
            wp.insert(0, [ax, ay])
        if math.hypot(wp[-1][0] - bx, wp[-1][1] - by) > 0.5:
            wp.append([bx, by])
        key = f"{a}-{b}"
        if key in routes:
            continue
        routes[key] = wp
        good += 1

    for n in nodes:
        n["x"], n["y"] = coord[n["idx"]]
    return routes, run, base, good


def main():
    maps = json.load(open(MAPS))
    det = json.load(open(DET_MAPS))
    total = 0
    for sc in maps["scenarios"]:
        mid = sc["map"]
        raw = {n["idx"]: (n["x"], n["y"]) for n in det[mid]["nodes"]}
        # 원본 DET에서 지도 밖(센티널 포함) 좌표를 가진 노드 = 출구/외부 연결 지점
        out_idx = {i for i, (x, y) in raw.items() if x >= 1280 or y >= 1024 or x < 0 or y < 0}
        path = f"image/fs/GAME/DATA/{mid}INIT.DET"
        routes, run, base, good = parse_routes(path, sc["nodes"], out_idx)
        sc["routes"] = routes
        links = sum(len(n["links"]) for n in sc["nodes"])
        total += good
        print(mid, "nodes", len(sc["nodes"]), "links", links, "records", run, "base", hex(base),
              "routes", good, f"records {good}/{run}", "out-of-map exits", len(out_idx))
    json.dump(maps, open(MAPS, "w"), ensure_ascii=False, separators=(",", ":"))
    print("total routes", total)


if __name__ == "__main__":
    main()
