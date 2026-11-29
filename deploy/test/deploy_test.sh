#!/usr/bin/env bash
# deploy.sh 동작 테스트. systemctl·curl을 가짜 명령으로 바꿔 로컬에서 실행한다.
# 실행: bash deploy/test/deploy_test.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DEPLOY="$ROOT/deploy/deploy.sh"
failures=0

setup() {
  WORK="$(mktemp -d)"
  export APP_DIR="$WORK/app" SYSTEMD_DIR="$WORK/systemd" APP_USER=""
  export HEALTH_TIMEOUT=2 HEALTH_INTERVAL=0.2 KEEP_RELEASES=3
  mkdir -p "$APP_DIR/releases" "$SYSTEMD_DIR" "$WORK/bin" "$WORK/bundle"
  export CALLS="$WORK/calls.log"; : > "$CALLS"

  # 가짜 systemctl: 호출을 기록한다. current.jar 내용이 "restartfail"이면 restart가 실패한다
  # (systemd 재시작 횟수 제한 등으로 시작이 거부되는 상황).
  cat > "$WORK/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >> "$CALLS"
if [ "$1" = "restart" ] && [ "$(cat "$APP_DIR/current.jar" 2>/dev/null)" = "restartfail" ]; then exit 1; fi
STUB
  # 가짜 curl: current.jar가 가리키는 파일 내용이 "bad"면 비정상으로 응답한다.
  cat > "$WORK/bin/curl" <<'STUB'
#!/usr/bin/env bash
if [ "$(cat "$APP_DIR/current.jar" 2>/dev/null)" = "bad" ]; then exit 7; fi
echo '{"status":"UP"}'
STUB
  chmod +x "$WORK/bin/systemctl" "$WORK/bin/curl"
  export PATH="$WORK/bin:$PATH"
  echo "[Unit]" > "$WORK/bundle/commerce-api.service"
}

make_bundle() { # $1: jar 내용(good|bad)
  echo "$1" > "$WORK/bundle/commerce-api.jar"
  cp "$DEPLOY" "$WORK/bundle/deploy.sh"
}

assert_eq() { # $1 기대값 $2 실제값 $3 설명
  if [ "$1" != "$2" ]; then echo "  FAIL: $3 (expected '$1', got '$2')"; failures=$((failures + 1)); fi
}

run_case() { echo "- $1"; }

# 1. 정상 배포: current.jar가 새 릴리스를 가리키고 서비스가 재시작된다.
run_case "정상 배포는 새 릴리스로 전환하고 성공한다"
setup; make_bundle good
status=0; bash "$WORK/bundle/deploy.sh" sha1 > "$WORK/out.log" 2>&1 || status=$?
assert_eq 0 "$status" "종료 코드"
assert_eq "$APP_DIR/releases/sha1.jar" "$(readlink "$APP_DIR/current.jar")" "current.jar 대상"
assert_eq 1 "$(grep -c 'systemctl restart commerce-api' "$CALLS")" "재시작 횟수"
assert_eq "[Unit]" "$(cat "$SYSTEMD_DIR/commerce-api.service")" "systemd 유닛 설치"

# 2. health 실패: 직전 릴리스로 되돌리고 실패를 반환한다.
run_case "health 확인 실패 시 직전 릴리스로 롤백하고 실패한다"
make_bundle bad
status=0; bash "$WORK/bundle/deploy.sh" sha2 > "$WORK/out.log" 2>&1 || status=$?
assert_eq 1 "$status" "종료 코드"
assert_eq "$APP_DIR/releases/sha1.jar" "$(readlink "$APP_DIR/current.jar")" "롤백 후 current.jar 대상"
assert_eq 3 "$(grep -c 'systemctl restart commerce-api' "$CALLS")" "재시작 횟수(배포 2 + 롤백 1)"
grep -q "롤백 완료" "$WORK/out.log" || { echo "  FAIL: 롤백 완료 메시지 없음"; failures=$((failures + 1)); }

# 3. 첫 배포부터 실패: 되돌릴 버전이 없으므로 실패만 반환한다.
run_case "되돌릴 버전이 없는 첫 배포 실패는 실패로 끝난다"
setup; make_bundle bad
status=0; bash "$WORK/bundle/deploy.sh" sha1 > "$WORK/out.log" 2>&1 || status=$?
assert_eq 1 "$status" "종료 코드"
grep -q "되돌릴 이전 버전 없음" "$WORK/out.log" || { echo "  FAIL: 이전 버전 없음 메시지 없음"; failures=$((failures + 1)); }

# 4. 오래된 릴리스 정리: 최근 KEEP_RELEASES개만 남기고 현재 버전은 지우지 않는다.
run_case "오래된 릴리스는 최근 KEEP_RELEASES개만 남긴다"
setup
for i in 1 2 3 4 5; do make_bundle good; bash "$WORK/bundle/deploy.sh" "sha$i" > /dev/null 2>&1; sleep 0.05; done
assert_eq 3 "$(ls "$APP_DIR/releases" | wc -l | tr -d ' ')" "남은 릴리스 수"
assert_eq "$APP_DIR/releases/sha5.jar" "$(readlink "$APP_DIR/current.jar")" "current.jar 대상"
[ -e "$APP_DIR/releases/sha1.jar" ] && { echo "  FAIL: 가장 오래된 릴리스가 남아 있음"; failures=$((failures + 1)); }

# 6. 재시작 명령 자체가 실패: health 실패와 같은 롤백 경로를 탄다.
run_case "systemctl restart가 실패하면 직전 릴리스로 롤백하고 실패한다"
setup; make_bundle good
bash "$WORK/bundle/deploy.sh" sha1 > /dev/null 2>&1
make_bundle restartfail
status=0; bash "$WORK/bundle/deploy.sh" sha2 > "$WORK/out.log" 2>&1 || status=$?
assert_eq 1 "$status" "종료 코드"
assert_eq "$APP_DIR/releases/sha1.jar" "$(readlink "$APP_DIR/current.jar")" "롤백 후 current.jar 대상"
grep -q "롤백 완료" "$WORK/out.log" || { echo "  FAIL: 롤백 완료 메시지 없음"; failures=$((failures + 1)); }

# 7. 롤백 재시작까지 실패: 스크립트가 중간에 끊기지 않고 수동 확인 메시지와 함께 실패한다.
run_case "롤백 재시작도 실패하면 수동 확인 안내 후 실패한다"
setup; echo restartfail > "$APP_DIR/releases/old.jar"; ln -sfn "$APP_DIR/releases/old.jar" "$APP_DIR/current.jar"
make_bundle restartfail
status=0; bash "$WORK/bundle/deploy.sh" sha2 > "$WORK/out.log" 2>&1 || status=$?
assert_eq 1 "$status" "종료 코드"
grep -q "수동 확인 필요" "$WORK/out.log" || { echo "  FAIL: 수동 확인 메시지 없음"; failures=$((failures + 1)); }

# 5. 인자 누락: 사용법을 출력하고 실패한다.
run_case "커밋 SHA 인자가 없으면 실패한다"
setup; make_bundle good
status=0; bash "$WORK/bundle/deploy.sh" > /dev/null 2>&1 || status=$?
assert_eq 2 "$status" "종료 코드"

if [ "$failures" -gt 0 ]; then echo "실패 $failures건"; exit 1; fi
echo "모든 테스트 통과"
