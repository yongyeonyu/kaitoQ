#!/usr/bin/env python3
"""ACT 팔레트(17개, 768B VGA)에서 페이드/명도 단계를 계산해 포트 데이터로 내보낸다.

근거 (DET.EXE):
  seg40:0x5e1..0x662 — 타이틀 뷰가 OPENPAL0/1/2 를 차례로 로드(this+0x38/+0x43c/+0x840,
      seg12:0x184 = 768B 팔레트 파일 로더). 3단계 = 타이틀 페이드 인.
  seg39:0x2b2 — ENDING.ACT 로드, ENDMSG%d.ACT(1..6) = 엔딩 메시지 점진 페이드.
  autodata 0x1a/0x2e/0x41 — DET_%02d.ACT(지도 팔레트 4종 명도 변주), MPWHITE(전백), BLACK(전흑).
각 단계의 '어두움'은 (1 - 휘도/최종단계 휘도) 로 계산한다.
"""
import glob, json, os

SRC = "image/fs/GAME/DATA"
DST = "../port/KaitoQ/KaitoQ/Resources/Data/palette_fades.json"

def lum(path):
    d = open(path, "rb").read()
    r, g, b = d[0::3], d[1::3], d[2::3]
    return sum(0.299 * r[i] + 0.587 * g[i] + 0.114 * b[i] for i in range(256)) / 256.0

def main():
    l = {os.path.basename(p)[:-4]: lum(p) for p in sorted(glob.glob(SRC + "/*.ACT"))}
    def stages(names, ref=None):
        ref = ref or names[-1]
        return [{"act": n, "luminance": round(l[n], 2),
                 "darkness": round(max(0.0, 1.0 - l[n] / l[ref]), 3)} for n in names]
    out = {
        "source": "DET.EXE seg40:0x5e1(OPENPAL0..2), seg39:0x2b2(ENDING/ENDMSG), autodata 0x1a/0x2e/0x41(DET_%02d/MPWHITE/BLACK)",
        "title": stages(["OPENPAL0", "OPENPAL1", "OPENPAL2"]),
        "ending": stages(["ENDMSG1", "ENDMSG2", "ENDMSG3", "ENDMSG4", "ENDMSG5", "ENDMSG6"]),
        "map": stages(["DET_00", "DET_01", "DET_02", "DET_03"], ref="DET_02"),
        "flash": {"act": "MPWHITE", "luminance": round(l["MPWHITE"], 2)},
        "black": {"act": "BLACK", "luminance": round(l["BLACK"], 2)},
        "endingBase": {"act": "ENDING", "luminance": round(l["ENDING"], 2)},
    }
    json.dump(out, open(DST, "w"), ensure_ascii=False, indent=1)
    print("title", [s["darkness"] for s in out["title"]])
    print("ending", [s["darkness"] for s in out["ending"]])
    print("map", [(s["act"], s["darkness"]) for s in out["map"]])
    print("flash", out["flash"], "black", out["black"], "endingBase", out["endingBase"])

if __name__ == "__main__":
    main()
