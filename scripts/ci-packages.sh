#!/bin/bash
# Installs Ubuntu packages on a GitHub runner: scripts/ci-packages.sh PACKAGE...
# The runner's mirror (azure.archive.ubuntu.com) is at times as slow as 50 KB/s, and apt does not see that as a failure. So a download that
# takes more than LIMIT seconds goes on from Ubuntu's own mirror (then back, and again); what was downloaded is kept.
# The arm64 runners have no mirror list: there it only tries again.
set -eu
mirrors=${MIRRORS:-/etc/apt/apt-mirrors.txt} limit=${LIMIT:-120}
apt() { sudo timeout -k 10 "$1" apt-get -o Acquire::Retries=3 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 "${@:2}"; }
runner=$(cat "$mirrors" 2>/dev/null || true)
for try in 1 2 3 4; do
  [ $try != 4 ] || limit=0   # no limit but the job's
  if apt "$limit" update && apt "$limit" install -y --download-only "$@"; then
    apt 0 install -y "$@"
    exit
  fi
  echo "::warning::ci-packages.sh: try $try failed or took more than $limit s"
  [ -n "$runner" ] || continue
  if [ $((try % 2)) = 1 ]; then echo "http://archive.ubuntu.com/ubuntu/"; else echo "$runner"; fi | sudo tee "$mirrors"
done
exit 1
