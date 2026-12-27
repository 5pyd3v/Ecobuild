#!/usr/bin/env bash
# Stop or start all three servers with one command: ./scripts/servers.sh stop|start|status
set -euo pipefail
export AWS_DEFAULT_REGION=${AWS_REGION:-ap-southeast-2}
IDS=$(aws ec2 describe-instances --filters Name=tag:Project,Values=ecobuild-devops \
  Name=instance-state-name,Values=running,stopped,pending,stopping --query 'Reservations[].Instances[].InstanceId' --output text)
case "${1:-status}" in
  stop)  aws ec2 stop-instances --instance-ids $IDS >/dev/null; aws ec2 wait instance-stopped --instance-ids $IDS ;;
  start) aws ec2 start-instances --instance-ids $IDS >/dev/null; aws ec2 wait instance-running --instance-ids $IDS ;;
esac
aws ec2 describe-instances --instance-ids $IDS --output table \
  --query 'Reservations[].Instances[].{Name:Tags[?Key==`Name`]|[0].Value,State:State.Name,IP:PublicIpAddress}'
