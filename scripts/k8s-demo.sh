#!/usr/bin/env bash
# Run on the app server: scaling, self-healing and persistent data.
# Usage: k8s-demo.sh scale|heal|db
set -euo pipefail
K="kubectl -n ecobuild"
case "${1:-scale}" in
  scale)
    $K get deploy backend
    $K scale deployment/backend --replicas=5
    $K rollout status deployment/backend
    $K get pods -l tier=backend ;;
  heal)
    POD=$($K get pods -l tier=backend -o name | head -1)
    $K exec "$POD" -- sh -c 'kill 1' || true
    sleep 20; $K get pods -l tier=backend
    $K delete "$POD"
    $K rollout status deployment/backend
    $K get pods -l tier=backend ;;
  db)
    q='mysql -N -uroot -p"$MYSQL_ROOT_PASSWORD" ecobuild -e "SELECT COUNT(*) AS users FROM users" 2>/dev/null'
    echo "Users before: $($K exec db-0 -- sh -c "$q")"
    $K delete pod db-0
    $K rollout status statefulset/db --timeout=300s
    echo "Users after:  $($K exec db-0 -- sh -c "$q")" ;;
esac
