#!/usr/bin/env bash
# ───────────────────────────────────────────────────────────────
#  Ai-office · data/status.json 갱신 헬퍼
#
#  피클 · 뮤즈 · 클로드가 자기 상태를 대시보드에 "실제로" 보내는 도구.
#  파일을 안전하게 고친 뒤 커밋·푸시까지 합니다.
#
#  사용법:
#    ./scripts/update-status.sh <에이전트> <상태> "<작업 내용>" [옵션]
#
#    에이전트 : pickle | muse | claude | contest | hunter | apptech | invest
#    상태     : working | meeting | waiting | offline
#
#  예) 클로드가 작업을 시작할 때
#    GITHUB_TOKEN=ghp_xxx ./scripts/update-status.sh claude working "공모전 제안서 첨삭 중"
#
#  예) 뮤즈가 작업을 마치고 한 줄 남길 때
#    ./scripts/update-status.sh muse waiting "카피 3안 전달" --note "뮤즈: 카피 3안 완료"
#
#  인증(택 1)
#    · GITHUB_TOKEN 환경변수 (repo 쓰기 권한)
#    · gh auth login 이 되어 있으면 gh 사용
#    · 둘 다 없으면 --local 로 파일만 고치고 직접 git push
#
#  옵션
#    --repo <owner/name>  기본 a30693409-afk/Ai-office
#    --branch <name>      기본 main
#    --note "<한 줄>"      recent 목록 맨 앞에 기록 추가
#    --merge '<json>'     에이전트 객체에 추가로 병합할 필드 (예: '{"metric":{"label":"연동","value":"작업 중"}}')
#    --disconnect         connected:false 로 내려서 '연동 대기'로 되돌림
#    --local              네트워크 없이 data/status.json 만 수정 (이후 직접 git push)
#    --dry-run            실제로 쓰지 않고 결과만 출력
#    -h, --help
# ───────────────────────────────────────────────────────────────
set -euo pipefail

REPO="${AI_OFFICE_REPO:-a30693409-afk/Ai-office}"
BRANCH="${AI_OFFICE_BRANCH:-main}"
MODE="auto"
AGENT=""; STATUS=""; TASK=""; NOTE=""; MERGE=""
DISCONNECT=0; DRY=0

usage() { sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'; }

POSITIONAL=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)     usage; exit 0 ;;
    --repo)        REPO="${2:?--repo 값이 필요합니다}"; shift 2 ;;
    --branch)      BRANCH="${2:?--branch 값이 필요합니다}"; shift 2 ;;
    --note)        NOTE="${2:?--note 값이 필요합니다}"; shift 2 ;;
    --merge)       MERGE="${2:?--merge 값이 필요합니다}"; shift 2 ;;
    --disconnect)  DISCONNECT=1; shift ;;
    --local)       MODE="local"; shift ;;
    --api)         MODE="api"; shift ;;
    --gh)          MODE="gh"; shift ;;
    --dry-run)     DRY=1; shift ;;
    --)            shift; while [[ $# -gt 0 ]]; do POSITIONAL+=("$1"); shift; done ;;
    -*)            echo "알 수 없는 옵션: $1" >&2; usage >&2; exit 2 ;;
    *)             POSITIONAL+=("$1"); shift ;;
  esac
done

AGENT="${POSITIONAL[0]:-}"; STATUS="${POSITIONAL[1]:-}"; TASK=""
if [[ ${#POSITIONAL[@]} -gt 2 ]]; then TASK="${POSITIONAL[*]:2}"; fi
[[ -z "$AGENT" || -z "$STATUS" ]] && { usage >&2; exit 2; }

case "$AGENT" in
  pickle|muse|claude|contest|hunter|apptech|invest) ;;
  *) echo "에이전트는 pickle / muse / claude / contest / hunter / apptech / invest 중 하나여야 합니다." >&2; exit 2 ;;
esac
if [[ "$DISCONNECT" -eq 0 ]]; then
  case "$STATUS" in
    working|meeting|waiting) ;;
    *) echo "상태는 working / meeting / waiting 중 하나여야 합니다. (연동 해제는 --disconnect)" >&2; exit 2 ;;
  esac
fi

command -v python3 >/dev/null 2>&1 || { echo "python3 가 필요합니다." >&2; exit 2; }

if [[ "$MODE" == "auto" ]]; then
  if [[ -n "${GITHUB_TOKEN:-}" ]]; then
    MODE="api"
  elif command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
    MODE="gh"
  else
    echo "인증 수단이 없습니다: GITHUB_TOKEN 을 설정하거나 'gh auth login' 을 해 주세요." >&2
    echo "네트워크 없이 파일만 고치려면 --local 을 붙이고, 이후 직접 git push 하세요." >&2
    exit 2
  fi
fi

