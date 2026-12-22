## Bug 1: Collector Did Not Stop Inside Docker

**Component:** Senses — Collector

**Reported and fixed by:** Mohamed Ahmed Kotb

### Problem

During the first Docker container test, pressing Ctrl+C did not stop the Collector. The program continued collecting system metrics and writing them to the history file.

### Investigation

The Collector was running continuously using a Bash while loop. It did not have an explicit signal handler for SIGINT or SIGTERM. The exact reason why the original interrupt did not terminate the process was not confirmed.

### Solution

A shutdown function was added to terminate the Collector cleanly. The Bash trap command was used to register the function for SIGINT and SIGTERM.

### Testing

The modified script passed the Bash syntax check. Ctrl+C successfully stopped the Collector during local execution. After rebuilding the Docker image, Ctrl+C also stopped the Docker container successfully.

A separate SIGTERM test was performed using docker stop. The container displayed "Collector stopped safely." and terminated with exit code 0.

### Result

The Collector now handles both tested termination signals successfully.

**Supporting evidence:** `evidence/collector-shutdown-test.txt`

### Lesson Learned

Long-running scripts should explicitly handle termination signals, especially when deployed inside Docker containers.

## Bug 2 — AppArmor Warnings During Zombie Monitoring

**Problem:**

While testing the collector inside Docker, repeated AppArmor permission-denied messages appeared in the Ubuntu kernel logs.

**Investigation:**

We inspected the kernel logs and found repeated ptrace access denials associated with the `ps` command under Docker's default AppArmor profile.

The original zombie monitoring function used `ps -eo stat` to retrieve process states.

**Solution:**

We replaced the `ps` command with direct access to `/proc/[0-9]*/status` using AWK.

The improved implementation handles unavailable process files and returns `NA` if no process states can be inspected.

We preserved Docker's existing security restrictions, including non-root execution, a read-only root filesystem, dropped capabilities, and no-new-privileges.

**Testing:**

- Bash syntax validation passed.
- Local zombie detection and recovery passed.
- Docker image rebuilding succeeded.
- A temporary zombie process was created on the Ubuntu host.
- The Docker collector successfully recorded the transition from 0 to 1 and back to 0.
- No matching AppArmor denial messages were found during the final verification period.

**Evidence:**

`evidence/zombie-monitoring-test.csv`

**Status:** Resolved in the tested environment.

**Lesson learned:**

Direct access to Linux process information can avoid unnecessary permission conflicts while maintaining container security.
## Bug 3 — Empty Brain Prediction Values

**Component:** Brain

**Problem:** Brain successfully read system measurements and calculated historical averages, but the predicted values were empty.

**Investigation:** The problem was traced to multiline arithmetic expressions inside the AWK prediction function.

**Solution:** The affected slope, intercept and prediction expressions were rewritten as single-line expressions.

**Testing:** Brain was restarted and successfully produced numerical predictions for CPU, RAM, disk usage and load average. Prediction calculation was subsequently exercised inside Docker.

**Status:** Resolved in the tested environment.

**Lesson learned:** AWK syntax and command output must be verified independently of Bash syntax validation.