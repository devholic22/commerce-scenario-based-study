#!/usr/bin/env bash
# commerce-api 서버 배포 스크립트.
# 배포 묶음(commerce-api.jar, commerce-api.service, deploy.sh)과 같은 디렉터리에서 root로 실행한다.
# 사용법: deploy.sh <커밋 SHA>
set -euo pipefail

SHA="${1:-}"
if [ -z "$SHA" ]; then
  echo "사용법: deploy.sh <커밋 SHA>" >&2
  exit 2
fi

BUNDLE_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="${APP_DIR:-/opt/commerce-api}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"
APP_USER="${APP_USER-commerce}"
SERVICE="commerce-api"
HEALTH_URL="${HEALTH_URL:-http://localhost:8080/actuator/health}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-60}"
HEALTH_INTERVAL="${HEALTH_INTERVAL:-1}"
KEEP_RELEASES="${KEEP_RELEASES:-5}"

RELEASES="$APP_DIR/releases"
CURRENT="$APP_DIR/current.jar"
NEW_RELEASE="$RELEASES/$SHA.jar"

log() { echo "[deploy $(date -u +%H:%M:%S)] $*"; }

# health 엔드포인트가 UP을 반환할 때까지 기다린다. 걸린 초를 출력한다.
wait_healthy() {
  local start now
  start=$(date +%s)
  while true; do
    if curl -fsS --max-time 2 "$HEALTH_URL" 2>/dev/null | grep -q '"status":"UP"'; then
      now=$(date +%s)
      log "health UP ($((now - start))초)"
      return 0
    fi
    now=$(date +%s)
    if [ $((now - start)) -ge "$HEALTH_TIMEOUT" ]; then
      return 1
    fi
    sleep "$HEALTH_INTERVAL"
  done
}

install_file() { # $1 원본 $2 대상 $3 권한
  if [ -n "$APP_USER" ]; then
    install -o "$APP_USER" -g "$APP_USER" -m "$3" "$1" "$2"
  else
    install -m "$3" "$1" "$2"
  fi
}

prune_releases() {
  local current_target
  current_target="$(readlink "$CURRENT" || true)"
  # 최신순으로 정렬해 KEEP_RELEASES개 이후를 지운다. 현재 버전은 남긴다.
  ls -1t "$RELEASES"/*.jar 2>/dev/null | tail -n +"$((KEEP_RELEASES + 1))" | while read -r old; do
    if [ "$old" != "$current_target" ]; then
      rm -f "$old"
      log "오래된 릴리스 삭제: $(basename "$old")"
    fi
  done
}

log "배포 시작: $SHA"
mkdir -p "$RELEASES"

# 1. systemd 유닛 설치 (변경 시 반영)
install -m 644 "$BUNDLE_DIR/$SERVICE.service" "$SYSTEMD_DIR/$SERVICE.service"
systemctl daemon-reload
systemctl enable "$SERVICE" >/dev/null 2>&1 || true

# 2. 새 JAR 보관 후 current.jar 전환
PREVIOUS="$(readlink "$CURRENT" || true)"
install_file "$BUNDLE_DIR/$SERVICE.jar" "$NEW_RELEASE" 644
ln -sfn "$NEW_RELEASE" "$CURRENT"
log "current.jar → $(basename "$NEW_RELEASE") (이전: ${PREVIOUS:+$(basename "$PREVIOUS")})"

# 재시작하고 health를 확인한다. 재시작 명령 실패도 실패로 돌려준다
# (set -e로 스크립트가 중간에 끝나 롤백을 건너뛰지 않도록 if 조건 안에서 실행).
restart_and_check() {
  if ! systemctl restart "$SERVICE"; then
    log "systemctl restart 실패"
    return 1
  fi
  if ! wait_healthy; then
    log "health 확인 실패 (${HEALTH_TIMEOUT}초 초과)"
    return 1
  fi
}

# 3. 재시작 후 health 확인
if restart_and_check; then
  log "배포 성공: $SHA"
  prune_releases
  exit 0
fi

# 4. 실패 시 직전 버전으로 롤백
if [ -z "$PREVIOUS" ] || [ "$PREVIOUS" = "$NEW_RELEASE" ]; then
  log "되돌릴 이전 버전 없음. 배포 실패"
  exit 1
fi
ln -sfn "$PREVIOUS" "$CURRENT"
log "직전 버전으로 롤백: $(basename "$PREVIOUS")"
if restart_and_check; then
  log "롤백 완료: $(basename "$PREVIOUS")"
else
  log "롤백 후에도 서비스가 정상이 아님. 수동 확인 필요"
fi
exit 1
