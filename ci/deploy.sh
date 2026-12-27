#!/usr/bin/env bash
# Runs on the app server: pull the tested images from ECR into Minikube and roll out.
# Usage: deploy.sh <ecr-registry> <region> <tag>
set -euo pipefail
REG=$1; REGION=$2; TAG=$3
cd "$(dirname "$0")/.."
aws ecr get-login-password --region "$REGION" | docker login -u AWS --password-stdin "$REG"
for name in frontend backend; do
  docker pull "$REG/ecobuild-$name:$TAG"
  docker tag "$REG/ecobuild-$name:$TAG" "ecobuild-$name:$TAG"
  minikube image load "ecobuild-$name:$TAG"
done
kubectl apply -f k8s/00-namespace.yaml
kubectl -n ecobuild create configmap ecobuild-db-init --from-file=init.sql=Ecobuild/database/init.sql \
  --dry-run=client -o yaml | kubectl apply -f -
for f in k8s/05-config.yaml k8s/10-mysql.yaml k8s/20-backend.yaml k8s/30-frontend.yaml; do
  sed "s/__TAG__/$TAG/g" "$f" | kubectl apply -f -
done
kubectl -n ecobuild rollout status statefulset/db --timeout=300s
if ! { kubectl -n ecobuild rollout status deployment/backend --timeout=180s &&
       kubectl -n ecobuild rollout status deployment/frontend --timeout=180s; }; then
  echo "Rollout failed, rolling back"
  kubectl -n ecobuild rollout undo deployment/backend || true
  kubectl -n ecobuild rollout undo deployment/frontend || true
  exit 1
fi
kubectl -n ecobuild get pods -o wide
docker image prune -af --filter "until=24h" >/dev/null 2>&1 || true
