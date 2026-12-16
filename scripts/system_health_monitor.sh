#!/usr/bin/env bash
# System Health Monitoring Script
# Checks CPU, memory, disk usage and running process count. Prints an alert to
# the console and appends it to a log file when a threshold is exceeded.
#
# Usage: ./system_health_monitor.sh [-c CPU%] [-m MEM%] [-d DISK%] [-p PROCS] [-l LOGFILE]
# Exit code: 0 = healthy, 1 = at least one alert raised.

CPU_THRESHOLD=80
MEM_THRESHOLD=80
DISK_THRESHOLD=80
PROC_THRESHOLD=300
LOG_FILE="./system_health.log"

usage() {
  echo "Usage: $0 [-c cpu%] [-m mem%] [-d disk%] [-p max_procs] [-l logfile]"
  echo "Example: $0 -c 80 -m 80 -d 80 -p 300 -l health.log"
}

while getopts ":c:m:d:p:l:h" opt; do
  case $opt in
    c) CPU_THRESHOLD=$OPTARG ;;
    m) MEM_THRESHOLD=$OPTARG ;;
    d) DISK_THRESHOLD=$OPTARG ;;
    p) PROC_THRESHOLD=$OPTARG ;;
    l) LOG_FILE=$OPTARG ;;
    h) usage; exit 0 ;;
    :) echo "Error: -$OPTARG requires a value." >&2; usage >&2; exit 2 ;;
    \?) echo "Error: unknown option -$OPTARG." >&2; usage >&2; exit 2 ;;
  esac
done

# Thresholds must be whole numbers so the comparisons below remain reliable.
for value in "$CPU_THRESHOLD" "$MEM_THRESHOLD" "$DISK_THRESHOLD" "$PROC_THRESHOLD"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "Error: thresholds must be non-negative whole numbers." >&2
    exit 2
  fi
done
for value in "$CPU_THRESHOLD" "$MEM_THRESHOLD" "$DISK_THRESHOLD"; do
  if [ "$value" -gt 100 ]; then
    echo "Error: CPU, memory and disk thresholds must be between 0 and 100." >&2
    exit 2
  fi
done

ALERTS=0

log() {
  local msg="$(date '+%Y-%m-%d %H:%M:%S') $1"
  echo "$msg"
  echo "$msg" >> "$LOG_FILE"
}

alert() {
  ALERTS=$((ALERTS + 1))
  log "ALERT: $1"
}

# CPU: sample /proc/stat twice, 1 second apart
cpu_usage() {
  read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat
  sleep 1
  read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat
  local idle1=$((i1 + w1)) idle2=$((i2 + w2))
  local tot1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1))
  local tot2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2))
  local dt=$((tot2 - tot1)) di=$((idle2 - idle1))
  [ "$dt" -le 0 ] && { echo 0; return; }
  echo $(( (100 * (dt - di)) / dt ))
}

mem_usage() {
  awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "%d", (t-a)*100/t}' /proc/meminfo
}

CPU=$(cpu_usage)
MEM=$(mem_usage)
PROCS=$(ps -e --no-headers | wc -l)

[ "$CPU" -gt "$CPU_THRESHOLD" ] && alert "CPU usage ${CPU}% exceeds ${CPU_THRESHOLD}%" \
  || log "OK: CPU usage ${CPU}% (threshold ${CPU_THRESHOLD}%)"

[ "$MEM" -gt "$MEM_THRESHOLD" ] && alert "Memory usage ${MEM}% exceeds ${MEM_THRESHOLD}%" \
  || log "OK: Memory usage ${MEM}% (threshold ${MEM_THRESHOLD}%)"

# Disk: check every real mounted filesystem
while read -r use mount; do
  use=${use%\%}
  if [ "$use" -gt "$DISK_THRESHOLD" ]; then
    alert "Disk usage on ${mount} is ${use}% (threshold ${DISK_THRESHOLD}%)"
  else
    log "OK: Disk usage on ${mount} ${use}% (threshold ${DISK_THRESHOLD}%)"
  fi
done < <(df -P -x tmpfs -x devtmpfs -x overlay 2>/dev/null | awk 'NR>1 {print $5, $6}')

[ "$PROCS" -gt "$PROC_THRESHOLD" ] && alert "Running processes ${PROCS} exceeds ${PROC_THRESHOLD}" \
  || log "OK: Running processes ${PROCS} (threshold ${PROC_THRESHOLD})"

# Top 3 CPU consumers, handy context when an alert fires
if [ "$ALERTS" -gt 0 ]; then
  log "Top processes by CPU:"
  ps -eo pid,pcpu,pmem,comm --sort=-pcpu | head -4 | while read -r l; do log "  $l"; done
fi

[ "$ALERTS" -gt 0 ] && exit 1
exit 0
