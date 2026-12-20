FROM alpine:3.20

RUN apk add --no-cache bash coreutils iproute2 procps \
  && addgroup -S syspet \
  && adduser -S -G syspet -h /home/syspet syspet \
  && mkdir -p /shared /baselines \
  && chown syspet:syspet /shared

COPY guard.sh /usr/local/bin/guard.sh
RUN chmod 0755 /usr/local/bin/guard.sh

USER syspet
ENTRYPOINT ["/usr/local/bin/guard.sh"]
