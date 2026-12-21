# Senses — Technical Decisions

## Decision 1: System Monitoring Method

**Options:** External monitoring libraries or native Linux utilities.

**Chosen approach:** Bash with native Linux utilities and the /proc filesystem.

**Reason:** This approach provides direct access to operating system information, reduces external dependencies and demonstrates operating system concepts.

## Decision 2: History Storage Format

**Options:** CSV, JSON or a database.

**Chosen approach:** CSV.

**Reason:** CSV is lightweight, human-readable and easy to process using Bash, AWK and JavaScript. It allows the collector, Brain and Face components to share a consistent data format.

## Decision 3: CPU Usage Calculation

**Options:** Using top or calculating CPU usage from /proc/stat.

**Chosen approach:** Calculate the difference between two readings of /proc/stat.

**Reason:** This provides an overall CPU utilization percentage based on changes in total and idle CPU time.

## Decision 4: Memory Usage Calculation

**Options:** Calculate usage using free memory or available memory.

**Chosen approach:** Calculate usage using available memory.

**Reason:** Linux uses memory for caching. Available memory provides a better estimate of how much memory can be used by applications without swapping.

## Decision 5: Alternative to Temperature Monitoring

**Options:** Temperature monitoring or zombie process monitoring.

**Chosen approach:** Zombie process monitoring.

**Reason:** Physical temperature sensors may not be accessible inside a virtual machine. Zombie processes provide an alternative operating system health indicator.

## Decision 6: Network Interface Detection

**Options:** Hardcode the network interface name or detect it automatically.

**Chosen approach:** Detect the default network interface using the routing table.

**Reason:** Network interface names differ between computers. Automatic detection improves portability.

## Decision 7: Network Rate Calculation

**Options:** Assume a fixed one-second measurement interval or measure actual elapsed time.

**Chosen approach:** Measure elapsed time using /proc/uptime.

**Reason:** Operating system scheduling may delay execution. Measuring elapsed time improves network rate accuracy.

## Decision 8: Container Security

**Options:** Run a privileged container or use restricted permissions.

**Chosen approach:** Run a non-root container with a read-only root filesystem, dropped capabilities and restricted privilege escalation.

**Reason:** The collector only needs to read system information and write to a dedicated mounted data directory. Unnecessary privileges increase security risks.

## Decision 9: History File Failure Handling

**Options:** Continue collecting when logging fails or terminate with an error.

**Chosen approach:** Terminate with an error message and exit code 1.

**Reason:** Brain depends on recorded history. Continuing without saving measurements could hide failures and produce incomplete historical data.

## Decision 10: Mood Threshold Selection

**Options:** Use fixed general-purpose thresholds or thresholds calibrated using experiments.

**Chosen approach:** Use provisional, experiment-based demonstration thresholds.

**Reason:** Thresholds based on observed system behavior allow safe and reproducible mood demonstrations inside the virtual machine. These settings can be adjusted for other environments.