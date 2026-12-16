# 괴도Q (Kaito Q) Win95판 리버스 엔지니어링 & iOS/iPadOS 포트 보고서

작성일: 2026-12-16
대상: `KaitoQ_Win95_220901_Config.7z`, `KaitoQ_Win95_220901.7z.001`

---

## 1. 원본 아카이브 분석

| 항목 | 내용 |
|---|---|
| 압축 방식 | 7z (LZMA2 + 7zAES, AES-256). 헤더(파일명)는 비암호화 |
| 비밀번호 | `http://nemo838.tistory.com/` (두 아카이브 공통) |
| Config 아카이브 | 14개 항목: DOSBox 런처 설정(`autoexec.conf`, `edit.conf`), 부팅 스크린샷 6장(`boot_000~005.png`, 800x600), `info.txt`, `ExtraInfo.txt`, `GenreE.Dat`/`GenreK.dat`(장르: Simulation/시뮬레이션), `icon.jpg` |
| 게임 이미지 아카이브 | `image.img` (20,971,520 바이트, 단일 볼륨 `.001`로 완결) |

`info.txt`(CP949): `괴도 Q / 2022.09.01 수정: - 실행기 변경 (3.1 -> 95)` → 1995년 Windows 3.1용으로 출시된 게임을 2022년에 Win95/DOSBox 패키지로 재배포한 것.

## 2. 디스크 이미지 (`image.img`)

- MBR 파티션 1개: 타입 `0x06` (FAT16B), 시작 LBA 32, 40,928 섹터
- BPB: 512B/섹터, 1섹터/클러스터, 예약 1섹터, FAT 2벌 × 160섹터, 루트 엔트리 512개, 볼륨 라벨 `NO NAME`, OEM `MSDOS5.0`
- 파일 197개 (전부 `GAME/` 하위): `GAME/DET.EXE`(532,992B), `game.lnk`, `GAME/DATA/*`
  - `*.RPD` 145개 (그래픽/맵/UI), `*.DET` 10개 (맵별 `MPxxINIT.DET`/`MPxxUSER.DET`, 각 198,164B), `*.ACT` 17개 (768B 팔레트), `*.MID` 14개, `*.WAV` 13개
- 추출 도구: `work/fat16_extract.py` → `work/image/fs/` (원본 이미지에서 읽기 전용 파싱)

## 3. 실행 파일 `DET.EXE` (16비트 Windows NE)

| 항목 | 값 |
|---|---|
| 포맷 | MZ + NE (LINK 5.60), 16비트 Windows 3.x, MFC 기반 (`CMainFrame`/`CDetDoc`/`CDetView`) |
| 크기 | 532,992 바이트 |
| 세그먼트 | 62개 (1~54 코드, 55~57 소형 데이터, 58~61 BSS, 62 = AutoData/DGROUP 30,982B) |
| 임포트 모듈 | KERNEL, GDI, USER, KEYBOARD, WIN87EM, WING, COMMDLG, MMSYSTEM, SHELL (9개) |
| 진입점 | CS=0x001A, IP=0x0035 (익스포트 테이블: `___EXPORTEDSTUB`, `_AFX_VERSION`) |
| 리소스 | 239개: 다이얼로그 23, 문자열 테이블 160, 메뉴 1, 비트맵 8, 아이콘 1, 커서 27, 그룹 커서 16, 그룹 아이콘 1, RCDATA(버전 정보) 1 |
| 버전 정보 | FileVersion 1.0.010, CompanyName `FlipFlop`, Copyright (c) 1995 FlipFlop |

게임 타이틀: **파노라마 탐정게임 괴도Q for Windows** (1995, FlipFlop / News1 / ASCII Corporation, 한국어판).

### 게임 구성 (문자열/리소스에서 확인)

- 시나리오(맵) 5종: `MP01 D동의 공방전`, `MP02 Q, M촌에 나타나다`, `MP03 I섬의 도주극`, `MP04 H구 델타지대`, `MP05 대도시 S의 최대작전`
- 맵별 데이터: `%s.RPD`(1280x1024 파노라마 지도), `%sMSKR/MSKS/MSKT.RPD`(1bpp 마스크 3종), `%sSAT.RPD`(지역도), `%sINF.RPD`(거리 정보 패널), `%sINFO.RPD`(지역 설명 패널), `%sINIT.DET`/`%sUSER.DET`(초기/사용자 게임 데이터)
- 등장인물: 형사 7명(이원일, 서광섭, 박영수, 양성용, 박 선, 김정근, 안한모), 용의자 A~D, 괴도Q, 경찰대 6개 부대
- 형사 상태: 대기중 / 이동중 / 휴식중 / 탐문 수사중 / 아지트 수색중 / 취조중 / 구속중
- 시간 시스템: "수사를 진행할수 있는시간(남은시간): 제 N일 N시간 NN분 NN초", 속도 6단계(최저속~최고속)
- 이벤트 16종(`EVENT01~16.RPD`), 엔딩/게임오버/크레딧/스태프 그래픽, MIDI 14곡 + WAV 효과음 13종
- 메뉴 구조: 게임 시작/재개/종료, 보기(속도, 음악, 효과음, 수사판 표시, 괴도Q에 대하여)
- 맵 AI/노선 파일 참조: `.\MAP\%s_RD.AI`, `%s_TK.AI`, `%s_SU.AI`, `%s_SH.AI`, `%s_STA.AI`, `%s.INF`, `%s.LOG`, `%sCNCT.TBL` (디스크 이미지에는 미포함 → 실행 파일 내부 또는 DET에 통합된 것으로 판단)

## 4. RPD 그래픽 포맷 (핵심 성과)

`DET.EXE` 세그먼트 54의 디컴프레서(`0x5DB0`, `0x655C`, `0x6594`, 래퍼 `0x5D82`/`0x5CE8`, 로더 `0x5927`)를 디스어셈블하여 알고리즘을 완전히 복원했다.

### 4.1 컨테이너 헤더 (16바이트, little-endian)

| 오프셋 | 크기 | 의미 |
|---|---|---|
| 0x00 | 4 | `payload_len + 8` (파일 크기 - 8) |
| 0x04 | 4 | 비압축 출력 크기 (= 0x08 필드와 동일) |
| 0x08 | 4 | 비압축 출력 크기 |
| 0x0C | 4 | 0 (예약) |
| 0x10 | .. | LZSS 페이로드 (길이 = 0x00 필드 - 8) |

### 4.2 LZSS 알고리즘

- 4,096바이트 링 버퍼. 초기값: `ring[0x000..0xFEF] = 0`, `ring[0xFF0..0xFFF]`는 미사용. 쓰기 포인터 `si = 0xFF0`.
- 플래그 바이트 1개를 LSB부터 소비: `1` → 리터럴 1바이트, `0` → 매치 2바이트.
- 매치: `b1`, `b2`를 읽어 `offset = ((b2 & 0xF0) << 4) | b1` (12비트, 링 버퍼 **절대 인덱스**), `length = (b2 & 0x0F) + 3`.
  `for i in 0..<length: v = ring[(offset + i) & 0xFFF]; ring[si] = v; si = (si+1)&0xFFF; out.append(v)`
- 출력이 헤더의 비압축 크기에 도달하면 종료.
- 구현: `work/re/rpd_unpack.py` (검증 완료: 전 145개 파일 오류 없이 디코딩)

### 4.3 디코딩 결과 내부 구조

비압축 데이터는 Windows DIB 그대로다: `BITMAPINFOHEADER(40B) + 팔레트(BGRA 4B×N) + 픽셀(하단 기점, 행 4바이트 정렬)`.

| 유형 | 예시 | 규격 |
|---|---|---|
| 8bpp 배경/맵/UI | `MP01` 1280×1024, `TITLE`/`WALL` 640×480, `MP01INF` 148×384, `MP01INFO` 520×292, `MVCHIP` 256×512, `FACE**` 144×112, `EVENT**` 332×316 | 256색 팔레트 |
| 1bpp 마스크 | `MP01MSKR/MSKS/MSKT` 1280×1024, `RADARL1/2` 512×512, `SHAND` 672×280, `LHAND` | 2색(흑/백) 팔레트 |
| 소형 스프라이트 | `DAYS`(숫자 0~13), `IMARK`(용의자 아이콘), `ALWHEAD`, `CNCTCURS`, `CLKBK`, `TSCALE`, `STFBAL*`, `STFNAME`, `STAFF01`, `NEWS`, `T_BUT` | 8bpp |

- 변환 도구: `work/re/rpd2png.py` → `work/re/rpd_png/*.png` (145개 전부 성공)
- iOS 번들용으로는 RGBA PNG로 재인코딩(`port/KaitoQ/KaitoQ/Resources/Images/`, 약 17MB). ※ iOS 27 시뮬레이터에서 인덱스 컬러 PNG가 SwiftUI `Image(name:)`로 표시되지 않는 사례가 있어 RGBA로 통일.

### 4.4 기타 데이터

- `*.ACT` (768B): 256색 × RGB 3바이트 VGA 팔레트 (원작 `SetPaletteEntries`용)
- `*.DET` (198,164B): 매직 `0x021B0829` + 맵 제목(CP949, 32B 필드) + 수사 데이터(연결/루트/이동자/형사/용의자 테이블, 0xFF/0x00 패딩이 다수). `INIT`과 `USER`는 MP01/03/04/05에서 동일, MP02만 1,388바이트 차이.
- `*.MID`: 표준 MIDI (Format 1, 480 PPQ). `*.WAV`: PCM 8-bit mono 11,025Hz (13종).

## 5. iPad 네이티브 포트 v2 (`port/KaitoQ`)

### 5.1 아키텍처

- **XcodeGen + SwiftUI**, iOS 17.0+, **iPhone/iPad 겸용**(`TARGETED_DEVICE_FAMILY = 1,2`), 가로 방향 전용
- 에뮬레이션 없이 원작 에셋(디코딩된 PNG/JPG, MIDI, WAV)과 데이터(`maps.json`, `gamedata.json`)를 번들에 포함하고, 게임 로직 전체를 Swift로 재구현
- 원작 800×600 Win95 화면을 **논리 좌표 800×600**으로 재현하고, 안전 영역(상태 표시줄/홈 인디케이터)을 피한 영역에 비율 유지로 스케일(iPad·넓은 화면)
- **아이폰 가로(가로/세로 > 1.6)는 전용 네이티브 레이아웃**(`PhoneGameView.swift`)으로 전환: 지도를 노치·홈 인디케이터까지 화면 전체에 채우고, UI는 터치 크기(pt)로 고정 오버레이(상단 바·하단 형사 스트립·명령 카드·패널)

```
port/KaitoQ/
  project.yml                      XcodeGen 정의 (iPhone/iPad 겸용, AppIcon, -disable-sandbox)
  KaitoQ/
    App/KaitoQApp.swift            @main, AudioEngine 주입
    App/RootView.swift             타이틀 → 수사 파일 선택 → 게임 → 엔딩/게임오버 라우팅
    App/AssetLoader.swift          번들 이미지 로더(Asset Catalog → 파일 URL 폴백)
    Audio/AudioEngine.swift        AVMIDIPlayer(BGM 루프) + AVAudioPlayer(SFX)
    Models/GameData.swift          ScenarioNode/Scenario/StaffDef/GameLibrary, SaveManager(3슬롯)
    Models/GameModel.swift         핵심 엔진(CGameDoc 재구현): 시계·형사 지휘·Dijkstra 경로·괴도Q/부하 AI·탐지기 교란·이벤트 큐·승패 판정·세이브/로드
    Views/TitleView.swift          타이틀(TITLE) + Win95 패널(새 수사/이어하기/괴도Q에 대하여/크레딧)
    Views/ScenarioSelectView.swift 5개 수사 파일(MP01~MP05) 선택, 맵 미리보기·개요·거점 정보
    Views/GameView.swift           화면 비율 분기(아이폰=PhoneGameRoot / iPad=800×600 캔버스), 확대·팬, 디버그 훅
    Views/PhoneGameView.swift      아이폰 전용 게임 레이아웃(전체 화면 지도, 상단 바, 형사 스트립·명령 카드, 메뉴·수사판·거리 정보·동명 일람·세이브·정보·이벤트 패널)
    Views/MapCanvasView.swift      지도 뷰포트(viewSize/mapScale/tapRadius/markerBoost 파라미터, 드래그 팬, 탭→가장 가까운 거점), Canvas 오버레이(경로·마커·Q핀·아지트)
    Views/HUDViews.swift           수사판·경찰서·형사 카드·거리 정보·동명 일람·공지·정보 패널·세이브/로드·이벤트 다이얼로그
    Views/EventViews.swift         엔딩(사건 해결) / 게임 오버
    Resources/Images/*             145개 (대부분 2x 업스케일 PNG, MP01~MP05는 2x JPEG, *MSK*는 1x)
    Resources/Audio/*.mid,*.wav
    Resources/Data/maps.json       5개 시나리오 거점 그래프(노드/간선/좌표/분류/역할 노드)
    Resources/Data/gamedata.json   형사 7명 정의, 용의자, 상태, 배속, 크레딧
    Assets.xcassets/AppIcon        앱 아이콘 1024px
```

### 5.2 구현된 기능 (원작 흐름)

