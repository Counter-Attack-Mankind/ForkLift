#!/usr/bin/env bash
set -e

# Usage:
#   ./exp_scripts/run_realbridge_single.sh 0

# To move use:
# rostopic pub -1 /rb_start std_msgs/Bool "data: true"
#--------------------------------------------------
#   SERVER=10.1.1.198 CONTROLLER=pp ./exp_scripts/run_realbridge_single.sh 6
#
# The script launches realbridge in single-vehicle mode. The selected vehicle
# keeps its original start_slots[id] -> target_slots[id] path.

TARGET="${1:-0}"
SERVER="${SERVER:-10.1.1.198}"
CONTROLLER="${CONTROLLER:-pp}"

if ! [[ "$TARGET" =~ ^[0-7]$ ]]; then
  echo "TARGET must be an integer in [0, 7]. Example: $0 6" >&2
  exit 2
fi

VEH_COUNT=$((TARGET + 1))
WS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$WS_ROOT"
source devel/setup.bash

echo "[realbridge-single] target_only=${TARGET}, veh_count=${VEH_COUNT}, server=${SERVER}, controller=${CONTROLLER}"
echo "[realbridge-single] After placement is ready, start with:"
echo "  rostopic pub -1 /rb_start std_msgs/Bool \"data: true\""

roslaunch forklift_planner realbridge_exp.launch \
  server:="$SERVER" \
  controller:="$CONTROLLER" \
  veh_count:="$VEH_COUNT" \
  target_only:="$TARGET"
