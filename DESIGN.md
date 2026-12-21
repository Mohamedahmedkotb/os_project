## Senses — System Monitoring

**Responsible member:** Mohamed Ahmed Kotb

### Implementation

The Senses component is implemented using Bash and standard Linux system monitoring utilities. It continuously collects system metrics and stores them in a CSV history file shared with the other SysPet components.

### Collected Metrics

| Metric | Data Source | Unit |
|---|---|---|
| CPU usage | /proc/stat | Percentage |
| RAM usage | free -m | Percentage |
| Disk usage | df -P | Percentage |
| Network RX | /proc/net/dev | Bytes per second |
| Network TX | /proc/net/dev | Bytes per second |
| Load average | /proc/loadavg | One-minute load average |
| Zombie processes | /proc/[PID]/status | Process count |

Zombie process count is used as an alternative to temperature monitoring because the project runs inside a virtual machine.

### History File Format

File location: `data/history.csv`

Format: CSV (Comma-Separated Values).

Column order:

```text
timestamp,cpu_percent,ram_percent,disk_percent,network_rx,network_tx,load_avg,zombie_count
```

The timestamp is recorded in Unix seconds. Measurements are normally recorded approximately every five to six seconds.

Unavailable network measurements are represented by `NA`, rather than zero, to distinguish measurement failures from inactivity.

### Reliability and Error Handling

- Automatic detection of the default network interface.
- Network rate calculation using measured elapsed time.
- Detection of invalid network counters and counter resets.
- History directory and file initialization.
- Detection of history file write failures.
- Safe termination using SIGINT and SIGTERM.

### Docker Configuration

The collector runs inside an Ubuntu 24.04 container using a non-root user, a read-only container filesystem, dropped Linux capabilities and restricted privilege escalation.

Host networking and host PID visibility allow the collector to monitor the Ubuntu host environment. A writable mounted data directory provides persistent CSV storage.

### Known Limitations

- Sampling intervals may increase when the system is under heavy load.
- Network timing is approximate because timestamps and counters are read separately.
- Disk usage inside Docker represents the filesystem containing the mounted data directory.
- Zombie process counts may be incomplete if some process information is inaccessible.

### Testing

The collector was tested locally and inside Docker using CPU, memory, disk, network and zombie process experiments. History file failures and safe shutdown behavior were also tested.

Testing results are stored in the `evidence/` directory.
## Initial Mood Thresholds

The initial thresholds are based on recorded baseline measurements and controlled stress experiments performed on the Ubuntu virtual machine.

| Mood | Trigger |
|---|---|
| Happy | No other mood conditions are active |
| Tired | CPU usage >= 40% or one-minute load average >= 1.0 |
| Hungry | Disk usage >= 49% |
| Feverish | Zombie process count >= 1 |
| Scared | A security event is reported by Guard Dog |
| Worried | Brain predicts a resource threshold will be exceeded within the next 30 minutes |
| Sleeping | CPU usage < 5% and network RX and TX are both below 1000 B/s continuously for five minutes |

These thresholds are provisional demonstration settings calibrated to the tested virtual machine. They should be configurable for different environments and reviewed after integrated testing.