- **타이틀**: TITLE 아트, 새 수사 시작 / 이어하기(최신 슬롯) / 괴도Q에 대하여 / 크레딧
- **수사 파일 선택**: 5개 시나리오(FILE 1~5, MP01~MP05) 목록 + 맵 미리보기 + 개요 + 거점 수·경찰서·호텔·표적지·제한 시간
- **수사 화면**: 1280×1024 지도(팬·탭 이동 명령), 수사판(아날로그 시계, `제 N일`, 카운트다운, 범행 피해 건수·아지트 발견, 아이콘 4종, 형사 7명 상태), 경찰서(형사·용의자·괴도Q·경찰대), 형사 카드(얼굴, 소속, 활동, 체력 바, 기분, 명령 버튼), 하단 상태바(원작 문구 `수사를 진행할수 있는시간(남은시간): 제 N일 N시간 N분 N초`)
- **명령**: 이동(최단 경로 Dijkstra, 노란 점선 경로·목적지 링), 탐문수사(45분), 아지트 수색(60분), 휴식, 체포, 취조(90분), **검문소 설치**, 명령취소
- **검문소**: 형사가 거점에 검문소를 설치해 대기(상태 `검문중`, 청록 마커) → [Q]가 그 거점으로 들어오면 검문 판정(성공 시 검거, 실패 시 검문소 파괴·형사 체력 -18·[Q] 인접 거점 도주)
- **체포 판정**: 단독 성공 기본 58% + 같은 거점 대기 형사 1명당 +14% + 예감×3.5%(최대 95%). 실패 시 [Q]가 인접 거점으로 도주(EVENT08)
- **괴도Q 변수**: 형사가 있는 거점에 들어오면 35% 확률로 열기구를 타고 다른 거점으로 도주(EVENT14, `BALLOON.WAV`), 4~7시간마다 주민신고 이벤트(EVENT12)
- **화면 확대**: 핀치 줌(1.0~3.0x) + 우하단 고정 HUD(`− 1.5x ＋`)·상단바(`축소 − / 1.0x / 확대 ＋`) 버튼(0.5x 단위, 배율 표시 탭 시 1.0x 복귀). 확대 중에는 드래그로 화면 팬(가장자리 클램프), 지도 자체 드래그 대신 화면 팬이 동작하며 탭·버튼은 그대로 사용 가능
- **아이폰 UI/UX**: 지도가 화면 전체를 채우고(가로 100%, 세로는 팬) UI는 안전 영역 안에 고정. 상단 바 = 타이틀·메뉴·상태(제N일/시계/피해/아지트 발견 여부/Q 탐지·실종)·속도·줌(`− 1.0x ＋`). 하단 = 형사 7명 스트립(얼굴·상태 점·상태명·체력 바, 선택 시 노란 강조, 같은 칩 재탭 시 카드 접기/펼치기). 선택 형사 카드 = 얼굴·소속·위치·활동·체력·기분 + 3×2 명령 버튼(탐문수사/아지트 수색/휴식, 체포/취조/검문소) + 명령 수행 중일 때만 표시되는 명령취소 행(높이 34~36pt, 대기중에는 행을 숨겨 카드를 짧게 유지). 메뉴 패널 = 수사판·거리 정보·동명 일람·저장·불러오기·탐지기·지역도·아지트·호텔·지역 정보·ABOUT·타이틀로·음악/효과음 토글·조작 안내(6항목 도움말)·닫기. 모든 패널(수사판·거리 정보·동명 일람·세이브/로드·정보·이벤트)은 아이폰 크기에 맞춘 카드형으로 제공하고, 이미지 테두리는 실제 이미지 비율에 맞춰 계산(`PhoneImage`), 확대는 지도 레이어에만 적용되어 UI는 고정 크기 유지, 버튼 탭 시 가벼운 햅틱. 타이틀은 블러 배경으로 좌우 여백 제거, 수사 파일 선택은 좌측 목록+우측 상세의 2단 레이아웃, 엔딩/게임오버는 컴팩트 조정
- **거리 정보**: 출구 1/2, 호텔, 박물관·기념관(시나리오별), 동명 일람(전체 거점 목록, 스크롤)
- **괴도Q AI**: 아지트로 향하는 경로를 75분/간선으로 이동, 탐지기 교란(확률 22%, 45~120분 실종 → 회색 `?` 핀), 부하 이동·체포·취조, 범행 발생 시 피해 건수 증가, 체포 성공 시 승리·제한 시간 소진 시 게임 오버
- **이벤트**: 시작 연출(Q의 전화 → 괴도Q 선언 → 수사 개시), 탐문/수색/취조 결과(장소별 EVENT 이미지·문구), 체포/연행, 탐지기 이상, 체력 경고, 아지트 발견 등 큐 기반 다이얼로그
- **세이브/로드**: 3슬롯 JSON(`Documents/saves/slotN.json`), 슬롯 요약(제목·남은 시간·일시)
- **엔딩/게임오버**: 사건 해결(ENDBG + 통계 + 대사), 게임오버(GAMEOVER 이미지 + 다시 도전/타이틀)
- **그래픽**: 2x Lanczos + UnsharpMask 업스케일(사용자 허용), 앱 아이콘 생성

### 5.3 빌드·실행

```bash
cd port/KaitoQ
xcodegen generate
xcodebuild -project KaitoQ.xcodeproj -scheme KaitoQ -sdk iphonesimulator \
  -destination 'platform=iOS Simulator,name=<iPad 시뮬레이터>' -configuration Debug -derivedDataPath build build
xcrun simctl install <UDID> build/Build/Products/Debug-iphonesimulator/KaitoQ.app
SIMCTL_CHILD_KAITOQ_DEBUG=game xcrun simctl launch <UDID> com.kaitoq.ios
```

- 시뮬레이터 검증용 환경변수: `KAITOQ_DEBUG` = `select` | `events` | `game` | `street` | `nodes` | `save` | `info` | `dosave` | `play` | `checkpoint` | `zoom` | `zoom2` | `victory` | `defeat`, `KAITOQ_SCENARIO=0..4`
- 이 환경에서는 Swift 매크로 플러그인 서버가 `sandbox-exec` 중첩으로 실패하여 `OTHER_SWIFT_FLAGS`에 `-disable-sandbox`를 추가했다. 일반 개발 환경에서는 제거해도 무방하다.
- **실기기 서명 빌드(완료)**: `project.yml`에 `DEVELOPMENT_TEAM: 4FWG8XXYM7`, `CODE_SIGN_STYLE: Automatic` 설정. `xcodebuild -sdk iphoneos -destination 'generic/platform=iOS' -configuration Release -derivedDataPath build_device -allowProvisioningUpdates build` → `BUILD SUCCEEDED`. 서명: `Apple Development: axony99@gmail.com (5M6F7NN5SW)`, 프로파일 `iOS Team Provisioning Profile: *`(만료 2027-09-26), 엔타이틀먼트 `4FWG8XXYM7.com.kaitoq.ios`·`get-task-allow=true`.
- **실기기 설치·실행(완료)**: `xcrun devicectl device install app --device 00008160-000E195A1140000A build_device/Build/Products/Release-iphoneos/KaitoQ.app` → 설치 성공, `devicectl device process launch`로 실행 및 프로세스 생존 확인(실기기 iPhone 18 Pro Max, iPhone19,7).
- 검증 스크린샷: `port/screenshots_v2/` (iPad: 타이틀, 수사 파일 선택, 메인 화면, 거리 정보, 동명 일람, 세이브/로드, 이벤트, 엔딩, 게임오버, 데모 플레이, 정보 패널, MP04)
- **iPhone 18 Pro 시뮬레이터**(`iPhone 18 Pro`, iOS 27.0 런타임, UDID `301BFE0E-98A2-48E6-9C36-B2CDC6650C33`)에도 동일 빌드 설치·실행 확인. 가로 2622×1206. 1차 검증(레터박스 레이아웃)은 `port/screenshots_iphone18/`, **아이폰 전용 레이아웃 적용 후 검증은 `port/screenshots_iphone18_v2/`**(01 타이틀·02 수사 파일 선택·03 게임·04 데모 플레이·05 메뉴·06 수사판·07 거리 정보·08 동명 일람·09 저장·10 정보·11/12 줌 1.5x/2.0x·13 검문소·14 엔딩·15 게임오버·16 시작 이벤트)에 저장. iPad(800×600 캔버스)는 `port/screenshots_v2/` 재촬영으로 회귀 없음 확인.

### 5.4 원작과의 차이 / 한계

상세 분석과 근거·개선 우선순위는 **`LIMITATIONS.md`** 참조. 요약:

- **DET 데이터**: 노드 테이블(파일의 10~13%)만 파싱. 잔여 87~90%(173~183KB/파일)는 연결별 경로 웨이포인트 폴리라인 등으로 추정되며 미파싱 → 지도 경로는 직선, 이동 시간은 좌표 거리 근사.
- **이동 시간**: 링크 두 번째 u16은 고유 '연결 번호'임을 확인(방향별 유일, 거리 상관 r=0.078)하고, 초기 구현의 오용을 **좌표 거리 기반(0.12분/px × 형사 속도 보정)** 으로 수정.
- **구현한 변수**: 검문소(단순화: 거점 설치·검문 판정·파괴 시 도주), 기구 도주, 주민신고, 체포 실패·도주.
- **미구현 메커니즘**: 발신기/행동개시 0시, 대중교통 단절, 탐지기 누적 수명, 경찰대(별도 유닛) 자동 체포·연행, 형사 대사 변형 랜덤화.
- **재구현 수치**: AI 주기·확률·명령 소요 시간·형사 스탯/보정식·배속 배수는 `GameModel.Rules`/`gamedata.json`의 포트 설계값(원작 테이블 미확인).
- **에셋**: 이미지 65/145장, 오디오 5/24개 미사용. `MSKR`(도로)·`MSKS`(수역)·`MSKT`(교량·선로류) 마스크 15장 미사용.
- **기타**: 부하 이름 일반화(용의자 A~D), 대사 변형 1종 고정, Split View 미지원. 실기기 서명·설치·실행 완료(iPhone 18 Pro Max). 아이폰 레이아웃은 iPhone 18 Pro 시뮬레이터(874×402pt)에서 검증했고, 실기기 장시간 밸런스·전 시나리오 완주는 미검증.

## 6. 이식 로드맵 상태

| 단계 | 내용 | 상태 |
|---|---|---|
| 1 | 아카이브 해제·FAT16 이미지 파싱·에셋 추출 | 완료 |
| 2 | NE 구조/리소스/문자열 분석, RPD LZSS·DIB 포맷 복원, 145개 이미지 디코딩 | 완료 |
| 3 | iOS 프로젝트 골격, 타이틀/지도/수사판/상태바/정보 패널/오디오 | 완료 |
| 4 | `DET` 5개 맵(MP01~MP05) 파싱: 거점 그래프·좌표·역할 노드 → `maps.json` | 완료 |
| 5 | 5개 시나리오 선택·전환, 지도 좌표↔거점 매핑, 경로 탐색(Dijkstra) | 완료 |
| 6 | 이벤트 엔진(EVENT01~16, 문자열 테이블 730종), 형사 지휘, 괴도Q/부하 AI, 탐지기 교란 | 완료 |
| 7 | 세이브/로드 3슬롯, 엔딩/게임오버/크레딧, Win95풍 다이얼로그 UI | 완료 |
| 8 | 앱 아이콘/에셋 카탈로그, iPhone/iPad 겸용 타깃, 2x 업스케일 그래픽, iPad·iPhone 18 Pro 시뮬레이터 검증 | 완료 |
| 9 | 화면 확대(핀치 1~3x·버튼·HUD·팬), 검문소·체포 확률·기구 도주·주민신고, 실기기 서명·설치(iPhone 18 Pro Max) | 완료 |
| 10 | 아이폰 전용 레이아웃(전체 화면 지도·상단 바·형사 스트립·명령 카드·메뉴/패널·타이틀/선택/엔딩 대응), iPad 회귀 확인, 실기기 재설치·실행 | 완료 |
| 11 | 미구현 메커니즘 원작 구현: 검문소 방향·경찰대 유닛·자동 폐쇄/복귀/미도착 보고, 발신기(0시·수명), 탐지기 누적 수명, 전철·선박 시간표, 출구 도주, 서장 보고, 원작 대사 95블록 873줄 랜덤화, 오디오 24개 전량 배치 | 완료 |

## 7. 재현 스크립트

| 파일 | 역할 |
|---|---|
| `work/fat16_extract.py` | `image.img` FAT16 파싱 및 전체 파일 추출 |
| `work/re/ne_parse.py` | NE 헤더/세그먼트/임포트/리소스/익스포트 파서 |
| `work/re/ne_dis.py` | 16비트 x86 디스어셈블러(리로케이션 주석 포함) |
| `work/re/ne_res_parse.py` | 메뉴/다이얼로그/문자열 리소스 파싱 → `work/re/ne_resources.json` |
| `work/re/rpd_unpack.py` | RPD LZSS 디컴프레서 |
| `work/re/rpd2png.py` | RPD(DIB) → PNG 변환기 (8/4/1/24bpp) |


## 8. 미구현 메커니즘 리버스 엔지니어링 및 구현 (v3)

### 8.1 문자열 테이블 재파싱과 대사 블록
- 원작 `DET.EXE` 문자열 테이블(타입 `0x8006`, 160블록)은 `[1바이트 길이][CP949][NUL]` 연속 구조이며, 16개 단위로 `stringID = (resID-1)*16 + idx`로 색인된다. 이를 `work/re/ne_res_parse.py`에서 재파싱해 `work/re/det_strings.json`(2,560 엔트리, 비공백 1,120줄)을 만들었다.
- 게임 문자열은 14줄 단위 "상황별 변형 블록"으로 정리되어 있다: 1000(호칭), 1100(응답), 1200(대기), 1250(거부), 1300(이동중 휴식), 1400(아지트 발견됨), 1500(승낙), 1600(도착 — **5등급×14 = 70줄**), 1700/1800(탐지 성공/실종 6), 2000~2600(피로·휴식), 3000~3700(탐문·아지트·시간 경고), 4000~4200(취조), 4500(교통 단절 14), 5000~5300(동료 의심), 5500~5660(상태 보고), 5700(컨디션), 5780(단독 체포 불가), 5800(졸음), 6000(잡담 **70**), 6300/6350(Q 혼잣말·전화), 6500~6800(추적·기구·부하·Q 검거), 6900(승리 **5등급×14 = 70**), 7000~7081(서장), 7100~7419(검문소·경찰대·교통·아지트 단발 메시지), 8000~8249(Q 조롱), 8300~8349(패배).
- `work/re/gen_detlines.py` → `Resources/Data/detlines.json`(95블록 873줄). 앱의 `Dialogue` 헬퍼가 블록·등급·변형을 고르고 `%1/%2/%3/%4/%5/%7/%8` 치환자를 채운다.
- 코드 참조 스캔(`work/re/strrefs.py`): `push imm16`·`add dx,imm16` 패턴으로 7110(seg4:0x4b28), 7170/7350/7380/7360(seg11:0x63de~0x684f), 7200(seg11:0x8688), 7100(seg11:0x872b), 7220(seg11:0x5d50) 등을 확인. 7309/7320/7330/7339 등은 코드 즉시값이 아닌 데이터 테이블(seg54) 참조임을 확인했다.

