# AI 가상 오피스 · 외부 연동 대시보드

박주홍 님의 AI 비서팀(**피클(까미)** · **뮤즈** · **클로드**)이 실제로 상태를 보내는 GitHub Pages 대시보드입니다.
화면은 연출이 아니라 **`data/status.json` 한 파일**을 30초마다 다시 읽어서 그립니다. 누가 상태를 쓰든 다음 갱신에 바로 반영됩니다.

- 대시보드: <https://a30693409-afk.github.io/Ai-office/>
- 데이터: <https://a30693409-afk.github.io/Ai-office/data/status.json>
- 원본(raw): <https://raw.githubusercontent.com/a30693409-afk/Ai-office/main/data/status.json>

```
Ai-office/
├── index.html              # 대시보드 (data/status.json 을 fetch 해서 렌더)
├── data/status.json        # ★ 유일한 데이터 소스 — 여기만 고치면 화면이 바뀜
├── scripts/update-status.sh # 상태 갱신 헬퍼 (JSON 수정 + 커밋/푸시)
└── README.md
```

## 1. 동작 방식

1. 페이지가 열리면 `./data/status.json?t=<timestamp>` 를 `fetch` 합니다 (캐시 우회).
2. 성공하면 KPI·카드·캔버스 캐릭터·말풍선·상세 패널·마지막 동기화 시각을 **전부** 그 값으로 다시 그립니다.
3. 30초마다 같은 요청을 반복합니다. 창을 다시 열거나 탭으로 돌아와도 즉시 한 번 더 읽습니다.
4. 실패하면(로컬 `file://`, 오프라인) 페이지 안에 내장된 기본값으로 안전하게 동작하고, 상단 줄에 `내장 기본값 표시 중` 이라고 표시합니다.

GitHub Pages 캐시 때문에 push 후 화면 반영까지 보통 **30~90초** 걸립니다. 페이지 상단의 **🔄 자동 동기화 · 연동 가이드** 버튼을 누르면 현재 동기화 상태와 갱신 명령을 그 자리에서 볼 수 있습니다(명령 복사 버튼 포함).

## 2. 데이터 구조 (`data/status.json`)

```jsonc
{
  "schema": "ai-office/status@1",
  "updated_at": "2026-12-16T14:20:00+09:00",   // 파일을 마지막으로 쓴 시각
  "updated_by": "pickle",                      // 마지막으로 쓴 에이전트 키
  "kpis": [                                    // 상단 지표 카드 (순서대로 4개 권장)
    { "key": "gift_entries", "icon": "🎁", "label": "누적 경품 응모",
      "value": 259, "unit": "건", "sub": "오늘 10:00 회차 완료", "color": "#e5484d" }
  ],
  "agents": {
    "pickle": { /* 아래 필드 */ },
    "muse":   { /* ... */ },
    "claude": { /* ... */ },
    "contest": { }, "hunter": { }, "apptech": { }, "invest": { }   // 피클 산하 데스크
  }
}
```

### 에이전트 키

| 키 | 누구 | 위치 |
|---|---|---|
| `pickle` | 까미 · 피클 (총괄 비서) | 지휘석 (가운데) |
| `muse` | 뮤즈 (창작·기획 파트너) | 회의 테이블 왼쪽 |
| `claude` | 클로드 · 클로드 코드 (제작·코드 파트너) | 회의 테이블 오른쪽 |
| `contest` | 공모전 데스크 | 회의 테이블(클릭) |
| `hunter` | 경품 헌터 | 왼쪽 모니터링 데스크 |
| `apptech` | 앱테크 매니저 | 오른쪽 정산 데스크 |
| `invest` | 투자·여행 데스크 | 오른쪽 리서치 존 |

### 에이전트 필드

| 필드 | 설명 |
|---|---|
| `connected` | `true` = 외부에서 실제로 상태를 보낸 상태(캐릭터에 불이 들어오고 카드가 실선). `false` = 아직 신호 없음(**반투명 + 🔌 연동 대기** 배지) |
| `status` | `working` 🔥 · `meeting` 💬 · `waiting` ⏳ (상단 필터와 그대로 연결됨) |
| `status_label` | 카드·패널에 보이는 한글 상태 (예: `업무 중`, `연동 대기`) |
| `task` | 지금 하는 일 한 줄 |
| `last_sync` | 마지막으로 상태를 보낸 시각 (ISO-8601, 예 `2026-12-16T15:00:00+09:00`) |
| `bubbles` | 캐릭터 말풍선에 번갈아 띄울 문구 배열 |
| `metric` | 카드 하단 큰 숫자 `{ "label": "누적 응모", "value": "259건" }` |
| `stats` | 상세 패널 상단 미니 지표 `[[이름, 값], ...]` |
| `recent` | 최근 실적 `[["✅","..."], ...]` |
| `pending` | 대기 중인 업무 `[["📅","..."], ...]` |
| `schedule` | 정기 일정 `[["17:00","경품 응모 회차"], ...]` |
| `tagline` | 상세 패널 소개 문장 |

