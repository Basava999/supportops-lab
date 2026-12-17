FROM python:3.12-slim

# Small set of diagnostic tools kept in the image on purpose: a support engineer
# needs ps/top/vmstat (procps), lsof and ss (iproute2) inside the container.
# stress-ng and libfaketime are used by scenarios 08 and 12.
RUN apt-get update \
 && apt-get install -y --no-install-recommends procps lsof iproute2 curl libfaketime stress-ng \
 && ln -sf "$(find /usr/lib -name libfaketime.so.1 | head -n1)" /usr/local/lib/libfaketime.so.1 \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY main.py oidc.py ./

# Run as an unprivileged user. /data is the audit-log volume.
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app \
 && mkdir -p /data && chown app:app /data
USER app

EXPOSE 8000
ENV PYTHONUNBUFFERED=1
# --no-access-log: the app writes its own structured JSON access log.
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--no-access-log"]