### 8.2 DET 데이터 잔여 영역 추가 분석
- 노드 부가 레코드: `0x50B2`부터 0x90바이트 간격으로 노드별 레코드가 반복되며, 내부에 CP949 라벨("사건현장", "병원" 등)이 들어 있다(노드별 장소 속성으로 추정).
- **연결 경로 폴리라인 구조 확인**: MP01 `0x909C`부터 **100바이트 고정 레코드** 349개가 연속된다.
  - `+0x00` u16 = 769(도로 클래스), `+0x02` 0, `+0x04` 0, `+0x06` 링크 번호(1..), `+0x08` 시작 노드, `+0x0A` 도착 노드, `+0x0C`/`+0x0E` 연결 번호, `+0x10` `0xFFFF`, `+0x12` 예약, `+0x14`부터 `(x,y)` u16 쌍 20개.
  - 검증: 레코드 0(링크 1, 4→27)은 (928,696)→…→(992,664)로 노드 4(912,704)에서 노드 27(992,664)까지 도로를 따라 4px 간격으로 이어지고, 마지막 좌표는 도착 노드 좌표와 일치한다. 349개 중 286개가 20점 모두 지도 범위(1280×1024) 안에 들어오며, 나머지 63개는 웨이포인트 수가 다른(20점 미만/초과) 레코드로 추정된다.
  - 포트 반영은 다음 단계(경로 렌더링·이동 시간 폴리라인 길이 기반 산출)로 남겨 두었다. 현재 이동 시간은 좌표 직선거리 기반.

### 8.3 구현 내용 (`GameModel.swift`, `Dialogue.swift`, `CheckpointPicker.swift`)
- **검문소·경찰대 유닛**: `CheckpointState{node, direction, phase(1 이동/2 검문/3 복귀), squadPath/Travel, activeAt, closeAt, expectedReturnAt, underlingName}`. 형사 [검문소] → 8방위 선택 → 30분 설치 → 경찰대 경찰서 출발(7170) → 도착 시 검문 개시(7380) → 480분 후 자동 폐쇄(7229→7120→7360) → 복귀. 복귀 예정 시각 초과 시 미도착 보고(7209). [Q] 진입 시 방향 일치 72%·불일치 32% 검문 성공 → 경찰대 명의 검거(7100). 실패 시 검문소 파괴(7419)·[Q] 도주, 동행 부하 65% 연행(7369).
- **발신기·탐지기 수명**: 경과 시계를 0시 기준으로 도입(상단 `제N일 HH:MM:SS` = 수사 경과 시각, 하단 바는 남은 시간). 발신기 48시간(4시간 전 경고 3710, 소진 7079), 탐지기 72시간(50/75/90% 경고 3706/3708/3711, 소진 3712). 둘 중 하나라도 소진하면 아지트 발견 전까지 [Q] 탐지 불가(실종).
- **대중교통**: 전철 05:00~24:00, 선박 06:00~20:00. 역↔역·선착장↔배 간선을 `route()`(운행시간 반영 다익스트라)에서 차단, 형사 이동 시 4500 블록 안내, 개시·종료 시 7309/7320/7330/7339 이벤트. [Q] 경로 탐색에도 동일 적용.
- **출구 도주**: [Q]가 출구 거점에 형사 없이 45~90분 대기하면 8300 문구로 게임 오버. 2일차 이후 20% 확률로 출구를 목표로 이동.
- **대사 랜덤화**: 도착 인사(체력 등급별 1600), 승낙·거부, 탐문·수색·취조 결과, 부하 검거, 체포 실패, 기구 도주, 주민신고, 탐지 복구/실종, 피로 경고, 서장 보고(8시간 주기), 승리(6900 등급 + 7040 + 6000), 패배(8300/8329/8340).
- **오디오**: ENDING(엔딩), BAD(체포 실패·검문소 파괴), RHYTHM_B([Q] 실종 중 BGM), SANADA(서장·브리핑), SANADA_B(수명 경고·독촉)로 미사용 5곡 전량 배치. `GameEvent.bgm`으로 이벤트별 BGM 지정.
- **UI**: 아이폰 상단 바 아래 메커니즘 스트립(발신기/탐지기 잔여, 경찰대 상태 탭 시 방향 선택·현황 창, 전철/선박 운행), iPad 하단 바 요약·TopBar 경과 시계·경찰서 패널 경찰대 상태, `CheckpointDirectionPicker`(3×3 방위 그리드·현재 위치·확률 안내·운영 중 검문소 즉시 폐쇄).
- **검증**: iPad 시뮬레이터 `screenshots_v2/21~26`(방향 선택, 검문중, 발신기 정지, 전철 개시, 자동 폐쇄 복귀, 엔딩), iPhone 18 Pro `screenshots_iphone18_v2/18~21`(방향 선택, 검문중, 게임, 게임오버) 확인.

### 8.4 경로 폴리라인 파싱·렌더 (v3 후속)
- `work/re/gen_routes.py`가 5개 맵 DET에서 100바이트 고정 경로 레코드를 파싱해 `maps.json` 각 시나리오에 `routes`(키 `"시작idx-도착idx"`, 값 `(x,y)` 목록)를 추가했다(총 1,453개, 맵별 278/204/321/367/283).
- `GameModel`은 간선 비용을 폴리라인 길이로 계산하고, `staffPosition`·`selectedRoute`가 폴리라인을 따라 보간·표시한다. 폴리라인 없는 간선은 직선 폴백.
- 검증: iPad `screenshots_v2/27_route.png`에서 선택 형사 경로가 도로를 따라 곡선으로 표시됨을 확인.

### 8.5 UI 모던 리스타일 (v3 후속)
- `Views/ModernTheme.swift` 신설: 다크 글래스 팔레트(`Theme.bg/card/card2/bar/control/controlHi/stroke/accent/blue/green/red/orange/sub`), `PressScaleStyle`(누름 시 0.96 축소), `glassCard(radius:fill:)`(라운드 14~16, 1px 스트로크, 그림자), `pillControl`.
- 공통 컴포넌트: `BevelBox`→글래스 카드, `TitleStrip`→액센트 캡슐 바 + 라운드 타이틀, `WinButton`→라운드 9 버튼(강조 시 앰버), `TopBar`/`BottomBar`→캡슐 필 버튼·구분 헤어라인, `NoticeBar`→캡슐 토스트.
- iPad: `BoardWindow`(형사 칩·아이콘 라운드), `PolicePanel`(얼굴 썸네일 라운드·선택 행 라운드), `StaffCardWindow`(얼굴 라운드·체력 캡슐 바), `StreetMenu`/`NodeListView`/`SaveLoadPanel`/`EventDialog`/`InfoPanelOverlay`(이미지·슬롯 라운드, 슬롯/항목 PressScale), `zoomHUD` 캡슐화, `TitleView`/`ScenarioSelectView`/`EventViews`(엔딩 통계 카드 라운드, 주요 버튼 앰버 강조, 세리프→라운드 타이포), `MapCanvasView` 라벨 색상.
- iPhone: `PhoneActionButton`(라운드 11·PressScale), `PhoneIconButton`/속도·상태 필/확대 클러스터/메커니즘 스트립/알림/형사 칩(캡슐·라운드), 메뉴·수사판·거리 정보·동명 일람·저장/불러오기·정보·이벤트·조작 안내 패널(라운드 글래스·라운드 행), `PhoneImage`(라운드 10 클립), `CheckpointDirectionPicker`(방향 버튼 라운드 9).
- 검증: iPad `screenshots_v2/ui2_*`·`ui3_ipad_game`, iPhone 18 Pro `screenshots_iphone18_v2/ui2_ph_*`·`ui3_game`. 서명 Release 재빌드 → iPhone 18 Pro Max 설치·실행 확인.

### 8.6 잔여 한계 보강 — 사운드 전수 점검, DET 100%, MSK 지형, 원작 자료실, 원작 [기능] 메뉴, 밸런스 자동 검증 (v3 후속 2)

**① 사운드 전수 점검 (`Audio/AudioEngine.swift` 재작성)**
- 세션 카테고리 `.ambient`(무음 스위치와 무관하게 재생), 오디오 인터럽트·출력 경로 변경 옵저버 등록, `playBGM(_:once:then:)`에 요청 곡/루프 여부/후속 곡/일시정지 위치를 보관해 음악 토글 OFF→ON 시 **끊긴 위치부터 재개**하도록 수정(이전에는 RHYTHM을 처음부터 다시 재생).
- 효과음은 12채널 동시 재생 풀(`sfxPlayers`)로 분리해 중첩 재생 시 기존 효과음이 끊기지 않게 했다. 파일 URL 캐시 적용.
- `runSelfTest()`(디버그 훅 `KAITOQ_DEBUG=audiotest`): 번들 MID 11곡·WAV 13개를 전부 로드·재생하고 길이/샘플레이트를 기록. **결과 24/24 OK, 실패 0** (`port/logs/audiotest.log`).
- 배치 보강: `HAPPY.MID`(승리 엔딩), `TAIHO.MID`(검거 성공), `HANKOU.MID`(체포 실패 추격 BGM), `GAMEOVER.WAV`(패배 효과음), `EVENT05`(아지트 발견 일러스트). 오디오 24개 전량 사용.

**② DET 잔여 영역 — 경로 레코드 100% 확보 (`work/re/gen_routes.py`)**
- 경로 레코드는 100바이트 고정이며 `+0x08/+0x0A` 시작·도착 노드, `+0x14`부터 `(x,y)` u16 20쌍이다. 기존에는 시작/도착 좌표 20px 이내 일치만 채택해 1,453개만 살렸으나, 맵 밖 출구 노드(좌표 65520/65512 등 센티널 또는 1280×1024 밖) 12개를 `work/re/det_maps.json` 원좌표 기준으로 식별하고 노드 좌표를 폴리라인 끝점에 스냅, 허용 오차 30px로 확대해 **1,920/1,920개(100%)** 를 `maps.json`에 반영했다(MP01 350, MP02 234, MP03 388, MP04 420, MP05 528).
- 노드 테이블 뒤 0x90바이트 간격 부가 레코드는 CP949 문자열이 `未使用地点`·`なし`(미사용 지점/없음)인 **필러 레코드**임을 확인했다. 활용 가능한 데이터가 없어 미사용으로 확정.

**③ MSK 마스크 활용 (`work/re/gen_masks.py`, `GameModel.transitKind`)**
- MSKR(도로)·MSKS(수역)·MSKT(교량/선로) 15장을 1280×1024 이진 마스크로 읽어(흑색 비율 0.5~98%만 유효, MP02/MP05의 MSKS는 전흑이라 무효) 각 간선 폴리라인을 2px 간격으로 샘플링, 최다 클래스를 지형 코드 `s`(수역)/`t`(선로)/`b`(교량)/`r`(도로)/`u`(미분류)로 `maps.json`의 `terrain["min-max"]`에 저장했다. 판정 통계: MP01 r172 t22 b8 s3 u8, MP02 r109 t7 b2 u6, MP03 r186 t11 s12 b11 u1, MP04 r207 s7 t9 b6 u11, MP05 r265 t13 b3 u30.
- `GameModel.transitKind(a,b)`: 전철역↔전철역=전철(1), 선착장↔선착장이라도 마스크가 도로/교량(r/b)이면 도보(0)·수역이면 선박(2), 일반 간선이라도 수역(s) 위면 선박(2), 그 외 도보(0). 수역 마스크가 전흑인 맵은 선착장 위상 규칙으로 폴백한다.

**④ 미사용 이미지 에셋 배치 — 원작 자료실 포함 140종 전량 사용**
- `Views/ModernExtras.swift` 신설: `QFaceView`(FACE80→81→82 3프레임 0.9초 순환), `ShareSheet`/`ShareItem`(UIActivityViewController), `FeatureMenuView`, `OriginalAssetsView`.
- **원작 자료실**(`OriginalAssetsView`): 번들 PNG 140장 전량을 5그룹(타이틀·엔딩 10 / 형사·인물 52 / 이벤트 일러스트 17 / 원작 UI 스프라이트 31 / 지역 지도·마스크 30)으로 스크롤 열람. 타이틀 화면 버튼·iPhone 인게임 메뉴·iPad 디버그 훅에서 연다.
- 배치: `NEWS`(수사판 범행 문구 앞 로고), `RADARL2`+`RADARL1`(탐지기 정보 패널 레이더 스코프), `QFaceView`+`DLGABOUT`(괴도Q에 대하여), `FLIPFLOP`+`ASCII`(크레딧 로고), `KOKOBAL1`(목적지 "이곳입니까?" 풍선), `WALL`(엔딩 배경), `ENDMSG`/`ENDCONT`+`ENDING.MID`(엔딩의 "원작 엔딩 보기"), `ENDBAL`(엔딩 풍선), `FACE?1`(여유)/`FACE?4`(지침) 표정.
- 원본 RPD에 알파가 없어 키컬러가 남아 있던 `KOKOBAL1/2`, `MVCHIP`, `RADARL1/2`(흰 배경→투명·라인 녹색), `FLIPFLOP`/`ASCII`(검정 배경→투명), `ENDBAL`(녹색 키→투명)을 RGBA로 변환했다.

**⑤ 원작 [기능] 메뉴 (`Views/ModernExtras.swift`, `Models/ExportManager.swift`)**
- iPad 상단 바 [기능] 버튼, iPhone [메뉴]의 "기능 (EPS/BMP)"·"연결 번호 ON/OFF" 항목으로 연다.
  - **연결 번호 표시**: 지도 각 간선 폴리라인 중간점에 원작 링크 번호(두 번째 u16)를 모노스페이스 파란 라벨로 표시.
  - **게임 데이타 EPS 파일 작성**: `%!PS-Adobe-3.0 EPSF-3.0`, BoundingBox 595×842, Courier 9pt ASCII 본문(시나리오·경과 시계·잔여 시간·범행·발신기/탐지기·경찰대·Q 추적·형사 7명·부하·최근 로그 12줄)과 한글 원문 주석을 `Documents/exports/kaitoq_<맵>_<시각>.eps`로 저장.
  - **Map OffScreen BMP 저장**: 1280×1024 지도 위에 거점 점·Q 핀·형사 마커·워터마크를 `UIGraphicsImageRenderer`로 렌더 후 24비트 BGR BMP(BITMAPINFOHEADER 40, 행 4바이트 정렬, 상향 저장)로 기록.
  - 저장 후 `ShareSheet`(iOS 공유 시트)로 파일 공유. `ExportManager.writeBMP`의 비트맵 포맷을 `premultipliedFirst|byteOrder32Little`(BGRA 메모리)로 수정해 채널 뒤바뀜을 해결했다.
- 검증(디버그 훅 `export`): `Documents/exports`에 EPS 2,142~2,160B, BMP 3,932,214B(= 54 + 1024×3840, 1280×1024×24bit) 생성 확인, BMP를 JPEG로 변환해 지도·거점·Q 핀·형사 마커·워터마크 정상 표시 확인.

