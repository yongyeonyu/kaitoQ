import json, heapq

det = json.load(open("re/det_maps.json"))

def signed16(v):
    return v - 65536 if v > 32767 else v

def clamp_xy(x, y):
    x = signed16(x); y = signed16(y)
    x = min(max(x, 24), 1256)
    y = min(max(y, 24), 1000)
    return x, y

def label_of(n):
    if n["name"] == "出口":
        return "출구 " + n["line"].strip()
    s = (n["name"] + n["line"]).strip()
    return s

def full_label(n):
    lab = label_of(n)
    k = n["kind"]
    if k and k not in ("없음", "なし"):
        return lab + " " + k
    return lab

def dijkstra(nodes, src):
    dist = {src: 0}
    pq = [(0, src)]
    while pq:
        d, u = heapq.heappop(pq)
        if d > dist.get(u, 1e18): continue
        for v, w in nodes[u]["links"]:
            nd = d + max(w, 1)
            if nd < dist.get(v, 1e18):
                dist[v] = nd
                heapq.heappush(pq, (nd, v))
    return dist

META = {
 "MP01": dict(synopsis="D동 일대에서 괴도Q의 예고장이 도착했다. 전철역과 다리, 선착장이 얽힌 도심 외곽에서 Q를 추적하라.",
              hideout_rank=0.78, q_rank=0.42, u1_rank=0.62, u2_rank=0.88),
 "MP02": dict(synopsis="M촌에 모습을 드러낸 괴도Q. 터널과 숲길, 드라이브길이 이어지는 외곽 마을에서 수사망을 좁혀라.",
              hideout_rank=0.74, q_rank=0.38, u1_rank=0.58, u2_rank=0.84),
 "MP03": dict(synopsis="I섬으로 도주한 괴도Q. 연락교와 선착장, 섬도로를 따라 도주로를 봉쇄하라.",
              hideout_rank=0.80, q_rank=0.45, u1_rank=0.64, u2_rank=0.90),
 "MP04": dict(synopsis="H구 델타지대. 항구와 공장, 고가도로가 뒤엉킨 대규모 물류 지대에서 Q의 아지트를 찾아라.",
              hideout_rank=0.76, q_rank=0.40, u1_rank=0.60, u2_rank=0.86),
 "MP05": dict(synopsis="대도시 S의 최대작전. 고궁과 공원, 미술관이 있는 거대 도시 한복판에서 마지막 결전을 치러라.",
              hideout_rank=0.82, q_rank=0.44, u1_rank=0.66, u2_rank=0.92),
}

scenarios = []
for mid in ["MP01","MP02","MP03","MP04","MP05"]:
    r = det[mid]
    nodes = []
    for n in r["nodes"]:
        x, y = clamp_xy(n["x"], n["y"])
        nodes.append(dict(idx=n["idx"], name=n["name"], line=n["line"], kind=n["kind"],
                          label=label_of(n), full=full_label(n), cls=n["cls"], sub=n["sub"],
                          x=x, y=y, deg=n["deg"], links=n["links"]))
    police = None
    for pref in ("경찰서앞", "경찰서아래", "경찰서위", "경찰서좌측", "경찰서우측"):
        c = [n for n in nodes if n["kind"] == pref]
        if c: police = c[0]["idx"]; break
    if police is None:
        c = [n for n in nodes if "경찰서" in n["kind"]]
        police = c[0]["idx"] if c else 0
    hotel = None
    for pref in ("호텔앞", "호텔좌측", "호텔우측", "호텔사거리", "호텔아래", "호텔위"):
        c = [n for n in nodes if n["kind"] == pref]
        if c: hotel = c[0]["idx"]; break
    if hotel is None:
        c = [n for n in nodes if "호텔" in n["kind"]]
        hotel = c[0]["idx"] if c else 0
    museums = [n["idx"] for n in nodes if any(w in n["kind"] for w in ("박물관", "기념관", "미술관"))]
    exits = [n["idx"] for n in nodes if n["name"] == "出口"]
    dist = dijkstra(nodes, police)
    cand = [n for n in nodes if n["idx"] not in (police, hotel) and n["idx"] not in museums
            and n["idx"] not in exits and n["deg"] >= 2 and n["cls"] in (769, 1795, 1797, 1799, 1801, 1803, 1805, 1026, 1032)]
    cand.sort(key=lambda n: (dist.get(n["idx"], 10**9), n["idx"]))
    m = META[mid]
    def pick(rank):
        return cand[min(len(cand)-1, int(round(rank*(len(cand)-1))))]["idx"]
    hideout, qstart, u1, u2 = pick(m["hideout_rank"]), pick(m["q_rank"]), pick(m["u1_rank"]), pick(m["u2_rank"])
    # ensure distinct
    used = set()
    def uniq(v, step):
        while v in used:
            v = cand[(cand.index(next(c for c in cand if c["idx"] == v)) + step) % len(cand)]["idx"]
        used.add(v); return v
    hideout = uniq(hideout, 1); qstart = uniq(qstart, 2); u1 = uniq(u1, 3); u2 = uniq(u2, 5)
    scenarios.append(dict(id=mid, title=r["title"], synopsis=m["synopsis"], map=mid,
                          policeNode=police, hotelNode=hotel, museumNodes=museums, exitNodes=exits,
                          hideoutNode=hideout, qStartNode=qstart, underlingNodes=[u1, u2],
                          nodeCount=len(nodes), nodes=nodes))
    print(mid, r["title"], "nodes", len(nodes), "police", police, nodes[police]["label"],
          "hotel", hotel, nodes[hotel]["label"], "museums", len(museums), "exits", exits,
          "hideout", hideout, nodes[hideout]["label"], "qStart", qstart, nodes[qstart]["label"],
          "underlings", u1, u2)

out = {"version": 1, "timeLimitSeconds": ((5*24+3)*60+50)*60+30, "scenarios": scenarios}
json.dump(out, open("re/app_maps.json", "w"), ensure_ascii=False, indent=1)
print("written re/app_maps.json", len(json.dumps(out)))
