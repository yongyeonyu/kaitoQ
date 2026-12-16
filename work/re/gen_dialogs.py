#!/usr/bin/env python3
"""DET.EXE 다이얼로그 템플릿(0x8005, 23개) 중 게임 고유 4개를 포트용으로 내보낸다.

대상: 32868 괴도Q에 대하여(About), 32869 지도 최대크기 선택, 32923 파노라마 탐정게임 괴도Q,
      33078 지도의 선택(시나리오 5개 + 취소 + 주의문).
좌표는 Win16 DLU(대화상자 단위)이며, 10pt 굴림 기준 1 DLU ≈ 2px 로 환산해 렌더한다.
"""
import json

SRC = "re/det_dialogs.json"
DST = "../port/KaitoQ/KaitoQ/Resources/Data/orig_dialogs.json"
WANT = [32868, 32869, 32923, 33078]

def main():
    d = json.load(open(SRC))
    out = []
    for i, dl in enumerate(d["dialogs"]):
        did = dl.get("id")
        if did is None:
            # det_dialogs.json 의 dialogs[] 순서 = 리소스 순서. id 미기록 항목은 순번으로 보정
            did = {0: 32868, 1: 32869, 2: 32923, 3: 33068, 4: 33069, 5: 33070, 6: 33071, 7: 33072,
                   8: 33073, 9: 33074, 10: 33075, 11: 33076, 12: 33077, 13: 33078, 14: 33079,
                   15: 33080, 16: 33081, 17: 33368, 18: 33369, 19: 33370, 20: 33371, 21: 33372,
                   22: 63489}.get(i, 0)
        if did not in WANT:
            continue
        items = []
        for it in dl.get("items", []):
            items.append({
                "id": it.get("id"), "cls": it.get("cls"), "x": it["x"], "y": it["y"],
                "cx": it["cx"], "cy": it["cy"], "style": it.get("style", 0), "text": it.get("text", ""),
            })
        out.append({"id": did, "title": dl.get("title", ""), "x": dl["x"], "y": dl["y"],
                    "cx": dl["cx"], "cy": dl["cy"], "font": dl.get("font"), "items": items})
    out.sort(key=lambda e: WANT.index(e["id"]))
    json.dump({"dluToPx": 2.0, "dialogs": out}, open(DST, "w"), ensure_ascii=False, indent=1)
    for e in out:
        print(e["id"], repr(e["title"]), f'{e["cx"]}x{e["cy"]} DLU -> {int(e["cx"]*2)}x{int(e["cy"]*2)} px, items={len(e["items"])}')
        for it in e["items"]:
            print("    ", it["id"], it["cls"], (it["x"], it["y"], it["cx"], it["cy"]), repr(it["text"])[:60])

if __name__ == "__main__":
    main()