**⑥ 밸런스 자동 검증 (`Models/BalanceSim.swift`)**
- 실제 `GameModel`을 헤드리스로 구동하는 자동 플레이(휴리스틱: 체력<35 휴식 → 같은 거점의 [Q] 체포 → 부하 검거 → 연행 부하 취조 → [Q] 식별 시 전원 집결 → 아지트 미발견 시 추격조·탐문조·탐색조 분담, 10분 스텝, 이벤트 자동 확인). 디버그 훅 `KAITOQ_DEBUG=balancesim`(환경변수 `KAITOQ_SIMRUNS`, `KAITOQ_SIM_CONFIGS`).
- **기본 규칙, 5개 시나리오 × 10판 = 50판: 승리 50/50(100%)**, 시나리오별 평균 승리 소요 0.9~2.2시간(제한 5.2일). 즉 5일 제한 내 승리·전 시나리오 완주는 가능하나 **최적 플레이 기준 난이도는 매우 낮다**(Q 체포 확률 0.58 + 형사 7명 집결 + 탐지기 추적이 강력).
- 튜닝 실험(Q 이동 15~40분, 교란 0.35~0.6/시간·90~360분, 개시 직후 교란 60~240분, 체포 0.50~0.58): 승률 83~100%, 평균 3.6~8.9시간. `Rules`의 밸런스 상수를 `static var`로 전환하고 `BalanceSim.apply(config:)`로 스윕할 수 있게 했다(예: `hop=15,startjam=240,jam=0.6,jamlo=150,jamhi=360,dwelllo=90,dwellhi=180,start=20,arrest=0.5` → MP02·MP03 각 5/6, 패배 사유 [Q] 출구 도주).
- 로그: `port/logs/balance_sim_default.txt`, `balance_sim_tuned1.txt`, `balance_sim_tuned2.txt`.

**⑦ 검증 화면 (iPhone 18 Pro / iPad 시뮬레이터)**
- iPhone(`port/screenshots_iphone18_v2/`): `ui4_game`(NEWS·Q핀·RADAR), `ui4_menu`, `ui4_gallery`(원작 자료실), `ui4_feature`(기능 메뉴), `ui4_linknum`(연결 번호), `ui4_balloon`(목적지 풍선), `ui4_info`(레이더 스코프), `ui4_route`(EVENT05 탐문), `ui4_victory`(WALL 배경·ENDBAL), `ui4_origending`(ENDMSG), `ui4_defeat`.
- iPad(`port/screenshots_v2/`): `ui4_ipad_game`, `ui4_ipad_info`, `ui4_ipad_feature`, `ui4_ipad_linknum`, `ui4_ipad_gallery`, `ui4_ipad_balloon`, `ui4_ipad_route`, `ui4_ipad_victory`, `ui4_ipad_defeat`, `ui4_ipad_origending`.

### 8.7 DET.EXE NE 리소스·데이터 세그먼트 추가 RE 및 포트 반영 (v3 후속 3)

**① 메뉴 리소스(RT_MENU 0x8004, id 32770) 전체 파싱 — `work/re/det_menu.json`**
- Win16 메뉴 레코드 형식 확정: 헤더 4B(`version=0`,`offset=0`) 뒤 항목 = `flags(WORD)` + (팝업 0x0010이면 텍스트만, 아니면 `id(WORD)`+텍스트) + `NUL` 종료 CP949 문자열. `0x0010`=팝업, `0x0080`(MF_END)=**해당 레벨의 마지막 항목 표시(종료 레코드가 아님)**, `0x0000 & id=0 & 빈 문자열`=구분선. `\x1e`는 `&`(밑줄 니모닉). 512B 중 462B 소비.
- 트리:
  - `게임(&G)` → `수사 개시`(32804 Q, M촌에 나타나다. / 32805 I 섬의 도주극 / 32803 D동의 공방전 / 32806 H구 델타지대 / 32807 대도시 S의 최대 작전), `수사 재개`(32798/32800/32797/32801/32802 — 동일 5종), 구분선, `종료(&X)`(57665)
  - `기능(&F)` → `게임 속도(&G)`(32773 최저속…32778 최고속, `\tCtrl+1`…`\tCtrl+6`), `음악(&M)`(32786), `효과음(&S)`(32787), `수사판 표시(&C)`(32785), 구분선, `괴도 Q에 대하여(&A)...`(57664)
- 원작 리소스의 오타 확인: 최저속 항목이 `최저속trl+1`(탭+`C` 누락).
- 시나리오 명령 ID→맵 매핑 확정(seg3 핸들러 0x2bb0/0x2bd2/0x2bf4/0x2c16/0x2c38이 오토데이터 0x2c8~0x2dc의 far 포인터 `MP01..MP05`를 넘김): **MP01=D동의 공방전, MP02=Q, M촌에 나타나다., MP03=I 섬의 도주극, MP04=H구 델타지대, MP05=대도시 S의 최대 작전**.
- 다이얼로그 33078 `지도의 선택` 버튼은 별도 표기(`I열도의 도주극`, `대도시S의 최대작전`), 32868 `괴도Q에 대하여` = `파노라마 탐정게임 괴도 Q` / `Copyright (C) 1995 by FlipFlop` / OK, 32869 `지도 최대크기 선택` = 슈퍼 VGA(800×600, id 122) / VGA(640×480, id 123), 32923 = `파노라마 탐정게임 괴도Q`(14pt) 확인.

**② 문자열 테이블(RT_STRING 0x8006, 160블록) 전량 파싱 — `work/re/det_stringtable.json`**
- 16슬롯×`[1B 길이][CP949]` 블록 160개 → **1,120개 문자열**(ID = (블록id−0x8001)×16 + 슬롯). 포트 `detlines.json`(95블록 873줄)과 대조해 미사용 235개 분류:
  - **32768~32787 명령 설명**: 새로운 게임 시작 / 게임 데이타 로드 / 게임 데이타 세이브 / 게임 데이타 EPS파일 작성 / 최저 속도 플레이…최고속 플레이 / 연결 번호 표시 / Map OffScreen의 내용 BMP파일 저장 / 괴도 표시 바꿈 / 수사판 출력 / 음악 ON/OFF / 효과음 ON/OFF.
  - **8000~8370 Q 도발·종료 메시지**(8001 '세가지의 정도', 8002 '4번이나 실패했지', 8003 '5번의 실패', 8300 출구 도주, 8310 수사 정지, 8320 오체포 사표, 8330~8350 5일 만료 3종, 8360/8370).
  - **형사 음성 1020~1048(호칭)·1114~1134(보스 응답)·1706~1711/1806~1811(탐지기 포착/이탈)·5714~5769(피로·컨디션 5등급×변형)·7140~7460(보고)**. 포트는 일부 블록(1600/6000/6900/3706/3708/3711/3712/1800/8300/61212 등)만 사용 중.
  - **시스템/에러 61204~61216**: `지도 선택`, `동시에 지도의 수사를 재개할수 없습니다.`, `파노라마 탐정게임 괴도Q`, 256컬러 경고, `수사번호가 틀렸습니다…`, `괴도 Q CD-ROM 타이틀을 입력하십시요…`(CD 타이틀 검사), `게임 준비가 완료 되었습니다.`, `한가지 충고를 하겠다. 지금 상황은 %d일째 %d시%d분%d초 이다…`, 61213 동일 지도 재수사 권유.
  - MFC 표준 문자열(57344~61988) 다수.

**③ 가속기 테이블(RT_ACCELERATOR 0x8009, 256B) — 5B 레코드 28개**
- 레코드 = `flags(1) · key(2, LE) · cmd(2, LE)`; 0x0b=Ctrl 계열, 0x0f/0x1f=추가 수식, 0x03/0x07=창 패널 전환, 0x80은 Z(실행취소).
- 주요 매핑: **Ctrl+1..6 → 0x8005..0x800a(게임 속도)**, Ctrl+N(0x8000 새 게임), Ctrl+L(0x8001 로드), Ctrl+S(0x8002 세이브), Ctrl+M(0x8004 EPS), Ctrl+Shift+N(0x800b 연결 번호), Ctrl+Q(0x8010 괴도 표시 바꿈), Ctrl+C/X/V/Z/O(클립보드·열기), Ctrl+Shift+0..6 → 0x8016..0x801c, Ctrl+Shift+A → 0x8015, Ctrl+Shift+L → 0x8014.
- **정정(§8.8 확인)**: `Ctrl+Shift+0..6`(0x8016..0x801c)은 속도가 **아니다**. 핸들러 seg4:0x5432~0x54ce는 0..6을 인자로 `seg4:0x53e8(idx)`를 호출하고, 이는 메인 뷰(seg6)의 `0x621e(idx)`(현재값 읽기)·`0x61c6(idx, flag)`(형사별 플래그 `[0x1216+idx*4]`를 `(0x100,1)`↔`(0x80,0)` 토글)로 이어진다. 0..6 = **형사 7명 선택/강조 토글**이며 속도 단계(6개)와 무관하다. 속도표 인덱스 6 초과 문제는 없음.

**④ 게임 속도표 (오토데이터 seg62 0x224, 6B×6) + 세터/틱 소비 코드**
- 세터 seg54:0x0ea0: `[this+0xd0]=speed; si=0x224+speed*6; 6B를 [this+0xca]에 복사`. 소비 seg3:0x2788: 경과 타이머가 `[bx+0xca]`(DWORD 간격 ms)를 넘으면 `[bx+0xce]`(WORD 스텝)만큼 진행.
- 표 값: **(500ms,1) (250ms,1) (200ms,1) (100ms,1) (100ms,2) (100ms,4)** → 초당 틱 **2 / 4 / 5 / 10 / 20 / 40**. 명칭은 최저속·저속·표준1·표준2·고속·최고속.
- **포트 반영**: `gamedata.json`·`GameData.swift`의 `speedMultipliers`를 `[1,2,4,8,16,32]` → **`[2,4,5,10,20,40]`**(원작 틱레이트와 동일, 비율 1:2:2.5:5:10:20), `speedTable` 메타 추가, `GameModel.setSpeed(_:)`/`speedDetail`/`librarySpeedNames` 추가.

**⑤ 형사별 원작 데이터 테이블 3종 (seg62 0x19e8 / 0x1a20 / 0x1a4a, 각 7레코드)**
- `CStaff::Init(this, ownerDoc, idx)`(seg11:0x1160, 호출자 seg14:0x0c3e가 7명 루프)이 idx로 3표를 읽어 필드에 복사한다.
  - **0x19e8 (8B×7 = 4워드, 값 1~3)** → `[this+0x1552..0x1558]`: 이원일 (1,1,2,1) / 서광섭 (2,2,2,2) / 박영수 (2,1,1,1) / 양성용 (1,1,2,1) / 박선 (1,1,1,1) / 김정근 (1,1,2,1) / 안한모 (2,2,1,3). seg11:0x3049에서 4워드를 인자로 표시 문자열 포맷 호출 → 형사 정보 4항목 등급(1~3)으로 추정.
  - **0x1a20 (6B×7 = 3워드)** → `[this+0xc34..0xc39]`: (27500,0,0) (30000,0,0) (20000,0,0) (20000,0,−1) (27500,0,−1) (25000,0,−1) (22500,0,0). 첫 워드는 seg11:0x184b/0x1ab8/0x2d05에서 32비트 가산·비교되는 수치(체력/스태미나 계열 추정), 셋째 워드는 −1/0 플래그.
  - **0x1a4a (6B×7 = 3워드)** → `[this+0xc44]`, `[this+0xc3a]`, `[this+0xc3c]`: (5,120,160) (2,20,100) (3,200,200) (5,60,80) (3,120,20) (2,20,20) (1,250,80). 0xc3c는 seg11:0x7183에서 `rand()%256 < 값` 확률 임계값(160/256 등), 0xc3a는 0x3c1b에서 ÷10 후 개수 비교, 0xc44는 0x25fa에서 카운터 0xc42와 비교 후 플래그 설정.
- 포트는 형사 능력치(speed/stamina/insight)를 임의값으로 두고 있어 **게임 규칙에는 미적용**, 원본 수치는 `gamedata.json.origStaffTables`에 보존(추후 매핑 확정 시 반영).

**⑥ 기타 리소스**
- RT_BITMAP(0x8002) 8종: 160×15 4bpp(MFC 표준 툴바: 새문서/열기/저장/잘라내기/복사/붙이기/인쇄/정보/도움), 31×17 4bpp 5종(좌우 화살표 버튼 상태 5종), 12×10 1종(미니 '−'), 8×8 1종(체커). 게임 고유 아트가 아닌 MFC AppWizard 크롬.
- RT_CURSOR(0x8001) 27종(1bpp, 핫스팟 포함 256/384/512B), RT_GROUP_CURSOR(0x800c) 16종, RT_GROUP_ICON(0x800e) 1종→RT_ICON(0x8003) 32×32 16색 744B.
- **ACT 팔레트 16종 용도 판별**(RPD 내장 팔레트와 비교): `DET_02` = 지도 화면 팔레트(MP01~MP05·DLGSLCT와 255/256 일치), `OPENPAL2` = 타이틀(TITLE 253/256), `ENDING` = 엔딩(ENDBAL/ENDBG/ENDCONT 225/256), `OPENPAL0/1` = 타이틀 페이드 단계(흑→), `ENDMSG1..6` = 엔딩 메시지 점진 페이드, `DET_00/01/03` = 지도 팔레트 명도 변주(밝음/중간/어두움), `MPWHITE`=전백 플래시, `BLACK`=전흑. 포트는 RPD 내장 팔레트로 렌더하므로 미사용(전환 연출용).
- 오토데이터(seg62) 파일 경로·문자열: `.\DATA\%sINIT.DET`/`%sUSER.DET`(MP01~05), `%sMSKR/MSKT/MSKS/SAT.RPD`, `.\MAP\%s_RD/_TK/_TKL/_SU/_SUL/_SH/_SHL/_STA.AI`, `%sCNCT.TBL`, `%s.INF`, 사운드 파일 순서(MID 11·WAV 13), `굴림` 폰트, 상태 7종(`대기중/이동중/휴식중/탐문 수사중/아지트 수색중/취조중/구속중`), 방향 8종(`1시 방향`…`11시 방향`), `지역의 동쪽/서쪽/남쪽/북쪽`, `(압송중)/(자백)/(취조중)/(도주중)`, `형사의 이동목적지를 지정하여 주십시요.`, `경찰대의 검문장소를 지정하여주십시요.`, `이곳은 경찰서입니다. 검문이 필요없습니다.`, `괴도가 검문소를 격파하였습니다!`, `괴도Q: 추격하느라고 수고가 많았다. 그러나 나는 기구를 타고간다.....`, `CConnect[CNCT_MAX]`/`CRoute[ROUTE_MAX]`/`CMover[MOVER_MAX]`/`CThief[THIEF_MAX]`/`CStaff[STAFF_MAX]` 크기 로그.

