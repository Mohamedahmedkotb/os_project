#!/bin/bash

export LC_ALL=C

# Project directory and data files
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

DATA_DIR="${DATA_DIR:-$PROJECT_DIR/data}"
HISTORY_FILE="${HISTORY_FILE:-$DATA_DIR/history.csv}"
STATE_FILE="${STATE_FILE:-$DATA_DIR/state.json}"
ALERTS_FILE="${ALERTS_FILE:-$DATA_DIR/alerts.log}"
GUARD_FILE="${GUARD_FILE:-$DATA_DIR/guard_alerts.log}"
VISITS_FILE="${VISITS_FILE:-$DATA_DIR/dashboard_visits.log}"
PASSIVE_WINDOW="${PASSIVE_WINDOW:-30}"

# Configurable thresholds
CPU_THRESHOLD="${CPU_THRESHOLD:-40}"
RAM_THRESHOLD="${RAM_THRESHOLD:-85}"
DISK_THRESHOLD="${DISK_THRESHOLD:-75}"
LOAD_THRESHOLD="${LOAD_THRESHOLD:-1.0}"
ZOMBIE_THRESHOLD="${ZOMBIE_THRESHOLD:-1}"

# Sleeping conditions
SLEEP_CPU="${SLEEP_CPU:-5}"
SLEEP_NETWORK="${SLEEP_NETWORK:-1000}"
SLEEP_DURATION="${SLEEP_DURATION:-300}"

# Analysis settings (seconds)
BASELINE_WINDOW=3600
TREND_WINDOW=300
PREDICTION_TIME=1800
GUARD_WINDOW=300
MAX_DATA_AGE=30
MAX_SAMPLE_GAP=20
INTERVAL=5

EXPECTED_HEADER="timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count"

previous_alert=""

# Initialize output files
initialize_brain() {
    mkdir -p "$DATA_DIR" "$(dirname "$STATE_FILE")" \
        "$(dirname "$ALERTS_FILE")" || exit 1

    touch "$ALERTS_FILE" || exit 1
}

# Read the latest complete measurement
read_latest_metrics() {

    if [ ! -r "$HISTORY_FILE" ] || [ ! -s "$HISTORY_FILE" ]; then
        return 1
    fi

    if [ "$(head -n 1 "$HISTORY_FILE")" != "$EXPECTED_HEADER" ]; then
        return 1
    fi

    latest_row=$(tail -n 1 "$HISTORY_FILE")

    IFS=',' read -r timestamp cpu ram disk \
        network_rx network_tx load zombies <<< "$latest_row"
}

# Validate the latest measurement
validate_metrics() {

    awk -F, '
    function number(value) {
        return value ~ /^[0-9]+([.][0-9]+)?$/
    }

    function integer(value) {
        return value ~ /^[0-9]+$/
    }

    NF != 8 { exit 1 }

    {
        if (!integer($1))
            exit 1

        for (i = 2; i <= 4; i++) {
            if (!number($i) || $i > 100)
                exit 1
        }

        for (i = 5; i <= 6; i++) {
            if ($i != "NA" && !integer($i))
                exit 1
        }

        if (!number($7))
            exit 1

        if ($8 != "NA" && !integer($8))
            exit 1
    }
    ' <<< "$latest_row" || return 1

    now=$(date +%s)

    if (( timestamp > now || now - timestamp > MAX_DATA_AGE )); then
        return 1
    fi

    return 0
}

# Learn normal behavior from the previous hour
calculate_baseline() {

    awk -F, \
        -v now="$now" \
        -v window="$BASELINE_WINDOW" '

    function number(value) {
        return value ~ /^[0-9]+([.][0-9]+)?$/
    }

    NR > 1 && NF == 8 &&
    $1 ~ /^[0-9]+$/ &&
    $1 >= now-window && $1 <= now {

        if (!number($2) || $2 > 100 ||
            !number($3) || $3 > 100 ||
            !number($4) || $4 > 100 ||
            !number($7))
            next

        cpu_sum += $2
        ram_sum += $3
        disk_sum += $4
        load_sum += $7

        count++
    }

    END {
        if (count > 0) {
            printf "%.2f %.2f %.2f %.2f %d\n",
                cpu_sum/count,
                ram_sum/count,
                disk_sum/count,
                load_sum/count,
                count
        }
        else {
            print "NA NA NA NA 0"
        }
    }
    ' "$HISTORY_FILE"
}

