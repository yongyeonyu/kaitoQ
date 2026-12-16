"""미사용 문자열 84개(MFC 프레임워크 문자열)를 det_stringtable.json 에서 추출해 mfc_strings.json 으로 저장한다.

미사용 판정: det_stringtable.json(1,120개 ID별 문자열) 중 detlines.json(게임 문자열 114블록) 어디에도
등장하지 않는 문자열. 전부 MFC 툴바/상태바/파일 대화상자/문서 템플릿 프레임워크 문자열이다.
출력: port/KaitoQ/KaitoQ/Resources/Data/mfc_strings.json
"""
import json, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
st = json.load(open(os.path.join(ROOT, "work/re/det_stringtable.json")))
dl = json.load(open(os.path.join(ROOT, "port/KaitoQ/KaitoQ/Resources/Data/detlines.json")))
used = set()
for v in dl.values():
    for s in v:
        used.add(s)
unused = [(int(k), v) for k, v in st.items() if v not in used]
unused.sort()
out = {"count": len(unused), "note": "DET.EXE 문자열 테이블(0x8006) 중 게임 로직에 쓰이지 않는 MFC 프레임워크 문자열(툴바·상태바·파일 대화상자·문서 템플릿)", "strings": [{"id": i, "text": t} for i, t in unused]}
dst = os.path.join(ROOT, "port/KaitoQ/KaitoQ/Resources/Data/mfc_strings.json")
json.dump(out, open(dst, "w"), ensure_ascii=False, indent=0)
print("mfc strings", len(unused), "->", dst)
