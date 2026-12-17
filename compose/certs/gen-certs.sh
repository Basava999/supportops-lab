#!/usr/bin/env bash
# Lab PKI for nginx TLS. Runs inside the toolbox image, writes to the `certs` volume.
#
#   gen-certs.sh ensure    create CA + valid server cert only if missing (used at startup)
#   gen-certs.sh valid     issue a fresh valid cert for app.lab.internal (365 days)
#   gen-certs.sh expired   issue a cert that expired 30 days ago   (scenario 03 fault)
#   gen-certs.sh mismatch  issue a valid cert for the WRONG name   (scenario 03 variant)
#
# Keys live only in the Docker volume; nothing here is committed to git.
set -euo pipefail

CERTS=/certs
DB=$CERTS/ca-db
NAME=app.lab.internal
mode=${1:-ensure}

mkdir -p "$DB/newcerts"
[[ -f $DB/index.txt ]] || : >"$DB/index.txt"
[[ -f $DB/serial ]] || echo 1000 >"$DB/serial"

cat >"$DB/ca.cnf" <<EOF
[ ca ]
default_ca = labca
[ labca ]
dir              = $DB
database         = \$dir/index.txt
new_certs_dir    = \$dir/newcerts
serial           = \$dir/serial
default_md       = sha256
policy           = pol_any
unique_subject   = no
copy_extensions  = none
[ pol_any ]
commonName       = supplied
organizationName = optional
[ srv ]
basicConstraints       = CA:FALSE
keyUsage               = digitalSignature, keyEncipherment
extendedKeyUsage       = serverAuth
subjectAltName         = \$ENV::SAN
EOF

make_ca() {
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -subj "/O=SupportOps Lab/CN=SupportOps Lab Root CA" \
    -keyout "$CERTS/ca.key" -out "$CERTS/ca.crt" 2>/dev/null
  echo "created lab CA"
}

# issue <cn> <san> <startdate> <enddate>   (dates: YYYYMMDDHHMMSSZ)
issue() {
  local cn=$1 san=$2 start=$3 end=$4
  openssl req -newkey rsa:2048 -nodes -subj "/O=SupportOps Lab/CN=$cn" \
    -keyout "$CERTS/server.key.new" -out "$DB/server.csr" 2>/dev/null
  # `openssl ca` lets us set explicit start/end dates, which is how we mint an
  # already-expired certificate without faking the system clock.
  SAN=$san openssl ca -batch -notext -config "$DB/ca.cnf" -extensions srv \
    -cert "$CERTS/ca.crt" -keyfile "$CERTS/ca.key" \
    -startdate "$start" -enddate "$end" \
    -in "$DB/server.csr" -out "$CERTS/server.crt.new" 2>/dev/null
  mv "$CERTS/server.key.new" "$CERTS/server.key"
  mv "$CERTS/server.crt.new" "$CERTS/server.crt"
  chmod 644 "$CERTS/server.crt" "$CERTS/ca.crt"
  chmod 640 "$CERTS/server.key"
  openssl x509 -in "$CERTS/server.crt" -noout -subject -dates -ext subjectAltName
}

ts() { date -u -d "$1" +%Y%m%d%H%M%SZ; }

[[ -f $CERTS/ca.crt && -f $CERTS/ca.key ]] || make_ca

case "$mode" in
  ensure)
    if [[ -f $CERTS/server.crt ]]; then
      echo "server cert already present; leaving it alone"
    else
      issue "$NAME" "DNS:$NAME,DNS:lb.lab.internal" "$(ts '-1 hour')" "$(ts '+365 days')"
    fi
    ;;
  valid)
    issue "$NAME" "DNS:$NAME,DNS:lb.lab.internal" "$(ts '-1 hour')" "$(ts '+365 days')"
    ;;
  expired)
    issue "$NAME" "DNS:$NAME,DNS:lb.lab.internal" "$(ts '-395 days')" "$(ts '-30 days')"
    ;;
  mismatch)
    issue "legacy.example.com" "DNS:legacy.example.com" "$(ts '-1 hour')" "$(ts '+365 days')"
    ;;
  *)
    echo "usage: $0 {ensure|valid|expired|mismatch}" >&2
    exit 2
    ;;
esac