# Predict future measurements using linear trends
predict_metrics() {

    awk -F, \
        -v now="$now" \
        -v window="$TREND_WINDOW" \
        -v future="$PREDICTION_TIME" '

    function number(value) {
        return value ~ /^[0-9]+([.][0-9]+)?$/
    }

    function clamp(value, maximum) {
        if (value < 0)
            return 0

        if (maximum > 0 && value > maximum)
            return maximum

        return value
    }

    NR > 1 && NF == 8 &&
    $1 ~ /^[0-9]+$/ &&
    $1 >= now-window && $1 <= now {

        if (!number($2) || $2 > 100 ||
            !number($3) || $3 > 100 ||
            !number($4) || $4 > 100 ||
            !number($7))
            next

        if (count > 0 && $1 <= last_time)
            next

        if (count == 0)
            first_time = $1

        x = $1 - first_time

        values[1] = $2
        values[2] = $3
        values[3] = $4
        values[4] = $7

        sum_x += x
        sum_x2 += x*x

        for (i = 1; i <= 4; i++) {
            sum_y[i] += values[i]
            sum_xy[i] += x*values[i]
        }

        last_time = $1
        count++
    }

    END {

        # Require enough measurements and observation time
        if (count < 10 || last_time-first_time < 120) {
            print "NA NA NA NA"
            exit
        }

        denominator = count*sum_x2 - sum_x*sum_x

        if (denominator <= 0) {
            print "NA NA NA NA"
            exit
        }

        for (i = 1; i <= 4; i++) {

         slope = (count*sum_xy[i] - sum_x*sum_y[i]) / denominator

intercept = (sum_y[i] - slope*sum_x) / count

prediction = intercept + slope*(now-first_time+future)

            maximum = (i == 4 ? 0 : 100)

            result[i] = clamp(prediction, maximum)
        }

        printf "%.2f %.2f %.2f %.2f\n",
            result[1], result[2],
            result[3], result[4]
    }
    ' "$HISTORY_FILE"
}

# Compare two numerical values
greater_equal() {

    awk -v a="$1" -v b="$2" '
    BEGIN {
        exit !(a != "NA" && a+0 >= b+0)
    }'
}

# Check whether current usage is above its historical average
above_baseline() {

    awk -v current="$1" -v average="$2" -v margin="$3" '
    BEGIN {
        exit !(average != "NA" &&
               current+0 > average+margin)
    }'
}

# The web server records the actual TCP peer, never a forwarded header.
# Host networking lets hostname -I identify this VM's own interface addresses.
check_remote_visit() {
    [ -s "$VISITS_FILE" ] || return 1
    local local_addresses
    local_addresses="$(hostname -I)" || return 1
    [ -n "$local_addresses" ] || return 1
    awk -F'|' -v now="$now" -v window="$PASSIVE_WINDOW" \
        -v addresses="$local_addresses" '
    BEGIN {
        n = split(addresses, local_ips, /[[:space:]]+/)
        for (i = 1; i <= n; i++) own[local_ips[i]] = 1
    }
    NF == 3 && $1 ~ /^[0-9]+([.][0-9]+)?$/ &&
    $1 >= now-window && $1 <= now && $3 == "200" &&
    $2 !~ /^127[.]/ && $2 != "::1" && !own[$2] { found = 1 }
    END { exit !found }
    ' "$VISITS_FILE"
}

# Check recent security alerts
check_guard() {

    if [ ! -s "$GUARD_FILE" ]; then
        return 1
    fi

    awk -F'|' \
        -v now="$now" \
        -v window="$GUARD_WINDOW" '

    $1 ~ /^[0-9]+$/ &&
    $1 >= now-window && $1 <= now {
        found = 1
    }

    END {
        exit !found
    }
    ' "$GUARD_FILE"
}