export OFFICE_REPO="$REPO" OFFICE_BRANCH="$BRANCH" OFFICE_FILE="data/status.json"
export OFFICE_AGENT="$AGENT" OFFICE_STATUS="$STATUS" OFFICE_TASK="$TASK"
export OFFICE_NOTE="$NOTE" OFFICE_MERGE="$MERGE" OFFICE_MODE="$MODE"
export OFFICE_DISCONNECT="$DISCONNECT" OFFICE_DRY="$DRY"
export GITHUB_TOKEN="${GITHUB_TOKEN:-}"

python3 - <<'PY'
import base64, json, os, subprocess, sys, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone

REPO  = os.environ['OFFICE_REPO']
BRANCH = os.environ['OFFICE_BRANCH']
PATH_ = os.environ['OFFICE_FILE']
AGENT = os.environ['OFFICE_AGENT']
STATUS = os.environ['OFFICE_STATUS']
TASK = os.environ.get('OFFICE_TASK', '').strip()
NOTE = os.environ.get('OFFICE_NOTE', '').strip()
MERGE = os.environ.get('OFFICE_MERGE', '').strip()
MODE = os.environ.get('OFFICE_MODE', 'local')
DISCONNECT = os.environ.get('OFFICE_DISCONNECT') == '1'
DRY = os.environ.get('OFFICE_DRY') == '1'
TOKEN = os.environ.get('GITHUB_TOKEN', '')

API = 'https://api.github.com/repos/%s/contents/%s' % (REPO, PATH_)
KST = timezone(timedelta(hours=9))
LABELS = {'working': '업무 중', 'meeting': '회의 중', 'waiting': '대기 중', 'offline': '연동 대기'}
UA = {'User-Agent': 'ai-office-update-status', 'Accept': 'application/vnd.github+json'}

def die(msg, code=1):
    print('✖ ' + msg, file=sys.stderr)
    sys.exit(code)

def api_headers():
    h = dict(UA)
    if TOKEN:
        h['Authorization'] = 'Bearer ' + TOKEN
    return h

def api_get():
    req = urllib.request.Request(API, headers=api_headers())
    with urllib.request.urlopen(req, timeout=20) as r:
        obj = json.load(r)
    text = base64.b64decode(obj['content']).decode('utf-8')
    return text, obj['sha']

def api_put(text, sha, message):
    payload = {
        'message': message,
        'branch': BRANCH,
        'content': base64.b64encode(text.encode('utf-8')).decode('ascii'),
    }
    if sha:
        payload['sha'] = sha
    body = json.dumps(payload).encode('utf-8')
    h = api_headers()
    h['Content-Type'] = 'application/json'
    req = urllib.request.Request(API, data=body, headers=h, method='PUT')
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)

def gh(args, capture=True):
    return subprocess.run(['gh', 'api'] + args, check=True, text=True,
                          capture_output=capture).stdout

def gh_get():
    raw = gh([API.replace('https://api.github.com/', '')])
    obj = json.loads(raw)
    return base64.b64decode(obj['content']).decode('utf-8'), obj['sha']

def gh_put(text, sha, message):
    endpoint = API.replace('https://api.github.com/', '')
    args = ['-X', 'PUT', endpoint,
            '-f', 'message=' + message,
            '-f', 'branch=' + BRANCH,
            '-f', 'content=' + base64.b64encode(text.encode('utf-8')).decode('ascii')]
    if sha:
        args += ['-f', 'sha=' + sha]
    raw = gh(args)
    return json.loads(raw)

SKELETON = json.dumps({'schema': 'ai-office/status@1', 'updated_at': None,
                       'updated_by': None, 'kpis': [], 'agents': {}},
                      ensure_ascii=False, indent=2)

def load():
    """(문서 텍스트, sha) 를 돌려줍니다. 파일이 아직 없으면 새로 만듭니다."""
    if MODE == 'local':
        if not os.path.exists(PATH_):
            die('%s 를 찾을 수 없습니다. 저장소 루트에서 실행해 주세요.' % PATH_)
        return open(PATH_, encoding='utf-8').read(), None
    try:
        return api_get() if MODE == 'api' else gh_get()
    except urllib.error.HTTPError as e:
        if e.code == 404:
            print('… %s/%s 가 아직 없어 새로 만듭니다.' % (REPO, PATH_), file=sys.stderr)
            return SKELETON, None
        if e.code in (401, 403):
            die('GitHub 인증/권한 실패 HTTP %s — 토큰에 repo 쓰기 권한이 있는지 확인해 주세요.' % e.code)
        die('GitHub 읽기 실패 HTTP %s' % e.code)
    except subprocess.CalledProcessError as e:
        msg = (e.stderr or '').strip()[:300]
        if '404' in msg or 'Not Found' in msg:
            print('… %s/%s 가 아직 없어 새로 만듭니다.' % (REPO, PATH_), file=sys.stderr)
            return SKELETON, None
        die('gh api 읽기 실패: %s' % (msg or e))

