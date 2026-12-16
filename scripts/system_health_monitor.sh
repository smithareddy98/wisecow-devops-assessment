
#!/usr/bin/env bash
# Cross-platform system health monitor (Linux and Windows/Git Bash)

CPU_THRESHOLD=80
MEM_THRESHOLD=80
DISK_THRESHOLD=80
PROC_THRESHOLD=300
LOG_FILE="./system_health.log"

usage() {
  echo "Usage: $0 [-c cpu%] [-m mem%] [-d disk%] [-p max_procs] [-l logfile]"
}

while getopts ":c:m:d:p:l:h" opt; do
  case "$opt" in
    c) CPU_THRESHOLD=$OPTARG ;;
    m) MEM_THRESHOLD=$OPTARG ;;
    d) DISK_THRESHOLD=$OPTARG ;;
    p) PROC_THRESHOLD=$OPTARG ;;
    l) LOG_FILE=$OPTARG ;;
    h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

for value in "$CPU_THRESHOLD" "$MEM_THRESHOLD" "$DISK_THRESHOLD" "$PROC_THRESHOLD"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "Error: thresholds must be whole numbers."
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

if [[ "$(uname -s)" == "Linux" ]]; then
  # Linux monitoring
  cpu_usage() {
    read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat
    sleep 1
    read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat
    local idle1=$((i1 + w1)) idle2=$((i2 + w2))
    local total1=$((u1+n1+s1+i1+w1+q1+sq1))
    local total2=$((u2+n2+s2+i2+w2+q2+sq2))
    local dt=$((total2-total1)) di=$((idle2-idle1))
    (( dt > 0 )) && echo $((100*(dt-di)/dt)) || echo 0
  }

  CPU=$(cpu_usage)
  MEM=$(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {if(t>0) printf "%d", (t-a)*100/t; else print 0}' /proc/meminfo)
  PROCS=$(ps -e --no-headers | wc -l)
  DISKS=$(df -P -x tmpfs -x devtmpfs -x overlay 2>/dev/null | awk 'NR>1 {print $5, $6}')

else
  # Windows monitoring through PowerShell
  PS_CMD='
  $cpu = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
  $os = Get-CimInstance Win32_OperatingSystem
  $mem = [math]::Round((1 - ($os.FreePhysicalMemory / $os.TotalVisibleMemorySize)) * 100)
  $procs = (Get-Process).Count
  $disks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    if ($_.Size -gt 0) {
      $used = [math]::Round((1 - ($_.FreeSpace / $_.Size)) * 100)
      "$used $($_.DeviceID)"
    }
  }
  "CPU=$([int]$cpu)"
  "MEM=$mem"
  "PROCS=$procs"
  "DISKS=$($disks -join ",")"
  '

  RESULT=$(powershell.exe -NoProfile -Command "$PS_CMD" | tr -d '\r')

  CPU=$(echo "$RESULT" | awk -F= '/^CPU=/{print $2}')
  MEM=$(echo "$RESULT" | awk -F= '/^MEM=/{print $2}')
  PROCS=$(echo "$RESULT" | awk -F= '/^PROCS=/{print $2}')
  DISKS=$(echo "$RESULT" | awk -F= '/^DISKS=/{print $2}' | tr ',' '\n')
fi

for value in "$CPU" "$MEM" "$PROCS"; do
  if ! [[ "$value" =~ ^[0-9]+$ ]]; then
    echo "Error: Could not read system metrics."
    exit 2
  fi
done

[ "$CPU" -gt "$CPU_THRESHOLD" ] && alert "CPU usage ${CPU}% exceeds ${CPU_THRESHOLD}%" || log "OK: CPU usage ${CPU}%"
[ "$MEM" -gt "$MEM_THRESHOLD" ] && alert "Memory usage ${MEM}% exceeds ${MEM_THRESHOLD}%" || log "OK: Memory usage ${MEM}%"

while read -r use mount; do
  [[ -z "$use" ]] && continue
  use=${use%\%}
  [[ "$use" =~ ^[0-9]+$ ]] || continue
  [ "$use" -gt "$DISK_THRESHOLD" ] && alert "Disk usage on $mount is ${use}%" || log "OK: Disk usage on $mount ${use}%"
done <<< "$DISKS"

[ "$PROCS" -gt "$PROC_THRESHOLD" ] && alert "Running processes ${PROCS} exceeds ${PROC_THRESHOLD}" || log "OK: Running processes ${PROCS}"

log "System health check completed. Alerts: $ALERTS"

[ "$ALERTS" -gt 0 ] && exit 1
exit 0