**⑦ 포트 반영 (v3 후속 3)**
- 시나리오 제목 원작 메뉴 표기로 정정(`maps.json`): MP01 `D동의 공반전`(오타)→**`D동의 공방전`**, MP02 `Q, M촌에 나타나다`→**`Q, M촌에 나타나다.`**, MP03 `I섬의 도주극`→**`I 섬의 도주극`**, MP05 `대도시 S의 최대작전`→**`대도시 S의 최대 작전`**.
- `gamedata.json`: `speedMultipliers` 원작 틱레이트 `[2,4,5,10,20,40]`, `speedTable`, 상태 문자열 원작 표기(`탐문 수사중`, `아지트 수색중`), `about`에 원작 다이얼로그·버전 문자열(`DET MFC Application 1.0.010`), `credits`에 `Copyright (C) 1995 by FlipFlop` 추가, `origStaffTables` 신설.
- `FeatureMenuView` 전면 개편(원작 `기능(&F)` 트리 재현): **게임 속도(&G)** 6버튼(최저속…최고속, `^1`…`^6` 표기, `.keyboardShortcut(.control)`), **음악(&M)**·**효과음(&S)** ON/OFF, **수사판 표시(&C)·연결 번호 표시**, EPS(`^M`)·BMP 저장, **괴도 Q에 대하여(&A)...** → `AboutBoxView`(원작 32868 다이얼로그 + 버전 정보), 닫기.
- `GameView`: 하드웨어 키보드용 `speedShortcutOverlay`(Ctrl+1..6 → `model.setSpeed(0..5)`), 디버그 훅 `about` 추가(RootView/GameView/PhoneGameView 라우팅).
- 검증: iPad `screenshots_v2/ui5_ipad_feature`, `ui5_ipad_about`, `ui5_ipad_select`; iPhone `screenshots_iphone18_v2/ui5_feature`, `ui5_about`, `ui5_select`. 오디오 자가 점검 24/24 OK, 밸런스 시뮬 5시나리오×4판 정상 완료(제목 원작 표기 확인). Release 서명 빌드 성공 → **iPhone 11 Pro(00008030-001628201AD2802E) 설치·실행 성공**; iPad Pro 12.9(00008112-000964980E45401E)·iPhone 18 Pro Max(00008160-000E195A1140000A)는 현재 오프라인/잠금 상태로 설치 불가(기기 연결·잠금 해제 후 재설치 필요).


**⑧ 잔여 RE 확인 (추가 검증)**
- **가속기 나머지 명령의 정체**:
  - `0x8014`(Ctrl+Shift+L) → seg3:0x320e: autodata `0x2dc` `게임데이타(*.DET)|*.DET|`, `0x2f5` `*.DET`, `0x2fb` `DET`(기본 확장자)로 OPENFILENAME 구조체를 만들어 COMMDLG 래퍼(seg47)를 호출 → **게임 데이터 파일 열기 대화상자(*.DET)**.
  - `0x8015`(Ctrl+Shift+A) → seg3:0x36a2: 가드(`seg54:0x6fc`=[this+0x46], `seg54:0x712`=[this+0x44]) 확인 후 autodata `0x2c8..0x2d8`의 5개 시나리오 명령 포인터를 루프로 `seg3:0x3714`에 전달. 5개 시나리오(MP01~05)를 일괄 호출하는 **숨김 핸들러**(용도 미확정 — 개발/테스트용 추정).
  - `0x800b`(Ctrl+Shift+N) → seg4:0x3a2e 연결 번호 표시, `0x8010`(Ctrl+Q) → seg4:0x50f6 괴도 표시 바꿈. `0xe101/0xe122/0xe125/0xe123/0xe12b/0xe150/0xe151`은 MFC 표준(열기/복사/붙이기/잘라내기/실행취소/디버그).
- **MFC 메시지맵 엔트리 레이아웃 확정**(seg3·seg4): 10바이트 `{msg, cmd, sig(0x000a=COMMAND, 0x0023=UPDATE_UI), handlerOff, prev(=엔트리시작−2)}`. seg3 19개·seg4 44개 엔트리에서 명령 ID↔핸들러 오프셋 대조 완료.
- **미사용 문자열 235개의 정체**: MFC 프레임워크 문자열 **84개**(파일 대화상자 57344~57681, 상태바 키 59136~59142, 윈도우 메뉴 59392~59393·61184~61190, 문서/인쇄 오류 61440~61988 등) + 게임 문자열 **151개**:
  - `2` 앱/문서 제목("파노라마 탐정게임 괴도Q\n괴도Q\nDET DOCUMENT")
  - `1014, 1020~1048` 호칭/애칭 26개("이군","이형","미스터서","보스" 등)
  - `1114~1134` "보스" 응답 변형 20개(명령 수락/거부)
  - `1706~1711` 탐지 성공 대사 6변형, `1806~1811` 탐지 실종 대사 6변형
  - `5714~5769` 컨디션/피로 대사 56개(4등급×14변형)
  - `7140,7150,7240,7250,7260,7430,7440,7450,7460` 서장/보고 메시지 9개
  - `8360,8370` Q 신음("아..","후아..c")
  - `32768~32787` 메뉴 명령 설명문 16개(상태바 힌트)
  - `61204~61216` 시스템 메시지 12개(지도 선택, 동시 수사 재개 불가, 256컬러 경고, 메모리 부족, 수사번호 오류, 준비 완료, 충고 2종, "괴도 Q", CD-ROM 타이틀 입력 2종)
- **형사별 테이블 추가 해석**:
  - `ability3[2]`(0xc3c)는 seg11:0x718c~0x719b에서 `rand()%256 < 값` 형태로 비교(divisor 0x100) → **확률 가중치(0~255 스케일)**. 값 20~250 → 약 7.8%~97.7%.
  - `ability3[0]`(0xc44)는 seg11:0x25fa에서 7명 루프 카운터 `[0xc42]`와 비교해 임계 도달 시 `[0xc3e]=1, [0xc40]=−1` 설정 → **필요 인원/횟수 임계값(1~5)**.
  - `ability3[1]`(0xc3a)는 seg11:0x3c1b에서 `÷10 + 1` 산술 후 인덱스와 비교 → **10분 단위 개수/구간 값(20~250)**.
  - `timer3`(0xc34..0xc38)는 32비트 임계/오프셋 쌍으로 seg11:0x1800·0x1ab8에서 `clamp(값 + 오프셋, 0, 임계)` 형태로 사용(word0 20000~30000 = 임계, word1 0 = 오프셋, word2 0/−1 = 플래그). 단, 동일 오프셋 `0xc34`는 다른 생성자(seg11:0x1354, idx+8~14 대상)에서 0으로 초기화되므로 **클래스 레이아웃이 다른 두 계열**이 같은 오프셋을 공유함에 주의.
  - `attrs4`(0x1552..0x1558)는 seg11:0x2f70 루프에서 4워드를 그대로 `seg54:0x174a`에 인자로 전달(항목 등급 1~3, 의미 미확정).
- **결론**: RE로 확인 가능한 항목은 여기까지이며, 남은 것은 ① 형사 테이블의 게임 의미 확정(어느 값이 체력/예감/탐문확률인지)과 규칙 반영, ② 미사용 게임 문자열 151개의 배선(컨디션 4등급×14, 탐지 성공/실종 변형, "보스" 응답, 보고 메시지, 시스템 메시지), ③ 나머지 가속기(Ctrl+Shift+N/Q/0..6/A/L, Ctrl+N/L/S/M)의 포트 이식, ④ ACT 팔레트 페이드 연출, ⑤ 원작 다이얼로그 레이아웃 재현이다.

### 8.9 잔여 가속기 포트 이식 (v3 후속 4)
- **구현**: `Views/GameView.swift`의 `speedShortcutOverlay`를 `shortcutOverlay`로 확장(숨김 Button + `.keyboardShortcut`, 하드웨어 키보드용 — iPad/iPhone 공통, `PhoneGameRoot` 위에 적용).
  - `Ctrl+1..6` → `model.setSpeed(0..5)`(기존)
  - `Ctrl+Shift+0..6` → `model.shortcutSelectStaff(0..6)`(형사 7명 선택) + `KAN`
  - `Ctrl+Shift+N` → `model.showLinkNumbers.toggle()`(연결 번호 표시) + `KAN`
  - `Ctrl+Q` → `model.toggleQMarker()`(괴도 표시 바꿈) + `KAN`
  - `Ctrl+L`·`Ctrl+Shift+L` → `showSaveLoad = .load`(불러오기 패널, 원작 Ctrl+Shift+L의 `*.DET` 대화상자 대응)
  - `Ctrl+S` → `showSaveLoad = .save` / `Ctrl+M` → `ExportManager.writeEPS` 후 공유 시트(`shortcutShare`) / `Ctrl+N` → 타이틀 복귀(새로운 게임 시작)
- **모델**: `GameModel`에 `@Published var qFaceMarker`, `shortcutSelectStaff(_:)`, `toggleQMarker()` 추가.
- **괴도 표시 바꿈(Ctrl+Q, 원작 명령 32784)**: `MapCanvasView.drawQPin`에서 `qFaceMarker`가 켜지면 Q 핀 대신 **FACE80 괴도Q 얼굴 아이콘**(원형 클립 + 노란 링 + 포인터, 실종 시 "실종" 라벨)으로 표시. 기본은 기존 Q 핀.
- **터치 접근 경로**: `FeatureMenuView`에 "괴도 표시 바꿈(^Q) — 기본 핀/얼굴 아이콘" 버튼과 단축키 안내문 추가, iPhone `PhoneMenuPanel`에 "괴도 표시 핀/얼굴" 항목 추가.
- **디버그 훅**: `qface`(Q 얼굴 마커만), `keys`(형사 3번 선택 + 연결 번호 + Q 얼굴 마커 동시) — `RootView` 라우트에 `qface`·`keys` 추가.
- **검증**: iPad `screenshots_v2/ui6_ipad_keys.png`, `ui6_ipad_feature.png`; iPhone `screenshots_iphone18_v2/ui6_keys.png`(+jpg), `ui6_feature.png`, `ui6_menu.png` — 형사 3번(박영수) 선택·카드 표시, 연결 번호 라벨, Q 얼굴 마커(원형 클립·노란 링·포인터) 확인. 기능 메뉴에 단축키 안내문·괴도 표시 버튼 정상 표시, iPhone 메뉴 패널 "괴도 표시 핀" 항목 표시. Debug 빌드 `** BUILD SUCCEEDED **`.
- **실기기**: Release 서명 빌드 성공 → iPhone 11 Pro(00008030-001628201AD2802E) 설치·실행 성공. iPad Pro 12.9(00008112-000964980E45401E)·iPhone 18 Pro Max(00008160-000E195A1140000A)는 오프라인/잠금(`CoreDeviceError error 4016`)으로 재설치 보류.
- **미이식**: `Ctrl+Shift+A`(0x8015)는 5개 시나리오 명령을 일괄 호출하는 숨김 핸들러로, 포트에서 대응 동작이 없어 제외(원작 용도 미확정).

### 8.10 미사용 원작 게임 문자열 151개 배선 (v3 후속 5)
- **문자열 ID 교정**: `work/re/det_strings.json`(초기 파서)은 20개 블록에서 실제 문자열 테이블(`det_stringtable.json`, 0x8006)과 ID가 1씩 어긋나 있었다(7019→7020, 7049→7050, 7069→7070, 7079→7080, 7081→7082, 7129→7130, 7179→7180, 7209→7210, 7229→7230, 7309→7310, 7339→7340, 7369→7370, 7389→7390, 7419→7420, 8219→8220, 8249→8250, 8329→8330, 8349→8350). `gen_detlines.py`를 **det_stringtable 권위 소스**(누락분만 det_strings 보완)로 변경하고 블록 키를 실제 ID로 교정, Swift 호출부 13곳도 새 ID로 갱신. `detlines.json` = **114블록 / 1,041줄**(기존 95블록 / 873줄).
- **컨디션 블록 5700 구조 해석**: 70줄 = **7명 × 5등급 × 2변형(평면 배열)**, 인덱스 = `staff*10 + tier*2 + variant`. 14줄 단위 `tiered()`가 아님을 확인. `Dialogue.conditionLine(staff:stamina:)` 추가(같은 체력에서 변형 고정), iPad `StaffCardWindow`·iPhone `PhoneStaffCard`의 기분 문구를 원작 대사로 대체.
- **배선 내역**:
  - `1114`(보스 응답 20) + `1500`을 섞는 `Dialogue.ack()` → 이동·탐문·수색·취조 명령 접수 4곳.
  - `1706`·`1806`(탐지 성공/실종 각 6) 블록 확장 → `processDetector`/`jamDetector` 변형 12종.
  - `7450` Q 전화 머리말, `7150` 부하 연행 완료, `7140` 경찰서 복귀 이동 지시, `7250`·`7440` 열기구 도주(6600과 혼합), `7260` 출구 도주 패배, `7240` 미도착 보고(7210과 혼합, %5/%1 치환), `7460` 체포 + `8360`/`8370` Q 신음(검거 이벤트).
  - `61209` 빈 슬롯·`61205` 다른 수사 파일·`61211` 로드 완료, `61213` 게임오버 충고, `61204`/`61206` 지도 선택 제목, `61214` 타이틀 "괴도 Q", `2` About 앱 제목.
  - 명령 설명 `32768`(새로운 게임 시작 버튼), `32769`/`32770`(로드/세이브 제목), `32785`(수사판 제목), `32772`·`32773~32778`·`32779`·`32781`·`32784`·`32786`·`32787`(기능 메뉴 하단 "원작 명령 설명" 힌트 바 — 누른 항목에 따라 갱신).
  - 호칭/애칭 `1014~1048`(30개), `7430`, `61207`·`61208`·`61212`·`61215`·`61216` → 기능 메뉴 **"원작 문자열 보관함"**(`OriginalStringsView`, 스크롤 목록)에 원문·ID와 함께 수록. `61207`(256컬러 경고)·`61208`(메모리 부족)·`61215/61216`(CD-ROM 타이틀)·`7430`(Q에게 잡힌 형사)은 iOS/포트에 대응 상황이 없어 게임 로직에는 연결하지 않았다.
