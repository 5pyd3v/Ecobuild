#!/bin/sh
# Starts a throwaway copy of the 3 tiers with Docker Compose, then runs the
# Selenium and Playwright UI tests against it. Used by Jenkins and GitHub Actions.
set -eu
ROOT=$(pwd)
PORT=${TEST_PORT:-8088}
PW=$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')
cat > "$ROOT/Ecobuild/.env" <<EOF
MYSQL_ROOT_PASSWORD=$PW
MYSQL_DATABASE=ecobuild
MYSQL_USER=ecobuild_user
MYSQL_PASSWORD=$PW
FRONTEND_PORT=$PORT
FRONTEND_IMAGE=${FRONTEND_IMAGE:-ecobuild-frontend:local}
BACKEND_IMAGE=${BACKEND_IMAGE:-ecobuild-backend:local}
EOF
compose() { docker compose -p ecobuild-test -f "$ROOT/Ecobuild/docker-compose.yml" --env-file "$ROOT/Ecobuild/.env" "$@"; }
trap 'compose down -v >/dev/null 2>&1; rm -f "$ROOT/Ecobuild/.env"' EXIT
compose up -d
for i in $(seq 1 60); do
  curl -fs "http://localhost:$PORT/php/get_leaderboard.php" >/dev/null 2>&1 && break
  sleep 3
done
mkdir -p reports/selenium reports/playwright
for suite in selenium playwright; do
  docker build -q -t "ecobuild-$suite" "tests/$suite"
done
status=0
for suite in selenium playwright; do
  docker run --rm --network host --shm-size=1g --user "$(id -u):$(id -g)" \
    -e BASE_URL="http://localhost:$PORT" -e REPORT_DIR=/reports \
    -v "$ROOT/reports/$suite:/reports" "ecobuild-$suite" || status=1
done
exit $status
