#!/bin/bash
# Calculate overall CPU usage
get_cpu_usage() {
read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
total1=$((user + nice + system + idle + iowait + irq + softirq + steal))
idle1=$((idle + iowait))
sleep 1 
read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
total2=$((user + nice + system + idle + iowait + irq + softirq + steal))
idle2=$((idle + iowait))
  # Calculate time differences
    total_diff=$((total2 - total1))
    idle_diff=$((idle2 - idle1))
    # Calculate busy CPU time
    busy_time=$((total_diff - idle_diff))

# Calculate CPU usage percentage
    awk -v busy="$busy_time" -v total="$total_diff" \
        'BEGIN {
            if (total > 0)
                printf "%.2f\n", busy / total * 100
            else
                print "0.00"
        }'


}
get_ram_usage(){
free -m | awk '/^Mem:/ {printf "%.2f\n", ($2 - $7) / $2 * 100}'

}
echo "CPU Usage: $(get_cpu_usage)%"
echo "RAM Usage: $(get_ram_usage)%"