- **결과**: 문자열 테이블 1,120개 중 미사용 = **84개(MFC 프레임워크 전용, 이식 대상 아님)** → **게임 문자열 미배선 0개**.
- **검증**: 디버그 훅 `strings` 추가(`RootView` 라우트·`GameView`·`PhoneGameView`·`FeatureMenuView`). 스크린샷 `screenshots_v2/ui7_ipad_{strings,feature,card,select}.png`, `screenshots_iphone18_v2/ui7_{strings,feature,card}.png` — 문자열 보관함 61204~61216 표시, 기능 메뉴 힌트 바 "새로운 게임 시작"·"원작 문자열 보관함" 버튼, 직원 카드 "아무 문제 없습니다."(5700 블록), 지도 선택 제목 "지도 선택 — 파노라마 탐정게임 괴도Q" 확인. BalanceSim 5개 시나리오×2판 정상 완료. Debug/Release `** BUILD SUCCEEDED **`. Release → iPhone 11 Pro(00008030-001628201AD2802E) 설치·실행 성공, iPad Pro 12.9·iPhone 18 Pro Max는 오프라인/잠금(`CoreDeviceError error 4016`)으로 재설치 보류.

### 8.11 RE 잔여 항목 마무리 — 형사 테이블 규칙 반영 · Ctrl+Shift+A · ACT 페이드 · 원작 다이얼로그 (v3 후속 6)
- **① 형사 테이블(`origStaffTables`) 의미 확정 및 규칙 반영**
  - **attrs4(`0x19e8`, 4워드) = 간선 클래스별 경로 비용**: `seg13:0xc10`(형사 다이아로그/경로 생성)은 간선 클래스에 따라 호출자가 넘긴 4값 중 하나를 고른다 — `0x404`→`[bp+0xe]`(attr0), `0x408`→`[bp+0x10]`(attr1), `0x301`→`[bp+0x12]`(attr2), `0x402`→`[bp+0x14]`(attr3). 지도 `MPxxINIT.DET`의 100B 링크 레코드(`+0x00` 클래스, `+0x06` 링크번호, `+0x08/+0x0A` 시작/도착 노드)를 5개 지도 전수 대조해 **2,218개 링크가 전부 `0x301`(도로)/`0x402`(다리)/`0x404`(전철)/`0x408`(배)** 중 하나이며 노드 링크쌍 `[이웃, 링크번호]`와 1:1 일치함을 확인 → `work/re/gen_staffrules.py`가 `maps.json`에 `linkClasses`(링크번호→클래스)를 생성.
    - 값: 이원일 `[1,1,2,1]`, 서광섭 `[2,2,2,2]`, 박영수 `[2,1,1,1]`, 양성용 `[1,1,2,1]`, 박선 `[1,1,1,1]`, 김정근 `[1,1,2,1]`, 안한모 `[2,2,1,3]` = `[전철, 배, 도로, 다리]`.
    - 포트: `GameData.swift` `LinkClass`(road 0x301/bridge 0x402/subway 0x404/ferry 0x408)·`StaffDef.cost(forLinkClass:)`, `GameModel.edgeWeight`/`staffTravelFactor`(원작 평균 비용 1.5 = 배율 1.0 → 비용 1→0.667, 2→1.333, 3→2.0)·`linkClass(_:_:)`·`linkClassName`. `route(from:to:staff:)`·`shortestPath(from:to:staff:)`가 형사별 가중치로 탐색하고, `transitKind`는 DET 링크 클래스(전철 0x404→1, 배 0x408→2, 도로/다리→0)를 우선 사용한다. 카드에 `이동 코스트 도로·다리·전철·배` 표시(`staffCostLine`).
  - **timer3(`0x1a20`, 3워드) = [대기 게이지 상한 ms, 0, 예비(0/−1)]**: `seg11:0x17fc`가 `[0xc36] += delta` 후 `0..[0xc34]`로 클램프(값 20000~30000).
  - **ability3(`0x1a4a`, 3워드) = [하품 임계 횟수, 발화 표시시간 ms, 말걸기 확률/256]**: `[0xc44]`는 `seg11:0x25fa`에서 카운터 `[0xc42]`와 비교(1~5), `[0xc3a]`는 `seg11:0x3c1b` `÷10+1` 산술(20~250), `[0xc3c]`는 `seg11:0x718c` `rand()%256 < 값` 확률(20~250 → 7.8~97.7%).
    - 포트: `GameModel.processStaffRemarks()` — 게임 시간 30분마다 대기 중(`status == 0`) 형사별 `rand()%256 < remarkRate`면 원작 5700 컨디션 대사를, 연속 `yawnCount`회 무발언이면 하품(`"Z zzzzz"`, autodata `0x1aa0`)을 `@Published var staffRemark`로 띄운다. 표시 시간은 `speechMs`(ms)를 게임 분으로 환산(최소 10분). iPad `StaffCardWindow`·iPhone `PhoneStaffCard`가 `remarkText(i)`를 우선 표시.
- **② `Ctrl+Shift+A`(0x8015) 숨김 핸들러 확정·이식**
  - `seg3:0x36a2`: 가드(`seg54:0x6fc`/`0x712`) 확인 후 autodata `0x2c8..0x2d8`의 **5개 far 포인터(reloc seg62) = "MP01".."MP05" 문자열**을 차례로 넘기며 `seg3:0x3714(this, 이름)`를 5회 호출하고, 루프 후 `seg3:0x2376(this)`(개시)를 1회 호출.
  - `seg3:0x3714`: `0x13c2`(이전 데이터 해제: `seg54:0xa84` 후 `[this+0x4c..0x4e]=0`) → `0x1308`(검증, 실패 시 중단) → `seg14:0x7c` → `seg6:0x9f2` → `seg3:0x22b2`(키 생성: `".\DATA\%sINIT.DET"`/`"%sUSER.DET"`) → `seg6:0x1894`. 즉 **5개 시나리오 데이터를 차례로 로드한 뒤 마지막(MP05)으로 게임 개시**하는 개발/테스트용 숨김 단축키.
  - 포트: `GameModel.runHiddenAllScenarios()`(5개 시나리오 노드/경찰서/박물관/아지트 검증 로그 `[HIDDEN]`) + `RootView.onHiddenAllScenarios` → 시나리오 4(MP05 `대도시 S의 최대 작전`)로 개시. `GameView.shortcutOverlay`에 `Ctrl+Shift+A` 버튼, 디버그 훅 `hidden`.
- **③ ACT 팔레트 페이드·명도 연출**
  - `work/re/gen_palettes.py` → `Resources/Data/palette_fades.json`: 17개 ACT(768B)의 휘도에서 단계별 "어두움(1−휘도/최종)" 산출.
    - 타이틀 `OPENPAL0→1→2` = `[0.503, 0.034, 0.0]` (근거: `seg40:0x5e1..0x662`가 `[0x6020]/[0x6038]/[0x6050]` far 포인터(OPENPAL0/1/2)를 `seg12:0x184` 768B 팔레트 로더로 `this+0x38/+0x43c/+0x840`에 순서대로 로드).
    - 엔딩 `ENDMSG1..6` = `[0.211, 0.169, 0.126, 0.084, 0.042, 0.0]` (채널당 +8씩 6단계; `ENDING.ACT`는 `seg39:0x2b2`에서 로드).
    - 지도 `DET_00..03` = 명도 변주 `DET_03`만 기준 대비 0.124 어두움(모달 열림 시 적용). `MPWHITE` 전백 플래시, `BLACK` 전흑.
  - 포트: `GameData.swift` `PaletteFade`(JSON 로드) + `ModernTheme.swift` `DarknessOverlay`/`FlashOverlay`. 적용: `TitleView` 3단계 페이드 인, `GameView` 모달(이벤트·기능 메뉴·저장/불러오기·정보·검문소 선택·자료실) 열림 시 지도 디밍, `EndingView` MPWHITE 플래시→ENDMSG 6단계 페이드, `GameOverView` BLACK 페이드 인.
- **④ 원작 다이얼로그 레이아웃(0x8005)**
  - `work/re/gen_dialogs.py` → `Resources/Data/orig_dialogs.json`: 게임 고유 4종 — `32868` 괴도Q에 대하여(217×55 DLU, 아이콘+2줄+OK), `32869` 지도 최대크기 선택(257×98, 슈퍼 VGA/VGA 버튼), `32923` 파노라마 탐정게임 괴도Q(196×40, 14pt), `33078` 지도의 선택(116×136, 시나리오 버튼 5 + 취소 + 주의문).
  - 포트: `Views/ModernExtras.swift` `OriginalDialogView`(DLU×2px, Win95 타이틀 바·회색 패널·버튼/스태틱) + `OriginalDialogsView`(4종 탭 열람). 기능 메뉴 **"원작 다이얼로그"** 버튼, 디버그 훅 `dialogs`(+`KAITOQ_DIALOG=<id>`로 선택).
- **검증**: 시뮬레이터 Debug `BUILD SUCCEEDED`; `BalanceSim` 5개 시나리오×2판 **10/10 승리**(리포트 작성 시점의 헤드리스 시뮬레이션 기준); 스크린샷 `screenshots_v2/ui8_{title_early,title_final,dim,victory_early,victory_late,dead,dlg_32868,dlg_32869,dlg_33078}.png` — 기능 메뉴 열림 시 지도 디밍, 원작 다이얼로그 33078(지도의 선택)·32868(괴도Q에 대하여) 레이아웃 확인. `hidden` 훅 콘솔 로그: `[HIDDEN] load MP01..MP05 … OK` → `[HIDDEN] start MP05 대도시 S의 최대 작전 allLoaded=true`.
- **문서**: 본 절 및 `LIMITATIONS.md` 6차 갱신.

### 8.12 남은 한계 마무리 — 원작 피로 게이지(timer3 소비) · MFC 크롬/문자열 · DLG*.RPD 픽셀 위젯 · iPhone 딤/GameOver 페이드 (v3 후속 7)
- **① 원작 형사 피로 게이지(timer3) 규칙 전면 이식** (`Models/Dialogue.swift`, `Models/GameModel.swift`)
  - **게이지 갱신(`seg11:0x17fc`)**: `f(this, delta)` — `gauge[0xc36] = clamp(gauge + delta, 0, timer3[0])`. 호출자별 delta: `0x1e87` 상태([0x90e..0x910]≠0) **+145ms**, `0x1e9a` 기본 **+48ms**, `0x6cc4` **−580ms**, `0x6cd7` **−1450ms**, `0x2d1e` `max−1000−gauge`(즉시 상한 근처로 점프).
  - **레벨/등급(`seg54:0x1a86·0x2ae8·0x1636`)**: `R = floor(gauge·1024 / floor(max·1024/255))`(0..255) → `level = floor(R·1024/26214)`(0..9), `tier = floor(R·1024/52428)`(0..4). `level/2`가 tier와 일치하는 정수 설계.
  - **컨디션 대사(`seg18:0x1313`)**: `5700 + 10×형사 + 2×tier + rand()%2` — 기존 포트는 체력(stamina)으로 tier를 정했으나 원작은 게이지 기반임을 확인해 `Dialogue.fatigueConditionLine`으로 교체(게이지 미초기화 시에만 체력 폴백).
  - **임계 진입 호소(`seg11:0x17fc`)**: `after/2 == 2 && before/2 < 2` → `2000+2i+r`("아, 피곤하다." 등), `after == 7 && before < 7` → `2100+2i+r`("보스, 조금 쉬면 안될.."), `after == 9 && before < 9` → `2200+2i+r`("보스, 명령을 수행 할수 없습니다…") — 각 7명×2변형 14줄 블록.
  - **하품(`seg11:0x25ea~0x2681`)**: `level ≥ 7 && idleCount[0xc42] ≥ ability3[0](yawnCount)` → 음성/표시 버퍼에 `"Z zzzzz"`(`ds:0x1aa0`), 상태 플래그 `[0xc3e]=1·[0xc40]=−1`. `level < 5`가 되면 `0x6d11`에서 해제. → 포트: `staffYawned` 상태(에피소드당 1회 하품, level<5 해제).
  - **잡담(`seg11:0x2686~0x26f4`)**: `level ≤ 2 && idleCount ≥ 4`일 때 틱마다 `rand()%128 == 0` 확률로 `1200+2i+r`("보스, 명령을하십시요." 등) — 기존 `remarkRate/256`·30분 버킷 근사는 폐기.
  - **대기 판정(`seg11:0x9620`)**: 상태 코드 0(유휴)일 때만 `idleCount++`, 아니면 0으로 리셋.
  - **포트 적용**: 1틱=1초이므로 원작 업데이트 10Hz 가정으로 delta×10(`+480 / +1450 / −5800 / −14500` ms/틱). 상태 매핑: 대기 0→+480, 작업 3·4·5·7→+1450, 이동 1·연행 6→−5800, 휴식 2→−14500. 같은 틱 다수 후보는 우선순위(임계 호소 > 하품 > 잡담)로 1개 선택. `staffFatigue/staffIdleTicks/staffYawned`는 저장 스냅샷에 미포함(로드 시 0/미하품).
  - **디버그 훅 `fatigue`**: 대기 70틱 진행 로그 — `[FATIGUE] t=1 gauge=480 level=0 tier=0 line="아무 문제 없습니다." … t=24 level=4 tier=2 remark=[0] 아, 피곤하다. … t=41 level=7 remark=[0] 보스, 조금 쉬면 안될.. … t=52 level=9 remark=[0] 보스, 누굴 죽일려고…` 실측.
- **② MFC 프레임워크 크롬 추출·반영** (`work/re/gen_chrome.py`)
  - RT_BITMAP(0x8002) 8종: 툴바 스트립 `8002`(160×15), 체커 `809c`(8×8), 좌우 버튼 `f90d..f911`(31×17 ×5상태), `f912`(12×10) → `MFCBMP_*.png`(×3 최근접).
  - RT_CURSOR(0x8001) 27종(32×32/16×16 1bpp + AND 마스크, hotspot 파싱): `MFCCUR_8002..801c.png` — 화살표·손·"OK"·"대기" 등 원작 커서. RT_ICON(0x8003) 1종: `MFCICON_8001.png`(Q 아이콘 32×32 4bpp). RT_GROUP_CURSOR(0x800c 16개)/GROUP_ICON(0x800e)로 그룹→ID 매핑 검증.
  - 자료실(`OriginalAssetsView`)에 **"MFC 크롬 — DET.EXE NE 리소스 (툴바 비트맵 8 · 커서 27 · 아이콘 1)"** 그룹 추가 → 원본 그래픽 **176종**(RPD 140 + MFC 크롬 36). 디버그 훅 `gallery` + `KAITOQ_GALLERY=chrome`으로 해당 그룹으로 스크롤.
