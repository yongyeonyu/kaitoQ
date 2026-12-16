#!/usr/bin/env python3
"""형사 테이블(origStaffTables) 의미 확정 결과를 게임 데이터에 반영한다.

확정 근거 (DET.EXE):
  seg11:0x1160 CStaff::Init — 0x19e8[idx*8] 4워드 -> [this+0x1552..0x1558]
  seg11:0x2f70 경로 탐색 래퍼 — [0x1552..0x1558]을 seg13:0xc10 으로 전달
  seg13:0xc10 — 노드(0xc0 스트라이드) 그래프 최단경로. 간선 클래스별 비용:
      [bp+0xe]=attr0 <- 0x404(전철), [bp+0x10]=attr1 <- 0x408(배),
      [bp+0x12]=attr2 <- 0x301(도로), [bp+0x14]=attr3 <- 0x402(다리)
  지도 DET 링크 레코드(100B, +0x00 클래스)를 전수 대조: 5개 지도 2,218개 링크가
  전부 0x301/0x402/0x404/0x408 중 하나이며, 노드 링크쌍 [이웃,링크번호]와 1:1 일치.
  타이머/능력치(0x1a20/0x1a4a)는 seg11:0x25bb·0x17fc·0x3406·0x713e 에서
  대기 게이지 상한(ms)·하품 임계(0xc44)·탐문 정보 입수 확률(0xc3a, rand()%256)·취조 자백 확률(0xc3c, rand()%256)로 쓰인다.
"""
import json, struct

MAPS = "../port/KaitoQ/KaitoQ/Resources/Data/maps.json"
GAME = "../port/KaitoQ/KaitoQ/Resources/Data/gamedata.json"
CLASSES = (0x301, 0x402, 0x404, 0x408)

def link_classes(mid):
    d = open(f"image/fs/GAME/DATA/{mid}INIT.DET", "rb").read()
    out = {}
    for o in range(0, len(d) - 100, 2):
        w = struct.unpack("<6H", d[o:o + 12])
        if w[0] in CLASSES and w[1] == 0 and w[2] == 0:
            link, a, b = struct.unpack("<3H", d[o + 6:o + 12])
            if a < 4096 and b < 4096 and link not in out:
                out[link] = w[0]
    return out

def main():
    maps = json.load(open(MAPS))
    total = 0
    for sc in maps["scenarios"]:
        lc = link_classes(sc["map"])
        # 노드 링크가 실제로 참조하는 번호만 유지(검증 포함)
        used = {}
        for n in sc["nodes"]:
            for tgt, lid in n["links"]:
                if lid not in lc:
                    raise SystemExit(f"{sc['map']} link {lid} missing")
                used[str(lid)] = lc[lid]
        sc["linkClasses"] = used
        total += len(used)
        print(sc["map"], "linkClasses", len(used))
    json.dump(maps, open(MAPS, "w"), ensure_ascii=False, separators=(",", ":"))
    print("total", total)

    g = json.load(open(GAME))
    t = g["origStaffTables"]
    t["note"] = t["note"] + (
        " | 확정: attrs4=[전철(0x404),배(0x408),도로(0x301),다리(0x402)] 간선별 경로 비용(seg13:0xc10), "
        "timer3=[대기 게이지 상한 ms, 0, 예비(-1=미사용)], "
        "ability3=[하품까지 대기 횟수, 탐문 정보 입수 확률/256, 취조 자백 확률/256]")
    t["semantics"] = {
        "attrs4": ["costSubway(0x404)", "costFerry(0x408)", "costRoad(0x301)", "costBridge(0x402)"],
        "timer3": ["idleGaugeMaxMs", "unused0", "reserved(-1)"],
        "ability3": ["yawnCountThreshold", "investigateTipProbabilityOf256", "interrogationConfessionProbabilityOf256"],
    }
    for i, s in enumerate(g["staff"]):
        a = t["attrs4"][i]; tm = t["timer3"][i]; ab = t["ability3"][i]
        s["costSubway"], s["costFerry"], s["costRoad"], s["costBridge"] = a
        s["idleMs"] = tm[0]
        s["reserved"] = tm[2]
        s["yawnCount"], s["tipRate"], s["confessRate"] = ab
        s.pop("speed", None)
        print(s["name"], "도로", s["costRoad"], "다리", s["costBridge"], "전철", s["costSubway"],
              "배", s["costFerry"], "| idle", s["idleMs"], "yawn", s["yawnCount"],
              "tip", s["tipRate"], "confess", s["confessRate"])
    json.dump(g, open(GAME, "w"), ensure_ascii=False, separators=(",", ":"))

if __name__ == "__main__":
    main()
