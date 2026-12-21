# Base operating system
FROM ubuntu:24.04

# Install required tools
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    bash \
    coreutils \
    mawk && \
    rm -rf /var/lib/apt/lists/*

# Working directory
WORKDIR /app

# Copy Brain script
COPY brain.sh /app/brain.sh

# Configure shared data files
ENV DATA_DIR=/data
ENV HISTORY_FILE=/data/history.csv
ENV STATE_FILE=/data/state.json
ENV ALERTS_FILE=/data/alerts.log
ENV GUARD_FILE=/data/guard_alerts.log

# Run without root privileges
USER 1000:1000

# Start Brain
CMD ["bash", "/app/brain.sh"]