- **③ MFC 프레임워크 문자열 84개 보관** (`work/re/gen_mfcstrings.py` → `Resources/Data/mfc_strings.json`)
  - 판정: `det_stringtable.json` 1,120개 중 `detlines.json`(게임 문자열 114블록) 미등장 84개 = 전부 MFC 툴바/상태바/파일 대화상자/문서 템플릿 문자열(예: 57600 "신규 파일 작성", 61696 "무효된 파일명 입니다.", 61984 "OK").
  - `OriginalStringsView`에 **"MFC 프레임워크 문자열 (84개)"** 접기/펼치기 섹션 추가(`KAITOQ_MFC=1`로 자동 펼침·스크롤).
- **④ DLG*.RPD 원본 픽셀 UI를 위젯으로 재사용** (`Views/ModernExtras.swift`)
  - `PixelHotspot`/`PixelDialogSpec`/`PixelDialogs`(9종: DLGSLCT·DLGIMARK·DLGTAKU·DLGWORD·DLGCOMBG·DLGPOLCM·DLGPOLMK·DLGQMK·DLGABOUT, 비트맵 크기·터치 영역 34개) + `OriginalPixelDialogView`(RPD 비트맵 정수배 최근접 확대 + 투명 버튼 히트영역, 선택 시 앰버 하이라이트).
  - `OriginalDialogsView`에 **"템플릿 (DLU 4종) / 원작 픽셀 RPD (9종)"** 모드 탭 추가. `KAITOQ_DIALOG=<RPD명>`(예: `DLGSLCT`)으로 픽셀 모드 직접 선택.
- **⑤ iPhone 지도 딤·GameOver 페이드 검증**
  - `PhoneGameRoot`에 `DarknessOverlay(darkness: overlayOpen ? PaletteFade.mapDim : 0)` 추가(패널·메뉴·이벤트 열림 시 DET_03 명도).
  - `GameOverView` 페이드 검증용 `KAITOQ_FADEHOLD` 환경변수 추가 — `screenshots_v2/ui9_gameover_early.png`(전흑, BLACK.ACT) / `ui9_gameover_late.png`(GAMEOVER 일러스트·패배 문구·버튼).
- **검증**: 시뮬레이터 Debug `BUILD SUCCEEDED`; `BalanceSim` 5개 시나리오×2판 **10/10 승리**(MP01 60~170분, MP02 40분, MP03~05 80분 — 피로 규칙 변경 후에도 동일); `[FATIGUE]` 로그 49줄 실측.
  - iPad(`screenshots_v2/`): `ui9_dlg_pixel_DLGSLCT.png`, `ui9_dlg_pixel_DLGIMARK.png`, `ui9_strings_mfc.png`, `ui9_gallery_chrome.png`, `ui9_gameover_early.png`, `ui9_gameover_late.png`.
  - iPhone 18 Pro(`screenshots_iphone18_v2/`): `ui9_ip_dlg_pixel_DLGSLCT.png`, `ui9_ip_strings_mfc.png`, `ui9_ip_gallery_chrome.png`, `ui9_ip_menu_dim.png`.
  - Release 실기기 빌드 성공 → iPhone 11 Pro(00008030-001628201AD2802E) 설치·실행 확인(MFC 크롬 PNG 36종·`mfc_strings.json` 번들 포함). iPad Pro·iPhone 18 Pro Max는 여전히 오프라인(unavailable).
- **문서**: 본 절 및 `LIMITATIONS.md` 7차 갱신.

### 8.13 리엔지니어링 마무리 — 원작 명령 거부/승낙 규칙(seg18:0x168e) 확정·이식 (v3 후속 8)
- **① 원작 규칙 확정** (`seg18:0x168e`, CStaff 가상 메서드)
  - `tier = seg54:0x1636(staff)`(피로 게이지 0..4 등급)을 먼저 계산하고, `tier < 4`이면 **승낙 블록 1500**(14줄: "알겠습니다."·"네, 보스." 등), `tier ≥ 4`이면 **거부 블록 1250**(14줄: "보스 너무 힘들어서 이일은 할수 없습니다."·"피로가 쌓여할수 없습니다." 등)을 고른다.
  - 두 블록 모두 인덱스는 `base + 2×형사 + rand()%2`(형사 1명당 전용 2줄). 대사 출력은 `seg11:0x7476`(표시 큐 enqueue) → `seg21:0x10fc`(발화) → 자기 가상 메서드 `es:[bx+0x34]` 호출 순서.
  - **1114 블록은 승낙 대사가 아니다**: 1114~1134 구간은 "할수없습니다" 거부·"안녕하세요.보스" 인사·"해야합니까?" 되묻기가 섞인 혼합 블록(21줄)으로, 기존 포트 `Dialogue.ack()`이 이를 승낙 대사에 섞어 쓰던 것을 폐기했다.
  - 문자열 블록 1500·1250의 다른 참조(seg18:0x1635·0x179d·0x1916)는 모두 같은 함수의 분기 경로(`add ax, 0x4e2`=1250 / `add ax, 0x5dc`=1500)이며, 거부 대사 블록은 1250이 유일하다.
- **② 포트 적용** (`Models/Dialogue.swift`, `Models/GameModel.swift`)
  - `Dialogue.staffPair(base:staff:)` = `arr[2×형사 + rand%2]`(원작 인덱싱), `Dialogue.ack(staff:)` = 1500 블록 staffPair, `Dialogue.refusalLine(staff:)` = 1250 블록 staffPair. 1114 혼합 제거.
  - 명령 게이트 5곳(이동·아지트 수색·검문소 요청/설치 = `minStaminaToAct`, 탐문 = `minStaminaToInvestigate`)에 원작 거부 조건 `fatigueTier(i) < 4`를 추가. 즉 게이지 등급 4(≈상한의 80% 이상)이면 체력과 무관하게 원작 거부 대사(1250, 형사별 2줄)가 뜬다.
  - 명령 승낙 시 대사 4곳(`commandMove`·`commandInvestigate`·`commandSearchHideout`·`commandInterrogate`)은 `Dialogue.ack(staff: i)`(1500 블록 형사별 2줄)로 교체.
  - 디버그 훅 `refuse`: `debugShowRefusal()` — 0번 형사 게이지를 상한으로 채우고 탐문 명령 → 거부 대사 창 표시(`[REFUSE] staff=이원일 gauge=27500 tier=4 stamina=100`, `event=true`).
- **검증**
  - 시뮬레이터 Debug `BUILD SUCCEEDED`; `BalanceSim` 5개 시나리오×2판 **10/10 승리**(등급≥4 거부 게이트 적용 후: MP01 60·170분, MP02 40·40분, MP03 80·80분, MP04 80·80분, MP05 80·180분 — 거부로 일부 판이 길어지지만 5.2일 제한 내 100% 승리 유지).
  - `[FATIGUE]` 로그 24줄 실측(레벨 0→9, 등급 0→4, 임계 호소·하품·잡담 정상).
  - 거부 대사 창 스크린샷: iPad `screenshots_v2/ui10_refuse.png`, iPhone 18 Pro `screenshots_iphone18_v2/ui10_ip_refuse.png` — 이원일(0번) 얼굴 + "..불가능 합니다. 보스. 피로가 쌓여할수 없습니다."(1250 블록 인덱스 1 = `2×0+1`) 확인.
  - Release 실기기 빌드 성공 → iPhone 11 Pro(00008030-001628201AD2802E) 재설치·실행 확인.
- **남은 포트 설계값(원작 대응 수치 없음 — 확정)**: 원작 형사 테이블은 `attrs4`(경로 비용)·`timer3`(게이지 상한)·`ability3`(하품/발화/말걸기) 3종뿐이며 체력 0~100·예감 1~5 필드는 존재하지 않는다. 따라서 `drainRate`(이동 체력 소모), `restRecoverPerMinute`(휴식 회복), `insight`(체포·검문 확률 보정), `minStaminaToAct/Investigate`(체력 게이트)는 포트 설계값으로 남으며, 원작의 실제 자원은 피로 게이지(level 0~9·tier 0~4)이고 거부 판정·컨디션 대사·자율 발언·하품은 전부 이 게이지로 동작한다. 이 구분을 `LIMITATIONS.md` 8차에 명시했다.
- **문서**: 본 절 및 `LIMITATIONS.md` 8차 갱신.

### 8.14 한계 끝까지 파기 — ability3 확률 규칙 교정·이식 · 원작 EXE 아이콘 실제 적용 · 실기기 3대·자동 플레이 100판 (v3 후속 9)
- **① `ability3` 의미 교정 + 원작 확률 규칙 이식** (`Models/GameData.swift`, `Models/GameModel.swift`, `Resources/Data/gamedata.json`, `work/re/gen_staffrules.py`)
  - **난수 함수**: `seg53:0x3a5c` — `rand()%32768` 반환, 시드 `ds:[0x6f92/0x6f94]`. 호출자 117곳(seg11 80, seg6 14, seg18 14, seg30 3, seg38 2, seg5/7/28/41 각 1).
  - **`ability3[1]`(0xc3a) = 탐문 정보 입수 확률 /256** (기존 "발화 표시시간 ms" 해석은 폐기): 판독은 `seg11:0x348f`·`0x3c1b`, 굴림은 탐문 루틴 `seg11:0x3406` 안 `0x35da`의 `rand()%256 < 0xc3a`. 시각 보정: `game+0x2a+2`(시(hour), getter `seg54:0x2ce6` = `game+0x2a`)가 `≥7 && <0x16(22)`이면 임계를 `>>1`(`0x34c7` idiv 2)로 절반. 성공 시 블록 **3100**(+0xc1c) 제보, 실패 시 **3300**(+0xce4) "유력한 정보 없음", **3200**(+0xc80)은 항상 1차 힌트 발화.
  - **`ability3[2]`(0xc3c) = 취조 자백 확률 /256** (기존 "말걸기 확률" 해석은 폐기): 판독 `seg11:0x7183`, 굴림 `0x718c` `rand()%256 < 0xc3c`. 카운터 `[0xc46]/[0xc48]`이 틱마다 증가해 **3틱 이상**이면 굴림. 성공 → 블록 **4000**(+0xfa0, 변형 분기 `[this+0x14+2]` 64비트 > 0x200) → 아지트 공개, 실패 → 블록 **4100**(+0x1004, "자백하지 않습니다") 후 부하 유지(재시도 가능). 아지트가 이미 발견된 상태면 **4200**.
  - **`ability3[0]`(0xc44) = 하품 임계 횟수**는 기존 해석 유지(`seg11:0x25fa`).
  - **포트 적용**: `StaffDef` 필드를 `speechMs→tipRate`, `remarkRate→confessRate`로 개명(`yawnCount/tipRate/confessRate`), `gamedata.json` 값(이원일 120/160, 서광섭 20/100, 박영수 200/200, 양성용 60/80, 박선 120/20, 김정근 20/20, 안한모 250/80)과 `origStaffTables.note`·`semantics.ability3` 갱신. `processStaffRemarks()` 대사 유지 시간은 20분 고정(포트 설계값).
    - `resolveInvestigate`: 4) 탐문 결과에서 `roll < 0.32 + insight×0.055`(포트 설계값)이면 3200, 아니면 `tipChance = tipRate/256 × (시각 7~21시 ? 0.5 : 1.0)`만큼 3100(제보)·3300(무정보)로 분기.
    - `resolveInterrogate`: 아지트 발견 시 4200, 아니면 `Int.random(in: 0..<256) < confessRate` → 4000 자백·`hideoutFound=true`, 실패 시 4100 후 부하 유지(재시도 허용).
- **② MFC 크롬의 실제 적용 — 원작 DET.EXE 아이콘을 iOS 대체 앱 아이콘으로**
  - MFC 크롬 36종을 실물 확인한 결과: 툴바 `MFCBMP_8002`(160×15)는 신규/열기/저장/잘라내기/복사/붙이기/인쇄/인쇄 미리보기/도움말·화살표·그리드 = **표준 MFC 툴바 버튼**이고 커서 27종도 Win95 표준 커서라 게임 기능이 없다. 반면 **`MFCICON_8001`(32×32 4bpp)은 게임 고유 아이콘**(검은 실루엣 + 노란 "Q" + 모자 챙, 색 검정/노랑/회색/짙은노랑)이므로 이것을 실제로 적용했다.
  - `Assets.xcassets/AppIconRetro.appiconset/AppIconRetro-1024.png`: 32×32을 최근접 확대 → Win95 청록(0,128,128) 배경 합성 → 32× 최근접 1024×1024 RGB. `project.yml`에 `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES: AppIconRetro` 추가(기본 `AppIcon` 박스아트는 유지). 빌드 산출물 검증: `Info.plist` `CFBundleIcons.CFBundleAlternateIcons.AppIconRetro.CFBundleIconName = AppIconRetro`(및 `~ipad`), `Assets.car`에 `AppIconRetro`(phone/pad 1024) 포함.
  - `AppIconSwitcher`(`Views/ModernExtras.swift`): `setAlternateIconName` + `supportsAlternateIcons` 가드 + `UserDefaults kaitoq_retro_icon`. 완료 핸들러에서 `alternateIconName`을 재확인해 시스템 알림 취소(3072)에도 실제 상태를 기록. 기능 메뉴 버튼 **"홈 화면 아이콘 — 원작 EXE Q / 원작 박스아트"** + 디버그 훅 `KAITOQ_ICON=retro|box`(앱이 active가 된 뒤 1.5초 후 호출 — `onAppear` 즉시 호출은 시뮬레이터에서 3072 "cancelled").
  - **검증**(iPhone 18 Pro 시뮬레이터): 시스템 알림 "괴도Q' 아이콘을 변경했습니다." + 변경 아이콘 썸네일(틸 바탕 검은 실루엣·노란 Q) → `screenshots_iphone18_v2/ui11_ip_icon_alert.png`; 홈 화면 **괴도Q 아이콘 교체 확인** → `screenshots_iphone18_v2/ui11_ip_home_retro.png`; 시스템 로그 `launchservices:icons Setting preferredIconName to AppIconRetro` → SpringBoard `LaunchServices observer: IconChange` → `IconChangeAlert`; 앱 로그 `[ICON] request alternate icon -> AppIconRetro current=primary state=0`. iPad 기능 메뉴 버튼 확인 → `screenshots_v2/ui11_feature_icon_retro.png`.
