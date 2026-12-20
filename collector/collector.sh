#!/bin/bash

# Determine the project directory
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# History file location
HISTORY_FILE="${HISTORY_FILE:-$PROJECT_DIR/data/history.csv}"

# Initialize the history file
initialize_history() {
    mkdir -p "$(dirname "$HISTORY_FILE")"

    if [ ! -s "$HISTORY_FILE" ]; then
        echo "timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count" > "$HISTORY_FILE"
    fi
}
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

get_disk_usage() {
    df -h / | awk 'NR == 2 {print $5}' | tr -d '%'
}
# Calculate network receive and transmit rates
get_network_usage() {
    local interface 
    local rx1 tx1 rx2 tx2
    local rx_rate tx_rate

 # Detect the default network interface
    interface=$(ip route show default | awk '{for(i=1; i<=NF; i++) if($i=="dev") {print $(i+1); exit}}')


    # Check if a network interface was found
    if [ -z "$interface" ]; then
        echo "NA NA"
        return
    fi


    # First reading
    read -r rx1 tx1 < <(awk '$1 == "enp0s3:" {print $2, $10}' /proc/net/dev)

    sleep 1

    # Second reading
    read -r rx2 tx2 < <(awk '$1 == "enp0s3:" {print $2, $10}' /proc/net/dev)

    # Calculate network rates
  
    rx_rate=$((rx2 - rx1))
    tx_rate=$((tx2 - tx1))
# Handle network counter resets
if [ "$rx_rate" -lt 0 ] || [ "$tx_rate" -lt 0 ]; then
    echo "NA NA"
    return
fi

    echo "$rx_rate $tx_rate"
}

get_load_average() {
    awk '{print $1}' /proc/loadavg
}

get_zombie_count() {
    ps -eo stat | awk '$1 ~ /^Z/ {count++} END {print count+0}'
}
while true; do
# Initialize the history file
initialize_history

# Collect system metrics
cpu=$(get_cpu_usage)
ram=$(get_ram_usage)
disk=$(get_disk_usage)
load=$(get_load_average)
zombies=$(get_zombie_count)

read -r network_rx network_tx < <(get_network_usage)

timestamp=$(date +%s)

# Display system metrics
echo "CPU Usage: $cpu%"
echo "RAM Usage: $ram%"
echo "Disk Usage: $disk%"
echo "Load Average: $load"
echo "Zombie Processes: $zombies"
echo "Network RX: $network_rx B/s"
echo "Network TX: $network_tx B/s"

# Save metrics to history file
echo "$timestamp,$cpu,$ram,$disk,$network_rx,$network_tx,$load,$zombies" >> "$HISTORY_FILE"
sleep 3 
done 