# Base operating system
FROM ubuntu:24.04

# Install required system monitoring tools
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
    bash \
    coreutils \
    procps \
    iproute2 \
    mawk && \
    rm -rf /var/lib/apt/lists/*

# Set the working directory
WORKDIR /app

# Copy the collector script
COPY collector.sh /app/collector.sh

# Configure monitoring paths
ENV HISTORY_FILE=/data/history.csv
ENV DISK_PATH=/data

# Run without root privileges
USER 1000:1000

# Start the collector
CMD ["bash", "/app/collector.sh"]