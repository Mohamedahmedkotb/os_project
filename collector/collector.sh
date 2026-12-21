#!/bin/bash

# Determine the project directory
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"


HISTORY_FILE="${HISTORY_FILE:-$PROJECT_DIR/data/history.csv}"

DISK_PATH="${DISK_PATH:-/}"


initialize_history() {
    if ! mkdir -p "$(dirname "$HISTORY_FILE")"; then
        echo "ERROR: Cannot create history directory." >&2
        exit 1
    fi

    if [ ! -s "$HISTORY_FILE" ]; then
        if ! echo "timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count" > "$HISTORY_FILE"; then
            echo "ERROR: Cannot initialize history file." >&2
            exit 1
        fi
    fi

    if [ ! -w "$HISTORY_FILE" ]; then
        echo "ERROR: History file is not writable." >&2
        exit 1
    fi
}

get_cpu_usage() {
read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
total1=$((user + nice + system + idle + iowait + irq + softirq + steal))
idle1=$((idle + iowait))
sleep 1
read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
total2=$((user + nice + system + idle + iowait + irq + softirq + steal))
idle2=$((idle + iowait))

    total_diff=$((total2 - total1))
    idle_diff=$((idle2 - idle1))
    # Calculate busy CPU time
    busy_time=$((total_diff - idle_diff))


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
    df -P "$DISK_PATH" | awk 'NR == 2 {print $5}' | tr -d '%'
}

# Calculate network receive and transmit rates
get_network_usage() {
    local interface
    local rx1 tx1 rx2 tx2
    local time1 time2

    interface=$(ip route show default | awk '{for(i=1; i<=NF; i++) if($i=="dev") {print $(i+1); exit}}')

    if [ -z "$interface" ]; then
        echo "NA NA"
        return
    fi

    read -r time1 _ < /proc/uptime

    read -r rx1 tx1 < <(
        awk -v iface="$interface:" '$1 == iface {print $2, $10}' /proc/net/dev
    )

    sleep 1

    read -r time2 _ < /proc/uptime

    read -r rx2 tx2 < <(
        awk -v iface="$interface:" '$1 == iface {print $2, $10}' /proc/net/dev
    )

    if [[ ! "$rx1" =~ ^[0-9]+$ || ! "$tx1" =~ ^[0-9]+$ ||
          ! "$rx2" =~ ^[0-9]+$ || ! "$tx2" =~ ^[0-9]+$ ]]; then
        echo "NA NA"
        return
    fi

    if [ "$rx2" -lt "$rx1" ] || [ "$tx2" -lt "$tx1" ]; then
        echo "NA NA"
        return
    fi

    awk -v rx1="$rx1" -v rx2="$rx2" \
        -v tx1="$tx1" -v tx2="$tx2" \
        -v t1="$time1" -v t2="$time2" '
        BEGIN {
            elapsed = t2 - t1

            if (elapsed > 0)
                printf "%.0f %.0f\n", (rx2-rx1)/elapsed, (tx2-tx1)/elapsed
            else
                print "NA NA"
        }'
}

get_load_average() {
    awk '{print $1}' /proc/loadavg
}


get_zombie_count() {
    awk '
    BEGIN {
        count = 0
        checked = 0

        for (i = 1; i < ARGC; i++) {
            file = ARGV[i]

            while ((getline line < file) > 0) {
                if (line ~ /^State:/) {
                    split(line, fields)
                    checked++

                    if (fields[2] == "Z")
                        count++

                    break
                }
            }

            close(file)
        }

        if (checked > 0)
            print count
        else
            print "NA"

        exit
    }' /proc/[0-9]*/status
}

shutdown() {
    echo "Collector stopped safely."
    exit 0
}


trap shutdown SIGINT SIGTERM


initialize_history

while true; do

cpu=$(get_cpu_usage)
ram=$(get_ram_usage)
disk=$(get_disk_usage)
load=$(get_load_average)
zombies=$(get_zombie_count)

read -r network_rx network_tx < <(get_network_usage)

timestamp=$(date +%s)


echo "CPU Usage: $cpu%"
echo "RAM Usage: $ram%"
echo "Disk Usage: $disk%"
echo "Load Average: $load"
echo "Zombie Processes: $zombies"
echo "Network RX: $network_rx B/s"
echo "Network TX: $network_tx B/s"


if ! echo "$timestamp,$cpu,$ram,$disk,$network_rx,$network_tx,$load,$zombies" >> "$HISTORY_FILE"; then
    echo "ERROR: Cannot write metrics to history file." >&2
    exit 1
fi
sleep 3
done