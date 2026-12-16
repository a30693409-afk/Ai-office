# Ai-office · 클로드 작업 규칙

## 대시보드 상태 갱신 (필수)

이 저장소에서 작업할 때는 클로드(`claude`) 상태를 `data/status.json`에 반드시 남긴다.

- **작업을 시작할 때** (사용자 요청을 받고 첫 작업에 들어가기 전):
  ```bash
  ./scripts/update-status.sh claude working "<지금 할 작업 한 줄>"
  ```
- **작업을 끝낼 때** (최종 답변을 보내기 직전):
  ```bash
  ./scripts/update-status.sh claude waiting "<결과 한 줄>" --note "클로드: <완료한 일 한 줄>"
  ```

### 인증 / 반영 방법

1. `GITHUB_TOKEN` 또는 `gh` 로그인으로 API 쓰기가 되면 위 명령 그대로 쓴다.
2. API 쓰기가 막힌 환경(클라우드 세션 등)에서는 `--local`을 붙여 파일만 고치고 직접 커밋·푸시한다.
   ```bash
   git pull --rebase origin main   # 최신 status.json 위에서 고치기
   ./scripts/update-status.sh claude working "<작업>" --local
   git add data/status.json && git commit -m "claude: 상태 갱신 (업무 중)" && git push origin HEAD:main
   ```
3. 둘 다 실패하면 작업은 계속하되, 상태 갱신이 실패했다는 사실을 사용자에게 한 줄로 알린다.

### 주의

- 작업 내용 문구는 짧게(한 줄). 비밀번호·토큰 등 민감 정보는 절대 넣지 않는다.
- 상태값은 `working` / `meeting` / `waiting` 만 쓴다. 연동 해제는 `--disconnect`.