def patch(doc):
    agents = doc.setdefault('agents', {})
    a = agents.setdefault(AGENT, {})
    now = datetime.now(KST).replace(microsecond=0).isoformat()

    label = LABELS['offline'] if DISCONNECT else LABELS.get(STATUS, STATUS)

    if DISCONNECT:
        a['connected'] = False
        a['status'] = 'offline'
        a['status_label'] = label
        a['task'] = TASK or '연동 해제'
        a['last_sync'] = None
    else:
        a['connected'] = True
        a['status'] = STATUS
        a['status_label'] = label
        if TASK:
            a['task'] = TASK
        a['last_sync'] = now
        # 연결 전 안내용 자리표시 흔적 정리
        a['recent'] = [r for r in (a.get('recent') or []) if not (isinstance(r, list) and r and r[0] == '\U0001F50C')]
        a['bubbles'] = [b for b in (a.get('bubbles') or []) if not str(b).lstrip().startswith('\U0001F50C')]
        if not a['bubbles']:
            a['bubbles'] = [TASK] if TASK else ['업무 중입니다']

    # 카드 지표·연동 상태 줄이 실제 상태를 따라가게
    metric = a.get('metric') or {}
    if metric.get('label') == '연동':
        metric['value'] = ('대기' if DISCONNECT else label)
        a['metric'] = metric
    stats = a.get('stats') or []
    for i, row in enumerate(stats):
        if isinstance(row, list) and row and row[0] == '연동 상태':
            stats[i] = ['연동 상태', '대기' if DISCONNECT else '연결됨']
            a['stats'] = stats
            break

    if MERGE:
        try:
            extra = json.loads(MERGE)
        except json.JSONDecodeError as e:
            die('--merge 는 올바른 JSON 이어야 합니다: %s' % e)
        if not isinstance(extra, dict):
            die('--merge 는 JSON 객체여야 합니다.')
        for k, v in extra.items():
            if isinstance(v, dict) and isinstance(a.get(k), dict):
                a[k].update(v)
            else:
                a[k] = v

    if NOTE:
        recent = a.get('recent') or []
        recent.insert(0, ['\u2705', NOTE])
        a['recent'] = recent[:6]

    doc['updated_at'] = now
    doc['updated_by'] = AGENT
    return doc, now

def main():
    text, sha = load()
    try:
        doc = json.loads(text)
    except json.JSONDecodeError as e:
        die('%s 가 올바른 JSON 이 아닙니다: %s' % (PATH_, e))

    doc, now = patch(doc)
    out = json.dumps(doc, ensure_ascii=False, indent=2) + '\n'
    agent = doc['agents'][AGENT]
    label = agent.get('status_label', '')
    action = '연동 해제' if DISCONNECT else '상태 갱신'
    msg = '%s: %s (%s)' % (AGENT, action, label)

    if DRY:
        print('── dry-run ── 실제로 쓰지 않았습니다.')
        print(json.dumps(agent, ensure_ascii=False, indent=2))
        print('모드: %s · 대상: %s@%s · %s' % (MODE, REPO, BRANCH, PATH_))
        return

    if MODE == 'local':
        with open(PATH_, 'w', encoding='utf-8') as f:
            f.write(out)
        print('✔ %s 를 고쳤습니다 (%s · %s)' % (PATH_, AGENT, label))
        print('  다음: git add %s && git commit -m "%s" && git push' % (PATH_, msg))
        return

    # 동시 수정 충돌(409/422)은 sha 를 다시 받아 한 번만 재시도
    for attempt in (1, 2):
        try:
            if attempt > 1:
                _, sha = (api_get() if MODE == 'api' else gh_get())
                # 재시도에서는 방금 읽은 최신 문서 위에 다시 패치
                text, _ = (api_get() if MODE == 'api' else gh_get())
                doc2, now = patch(json.loads(text))
                out = json.dumps(doc2, ensure_ascii=False, indent=2) + '\n'
            res = api_put(out, sha, msg) if MODE == 'api' else gh_put(out, sha, msg)
            url = (res.get('commit') or {}).get('html_url', '')
            print('✔ %s/%s@%s 갱신 완료 — %s · %s' % (REPO, PATH_, BRANCH, AGENT, label))
            if url:
                print('  commit: ' + url)
            print('  last_sync: %s' % now)
            print('  GitHub Pages 반영까지 보통 30~90초 걸립니다.')
            print('  확인: https://a30693409-afk.github.io/Ai-office/data/status.json')
            return
        except urllib.error.HTTPError as e:
            body = ''
            try:
                body = e.read().decode('utf-8', 'replace')[:300]
            except Exception:
                pass
            if e.code in (409, 422) and attempt == 1:
                print('… 동시 수정 충돌(%s) — 최신 sha 로 다시 시도합니다.' % e.code, file=sys.stderr)
                continue
            die('GitHub 쓰기 실패 HTTP %s %s' % (e.code, body))
        except subprocess.CalledProcessError as e:
            die('gh api 실패: %s' % (e.stderr or e))
    die('갱신에 실패했습니다.')

main()
PY