# Check whether the system has been inactive continuously
check_sleeping() {

    awk -F, \
        -v now="$now" \
        -v duration="$SLEEP_DURATION" \
        -v cpu_limit="$SLEEP_CPU" \
        -v net_limit="$SLEEP_NETWORK" \
        -v max_gap="$MAX_SAMPLE_GAP" '

    NR > 1 && NF == 8 &&
    $1 ~ /^[0-9]+$/ &&
    $1 >= now-duration-max_gap && $1 <= now {

        if ($2 !~ /^[0-9]+([.][0-9]+)?$/ ||
            $5 !~ /^[0-9]+$/ ||
            $6 !~ /^[0-9]+$/) {

            start = 0
            previous = 0
            next
        }

        if ($2 < cpu_limit &&
            $5 < net_limit &&
            $6 < net_limit) {

            if (start == 0 ||
                $1-previous > max_gap ||
                $1 <= previous)
                start = $1

            previous = $1
        }
        else {
            start = 0
            previous = 0
        }
    }

    END {
        exit !(start > 0 &&
               previous-start >= duration &&
               now-previous <= max_gap)
    }
    ' "$HISTORY_FILE"
}

# Determine the current mood
determine_mood() {

    mood="Happy"
    reason="System measurements are within normal limits."
    alert_code=""

    if check_guard; then

        mood="Scared"
        reason="A recent security event was detected."
        alert_code="SECURITY"

    elif check_remote_visit; then

        mood="Passive"
        reason="Another device recently accessed the dashboard."

    elif greater_equal "$disk" "$DISK_THRESHOLD"; then

        mood="Hungry"
        reason="Disk usage reached ${disk}%."
        alert_code="DISK"

    elif greater_equal "$cpu" "$CPU_THRESHOLD" ||
         greater_equal "$load" "$LOAD_THRESHOLD" ||
         greater_equal "$ram" "$RAM_THRESHOLD"; then

        mood="Tired"
        reason="High resource usage: CPU ${cpu}%, RAM ${ram}%, load ${load}."
        alert_code="RESOURCES"

    elif greater_equal "$predicted_disk" "$DISK_THRESHOLD" &&
         above_baseline "$disk" "$average_disk" 0.5; then

        mood="Worried"
        reason="Disk usage may reach ${predicted_disk}% within 30 minutes."
        alert_code="PREDICT_DISK"

    elif greater_equal "$predicted_cpu" "$CPU_THRESHOLD" &&
         above_baseline "$cpu" "$average_cpu" 5; then

        mood="Worried"
        reason="CPU usage may reach ${predicted_cpu}% within 30 minutes."
        alert_code="PREDICT_CPU"

    elif greater_equal "$predicted_ram" "$RAM_THRESHOLD" &&
         above_baseline "$ram" "$average_ram" 2; then

        mood="Worried"
        reason="RAM usage may reach ${predicted_ram}% within 30 minutes."
        alert_code="PREDICT_RAM"

    elif greater_equal "$predicted_load" "$LOAD_THRESHOLD" &&
         above_baseline "$load" "$average_load" 0.2; then

        mood="Worried"
        reason="Load average may reach ${predicted_load} within 30 minutes."
        alert_code="PREDICT_LOAD"

    elif check_sleeping; then

        mood="Sleeping"
        reason="CPU and network activity have remained low for five minutes."

    fi

    if [ "$network_rx" = "NA" ] ||
       [ "$network_tx" = "NA" ] ||
       [ "$zombies" = "NA" ]; then

        reason="$reason Some measurements are unavailable."
    fi
}

# Convert unavailable measurements to JSON null
json_number() {

    if [ "$1" = "NA" ]; then
        printf 'null'
    else
        printf '%s' "$1"
    fi
}