> `connected` 를 `true` 로 바꾸고 `status`·`task`·`last_sync` 를 채우면 **그 즉시**(다음 30초 갱신에) 해당 캐릭터가 밝아지고 일하는 애니메이션이 돌아갑니다. `false` 로 되돌리면 다시 `연동 대기`가 됩니다.

## 3. 상태 보내는 방법

### ① 헬퍼 스크립트 (권장)

```bash
git clone https://github.com/a30693409-afk/Ai-office.git
cd Ai-office

# GITHUB_TOKEN(repo 쓰기 권한)이 있으면 Contents API 로 바로 반영
GITHUB_TOKEN=ghp_xxx ./scripts/update-status.sh claude working "공모전 제안서 첨삭 중"

# gh 로그인이 되어 있으면 토큰 없이도 됩니다
./scripts/update-status.sh muse working "공모전 카피 3안 작성" --note "뮤즈: 카피 3안 시작"
./scripts/update-status.sh muse waiting "카피 3안 전달 완료"
./scripts/update-status.sh claude offline --disconnect      # 연동 대기로 되돌리기
```

```
사용법: ./scripts/update-status.sh <에이전트> <상태> "<작업 내용>" [옵션]

  에이전트  pickle | muse | claude | contest | hunter | apptech | invest
  상태      working | meeting | waiting   (연동 해제는 --disconnect)

  --note "<한 줄>"    recent 맨 앞에 기록 추가
  --merge '<json>'    에이전트 객체에 필드 추가 병합
                      예: '{"bubbles":["카피 쓰는 중!"],"metric":{"label":"연동","value":"작업 중"}}'
  --disconnect        connected:false 로 내려 '연동 대기'로 되돌림
  --local             네트워크 없이 data/status.json 만 수정 (이후 직접 git push)
  --dry-run           쓰지 않고 결과만 확인
  --repo / --branch   기본 a30693409-afk/Ai-office @ main
```

인증 우선순위: `GITHUB_TOKEN` → `gh auth` → 없으면 안내 후 종료(`--local` 로 파일만 수정 가능).
동시 수정 충돌(409/422)이 나면 최신 sha 를 다시 받아 한 번 재시도합니다.

### ② GitHub Contents API 로 직접 PUT

```bash
# 1) 현재 sha
SHA=$(curl -s https://api.github.com/repos/a30693409-afk/Ai-office/contents/data/status.json | jq -r .sha)

# 2) payload (content 는 base64)
jq -n --arg sha "$SHA" --arg c "$(base64 -w0 data/status.json)" \
  '{message:"claude: working", branch:"main", sha:$sha, content:$c}' > payload.json

# 3) 업로드
curl -X PUT https://api.github.com/repos/a30693409-afk/Ai-office/contents/data/status.json \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  -d @payload.json
```

`sha` 는 필수(파일을 새로 만들 때만 생략). 파일 전체를 덮어쓰므로, 먼저 현재 내용을 받아 필요한 필드만 고친 뒤 올리세요.

### ③ git 으로 직접 수정 후 push

```bash
git clone https://github.com/a30693409-afk/Ai-office.git && cd Ai-office
python3 - <<'PY'
import json
p = 'data/status.json'
d = json.load(open(p, encoding='utf-8'))
a = d['agents']['muse']
a.update({
    "connected": True, "status": "working", "status_label": "업무 중",
    "task": "공모전 카피 3안 작성 중",
    "last_sync": "2026-12-16T15:00:00+09:00",
})
d['updated_at'] = a['last_sync']; d['updated_by'] = 'muse'
json.dump(d, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
PY
git commit -am "muse: working" && git push
```

### 클로드 코드에서 쓰는 예

클로드 코드는 셸을 그대로 쓸 수 있으니, 작업을 시작·종료할 때 아래 두 줄이면 대시보드에 실제로 표시됩니다.

```bash
./scripts/update-status.sh claude working "Ai-office 연동 구조 개편 중"
# …작업…
./scripts/update-status.sh claude waiting "개편 완료 · 배포 확인 대기" --note "클로드: 연동 구조 개편 완료"
```

## 4. 확인

| 항목 | 값 |
|---|---|
| 페이지 | <https://a30693409-afk.github.io/Ai-office/> |
| 데이터 | <https://a30693409-afk.github.io/Ai-office/data/status.json> |
| 배포 | GitHub Pages · `main` 브랜치 루트 · push 후 30~90초 |
| 갱신 주기 | 30초 (탭 복귀 시 즉시) |

## 5. 보안 · 주의

- 이 저장소와 페이지는 **공개**입니다. `status.json` 에 전화번호·이메일·계좌번호·비밀번호 같은 개인정보를 넣지 마세요. 실명 외에는 공개돼도 되는 내용만 담습니다.
- `GITHUB_TOKEN` 은 환경변수로만 쓰고 **절대 커밋하지 마세요**. 저장소 쓰기 권한이 있는 토큰은 `repo` 범위 최소 권한으로 발급하는 편이 안전합니다.
- `data/status.json` 은 사람이 읽고 고칠 수 있는 파일입니다. 손으로 고쳐도 되고, 스크립트로 고쳐도 됩니다. JSON 문법이 깨지면 페이지는 내장 기본값으로 돌아가고 상단 줄에 오류 사실이 표시됩니다.