- **③ 자동 플레이 경험적 대량 검증 (교정 규칙 반영 후)**
  - 50판(시나리오별 10판): **50/50 승리(100%)** — MP01 1.4h(아지트 발견 2), MP02 0.7h, MP03 2.1h, MP04 2.5h, MP05 1.8h(아지트 발견 1). 로그 `port/logs/balance_sim_post_ability3.txt`.
  - 100판(시나리오별 20판): **100/100 승리(100%)** — MP01 1.4h, MP02 0.8h, MP03 2.2h, MP04 3.3h, MP05 2.8h. 로그 `port/logs/balance_sim_100games.txt`.
  - 교정 전 기준선(50판 50/50, MP01 1.7h·MP02 0.7h·MP03 2.0h·MP04 2.5h·MP05 1.8h)과 비교해 승률 변화 없음 — 탐문 확률·취조 확률을 원작 /256 값으로 바꿔도 5.2일 제한 내 완주 유지.
- **④ 실기기 3대 (Release 재빌드·재설치)**
  - `** BUILD SUCCEEDED **`(iphoneos Release) → iPhone 18 Pro Max(00008160-000E195A1140000A)·iPhone 11 Pro(00008030-001628201AD2802E)·iPad Pro 12.9 6세대(00008112-000964980E45401E) 모두 `App installed`.
  - 실행: iPhone 18 Pro Max `Launched application with com.kaitoq.ios bundle identifier.`, iPhone 11 Pro 동일 성공. **iPad Pro는 설치 성공·실행은 기기 잠금("The request was denied by service delegate (SBMainWorkspace) for reason: Locked")으로 보류** — 기기 잠금 해제 후 `xcrun devicectl device process launch --device 00008112-000964980E45401E com.kaitoq.ios` 1회로 확인 가능.
- **남은 한계**: 체포 확률(`arrestBaseChance`)·체력 소모(`drainRate`)·예감(`insight`)은 여전히 포트 설계값이다(원작 형사 테이블에 대응 필드 없음). `seg11:0x8158`의 랜덤 이벤트(`rand()%32000 < 0x14d5(5333)` 또는 `< 0x1f40(8000)`, `rand()%7` 형사 선택, 6500 블록 계열 호출)는 확인했으나 체포 확률 공식과의 연결은 미복원.
- **문서**: 본 절 및 `LIMITATIONS.md` 9차 갱신.

### 8.15 남은 항목 진행 — 원작 형사 불화 이벤트(seg11:0x8158) 해독·이식 · 실기기 아이콘 요청 · 자동 플레이 재검증 (v3 후속 10)
- **① `seg11:0x8158` = 형사끼리 불화(말다툼) 자율 이벤트 — 해독 및 이식** (`Models/GameModel.swift`)
  - 가드: `seg54:0x572(this)→seg54:0x2cb4 != 0` 또는 `seg13:0x2c6c <= 0`이면 반환.
  - 확률: `game+0xc4c`(노드 레코드 far 포인터, 0x0cb2 `imul ax,[bp-4],0xc0` 후 0x0cc2에 저장)가 설정돼 있으면 임계 `0x14d5`(5333/32000 = **16.67%**), 아니면 `0x1f40`(8000/32000 = **25%**). `rand()%32000 < 임계`일 때만 진행.
  - 대상 선택: `rand()%7`로 형사 k를 뽑고, k가 선택된 형사 `[0xc32]`(→ 포트 `selectedStaff`)이거나 같은 객체(`[0x906..908]` 32비트 값)이면 1씩 증가시키며 다른 형사를 찾는다(0x81d3 루프).
  - 대사: `0x8346`은 블록 **5000 + 2×[0xc32] + rand%2**(7명×2변형, `%3` = 지목된 동료)을 `seg11:0x7476`→`seg21:0x10fc`로 발화. 이어서 `rand()%2` → 0이면 **5100 + 2×[0xc32] + rand%2**("그럴리가 없습니다."·"이것은 사실입니다!" 계열), 1이면 **5200 + 2×[0xc32] + rand%2**("내말은 말이야 %3…" 계열). `0x83c2`는 **5300 + 2×[0xc32] + rand%2**("보스, 이번에 %3과 같이 갈수 없습니다." 계열)을 쓰지만 0x8158에서는 호출되지 않는다(lcall 호출자 0 — 가상 메서드로만 존재).
  - 포트: `processStaffBanter()` — `processStaffRemarks()` 끝에서 호출, `staffRemark == nil`일 때만 **30분 버킷마다 1회** 굴림(원작 호출 주기는 가상 메서드 호출처 미복원 → 포트 설계). 확률은 원작 상수 `0x14d5/32000`(포트는 [Q] 노드가 항상 존재), 선택 형사 제외, `Dialogue.staffPair(5000/5100/5200, staff: selectedStaff, ["3": staffName(k)])`, 결과는 기존 자율 발언 슬롯(20분 유지)에 표시. 이로써 5000·5100·5200 블록(각 14줄)이 게임 플레이에 배선됐다(5300은 호출처 미발견으로 보존만).
  - 검증: 디버그 훅 `banter`(30분 버킷 60회 굴림) — **9/60 적중(기대 10.0 @16.67%)**, 실측 로그 예: `[BANTER] t=90 staff=0(이원일) "저 박영수을 주의깊게 관찰해 볼 필요가 있습니다. 보스. 박영수은 이상한 말도 잘하는군!"`, `[BANTER] t=240 staff=0(이원일) "보스, 양성용의 언동이  수상 합니다, 혹시... 그럴리가 없습니다."`.
  - 자동 플레이 재검증(불화 이벤트 추가 후): **50/50 승리(100%)** — MP01 1.3h, MP02 0.7h, MP03 2.7h, MP04 1.7h, MP05 1.8h. 로그 `port/logs/balance_sim_post_banter.txt`.
- **② 실기기 (Release 재빌드)**
  - iPhone 18 Pro Max·iPhone 11 Pro·iPad Pro 12.9 모두 `App installed`. iPhone 18 Pro Max `Launched application with com.kaitoq.ios bundle identifier.`.
  - iPhone 11 Pro에 `-e '{"KAITOQ_ICON":"retro"}'`로 실행 → 앱 컨테이너 `Documents/icon_switch.txt`(devicectl copy from으로 회수)에 `[ICON] request alternate icon -> AppIconRetro current=primary state=0` 기록 확인 — 실기기에서 대체 아이콘 요청이 발행됨. 완료 핸들러는 기기의 시스템 알림("괴도Q' 아이콘을 변경했습니다.")을 **확인(탭)**해야 호출되므로 홈 화면 아이콘 최종 확인은 기기 사용자 확인 몫으로 남는다(기능 메뉴의 같은 버튼으로 박스아트 복귀 가능).
  - iPad Pro 12.9는 설치 성공, 실행은 여전히 기기 잠금(`SBMainWorkspace ... Locked`)으로 보류. → **후속 확인(사용자 잠금 해제 후)**: `xcrun devicectl device process launch --device 00008112-000964980E45401E com.kaitoq.ios` → `Launched application with com.kaitoq.ios bundle identifier.`, 6초 후에도 프로세스 7826(`/private/var/containers/Bundle/Application/A3404006-.../KaitoQ.app/KaitoQ`) 유지 확인 — **실기기 3대 모두 실행 성공**.
- **남은 한계**: `drainRate`·`insight`·`arrestBaseChance`는 포트 설계값 유지(원작 대응 필드 없음). `seg11:0x8158`의 호출 주기(가상 메서드)와 `0x83c2`(5300 블록) 호출처는 미복원. ~~iPad Pro 12.9 실행 확인은 기기 잠금 해제 필요.~~ **해소(3대 실행 확인)**.
- **문서**: 본 절 및 `LIMITATIONS.md` 10차 갱신.

### 8.16 체력바 불일치 원인 규명·수정 — 체력바를 원작 피로 게이지(timer3)에서 파생하도록 통합, 원작 등급/인덱싱 교정 (v3 후속 11)
- **증상(사용자 지적)**: 화면의 체력바(%)와 컨디션 대사·명령 거부·도착 인사가 서로 맞지 않음.
- **원인**: 포트가 원작에 없는 별도 `stamina` 0~100(이동 시 `drainRate`, 휴식 시 `restRecoverPerMinute`, 행동별 고정 소모)을 체력바에 표시하면서, 컨디션 대사(5700)·명령 거부(1250)·자율 발언(2000/2100/2200)·하품은 원작 피로 게이지(timer3[0], `staffFatigue`)의 level 0~9·tier 0~4를 쓰는 **이중 체계**였다. 예: 대기 46틱이면 원작 게이지는 tier 4(거부)인데 포트 체력바는 100% 그대로 → 바와 대사·거부가 불일치.
- **재검증(원작 근거)**:
  - `seg54:0x1a86`(0..255 환산)·`0x2ae8`(level 0..9 = `R·1024/26214`)·`0x1636`(tier 0..4 = `R·1024/52428`) 재확인 — 기존 구현 유지.
  - **도착 인사 1600**: `seg11:0x2000~0x201b` = `1600 + 10×형사 + floor(R·10/256)` — 70줄(7명×10등급)을 형사별 10등급으로 인덱싱. 포트의 `tiered(1600, tier: staminaTier)`(14줄씩 5그룹)는 **잘못된 인덱싱**이었다.
  - **승리 대사 6900**: `seg11:0x888a~0x889e` = `6900 + 10×형사 + rand()%10`. 포트는 tier 그룹으로 잘못 인덱싱.
  - **형사 잡담 6000**: `seg11:0x7e8c~0x7ea3` = `6000 + 10×형사 + rand()%10`. 포트는 tier 그룹으로 잘못 인덱싱.
  - **휴식 완료 2300**: `seg11:0x6dfc~0x6e16` = `2300 + 2×형사 + rand()%2`. 포트는 `pick(2300)`(전체 무작위)이었다.
  - `seg11:0x6c60~0x6e4a`: 게이지 갱신 델타(−580 이동·−1450 휴식, +145/+48 작업/대기)와 휴식 완료 분기 재확인.
- **수정**:
  - `GameModel.staminaPercent(i)` = `100 × (1 − 게이지/상한)` — **체력바는 원작 게이지에서 파생**. 틱마다 `processStaffRemarks`에서 `staff[i].stamina`를 동기화하고 초기화·복원 시에도 `syncStaminaFromFatigue()` 호출. 등급 경계와 정확히 일치: tier 0 ≈ 80~100%, 1 ≈ 60~80%, 2 ≈ 40~60%, 3 ≈ 20~40%, 4 ≈ 0~20%.
  - 별도 `stamina` 소모/회복 제거: `drainRate` 삭제, 이동 감소·휴식 회복·탐문/수색/취조/체포 고정 소모 삭제, 휴식 완료는 게이지 0 도달 시 원작 2300 블록(`Dialogue.restDoneLine`, `2300+2×형사+rand%2`)으로 발화.
  - 명령 게이트는 원작 조건 `fatigueTier(i) < 4` 하나로 통일(이동·탐문·수색·검문소), UI 버튼 활성 조건(탐문·수색·검문소)에도 `fatigueTier(i) < 4` 반영 — 버튼은 활성인데 눌러도 거부되는 불일치 제거.
  - `Dialogue.fatigueGrade`(0..9) + `staffVariant10`/`arrivalLine`(1600)/`victoryLine`(6900)/`chatterLine`(6000)/`restDoneLine`(2300) 추가, `arriveStaff`·승리 연출(`EventViews.celebrationLine`)에 적용.
  - 5700 컨디션 대사 변형을 등급 변경 시에만 새로 뽑도록 고정(`staffCondTier/staffCondVariant`) — 매 틱 문구가 뒤바뀌던 문제 제거. UI 기분 문구 임계값을 80/60/40/20, 색상 60/40으로 등급 경계에 맞춤.
  - **게이지 갱신 속도를 원작 속도표로부터 계산**(가정 ×10 제거): 원작 속도표 autodata `0x224` = `(500ms,스텝1)(250,1)(200,1)(100,1)(100,2)(100,4)` → 초당 업데이트 횟수 `1000/간격` = **[2,4,5,10,10,10]**(고속·최고속은 간격 100ms 그대로, 게임시계 스텝만 2·4). `GameDataFile.speedTable` 디코딩 + `speedTicksPerSecond`·`fatigueUpdates(forMinutes:)` 추가 — `advance(minutes:)`가 진행한 게임 분에 해당하는 원작 업데이트 횟수만큼 delta 적용(최저속~표준2 = 게임 1분당 1업데이트, 고속 0.5, 최고속 0.25). `speedDetail`의 "초당 N틱" 표기도 실제 틱 수(고속·최고속 10틱)로 교정.
- **검증**:
  - 시뮬레이터 `KAITOQ_DEBUG=fatigue`(표준1, 1틱=5게임분=240ms) 로그(`port/logs/fatigue_unified.log`): `t=5 gauge=240 tier=0 stamina=99% "아무 문제 없습니다."` → `t=135 tier=1 stamina=76% "특별한 이상이 없습니다."` → `t=235 tier=2 stamina=58% "잠이 좀 부족합니다."` → `t=365 tier=3 stamina=36% "피곤합니다."` → `t=475 tier=4 stamina=17% ".. 움직일수 없습니다."` → `t=570 stamina=0%` → `end gauge=27500 level=9 tier=4 stamina=0%`. 바·등급·대사 일치, 게이지가 원작 업데이트 횟수대로만 증가.
  - `KAITOQ_DEBUG=refuse`: `[REFUSE] staff=이원일 gauge=27500 tier=4 stamina=0`.
  - 자동 플레이 50판(시나리오별 10판): **49/50 승리(98%)** — MP01 1.9h, MP02 0.7h, MP03 1.4h, MP04 1.8h, MP05 2.8h(9/10, 1패는 `[Q] 출구 도주`)(`port/logs/balance_sim_unified_fatigue.txt`).
  - Release 재빌드 → 실기기 3대(iPhone 18 Pro Max·iPhone 11 Pro·iPad Pro 12.9) 설치·실행 성공.
- **남은 한계**: `insight`·`arrestBaseChance` 등 체포/검문 확률 보정은 포트 설계값. `Rules.investigateStamina/searchStamina/interrogateStamina/arrestStaminaCost/restRecoverPerMinute/minStaminaTo*` 상수는 이제 미사용(레거시).
- **문서**: 본 절 및 `LIMITATIONS.md` 11차 갱신.