# Generate the state file for the web interface
write_state() {

    local temporary_file

    temporary_file=$(mktemp "${STATE_FILE}.XXXXXX") || return 1

    if ! cat > "$temporary_file" <<EOF
{
    "status": "active",
    "timestamp": $now,
    "measurement_timestamp": $timestamp,
    "mood": "$mood",
    "reason": "$reason",
    "metrics": {
        "cpu_percent": $cpu,
        "ram_percent": $ram,
        "disk_percent": $disk,
        "network_rx": $(json_number "$network_rx"),
        "network_tx": $(json_number "$network_tx"),
        "load_avg": $load,
        "zombie_count": $(json_number "$zombies")
    },
    "baseline": {
        "cpu_percent": $(json_number "$average_cpu"),
        "ram_percent": $(json_number "$average_ram"),
        "disk_percent": $(json_number "$average_disk"),
        "load_avg": $(json_number "$average_load"),
        "samples": $baseline_samples
    },
    "prediction": {
        "minutes": 30,
        "cpu_percent": $(json_number "$predicted_cpu"),
        "ram_percent": $(json_number "$predicted_ram"),
        "disk_percent": $(json_number "$predicted_disk"),
        "load_avg": $(json_number "$predicted_load")
    }
}
EOF
    then
        rm -f "$temporary_file"
        return 1
    fi

    chmod 644 "$temporary_file" &&
        mv -f "$temporary_file" "$STATE_FILE"
}

# Publish a waiting state when data is unavailable
write_waiting_state() {

    local temporary_file

    temporary_file=$(mktemp "${STATE_FILE}.XXXXXX") || return 1

    cat > "$temporary_file" <<EOF
{
    "status": "waiting",
    "timestamp": $(date +%s),
    "mood": null,
    "reason": "Waiting for valid and recent Senses measurements.",
    "metrics": null,
    "baseline": null,
    "prediction": null
}
EOF

    chmod 644 "$temporary_file" &&
        mv -f "$temporary_file" "$STATE_FILE"
}

# Record alerts only when the alert condition changes
record_alert() {

    if [ -n "$alert_code" ] &&
       [ "$alert_code" != "$previous_alert" ]; then

        printf '%s|%s|%s\n' \
            "$now" "$mood" "$reason" >> "$ALERTS_FILE" ||
            return 1
    fi

    previous_alert="$alert_code"
}

# Display Brain results in the terminal
display_results() {

    echo "----------------------------------------"
    echo "Time: $(date)"
    echo "Current CPU: $cpu%"
    echo "Current RAM: $ram%"
    echo "Current Disk: $disk%"
    echo "Current Load: $load"

    echo "Baseline samples: $baseline_samples"
    echo "Average CPU: $average_cpu%"
    echo "Average RAM: $average_ram%"
    echo "Average Disk: $average_disk%"
    echo "Average Load: $average_load"

    echo "Prediction for the next 30 minutes:"
    echo "Predicted CPU: $predicted_cpu%"
    echo "Predicted RAM: $predicted_ram%"
    echo "Predicted Disk: $predicted_disk%"
    echo "Predicted Load: $predicted_load"

    echo "Mood: $mood"
    echo "Reason: $reason"
    echo "----------------------------------------"
}

# Safe shutdown
shutdown() {

    echo "Brain stopped safely."
    exit 0
}

trap shutdown SIGINT SIGTERM

# Start Brain
initialize_brain

echo "SysPet Brain started."

while true; do

    if read_latest_metrics && validate_metrics; then

        read -r average_cpu average_ram average_disk \
            average_load baseline_samples < <(calculate_baseline)

        read -r predicted_cpu predicted_ram predicted_disk \
            predicted_load < <(predict_metrics)

        determine_mood

        if ! write_state; then
            echo "ERROR: Cannot write state file." >&2
            exit 1
        fi

        if ! record_alert; then
            echo "ERROR: Cannot write alert file." >&2
            exit 1
        fi

        display_results

    else

        echo "Waiting for valid Senses measurements..."

        if ! write_waiting_state; then
            echo "ERROR: Cannot write waiting state." >&2
            exit 1
        fi

    fi

    sleep "$INTERVAL"

done