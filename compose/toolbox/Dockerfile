FROM ubuntu:24.04

# The "engineer / customer" shell. Everything a support engineer reaches for
# on a Linux box, in one place. Also used (via `docker run --net container:X`)
# to run tcpdump/iptables/tc inside another container's network namespace.
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      bash-completion ca-certificates curl wget jq less vim-tiny \
      dnsutils bind9-host netcat-openbsd tcpdump mtr-tiny iperf3 traceroute \
      iputils-ping iproute2 iptables nftables openssl \
      stress-ng procps psmisc lsof sysstat \
      wireguard-tools postgresql-client \
      python3 python3-jwt \
 && rm -rf /var/lib/apt/lists/*

# jwt-decode helper: prints JWT header + claims with human-readable times (scenario 12).
COPY jwt-decode /usr/local/bin/jwt-decode
RUN chmod +x /usr/local/bin/jwt-decode

WORKDIR /root
CMD ["sleep", "infinity"]
