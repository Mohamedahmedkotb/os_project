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