#!/usr/bin/env bash
# CI needs only Ubuntu packages. Do not refresh unrelated runner vendor feeds.
set -euo pipefail
source_list=/etc/apt/sources.list.d/ubuntu.sources
if [[ ! -s "$source_list" ]]; then
  source_list=/etc/apt/sources.list
  grep -Eq '^[[:space:]]*deb[[:space:]]' "$source_list" || {
    echo "Ubuntu package sources missing on runner" >&2
    exit 1
  }
fi
exec sudo apt-get -o Dir::Etc::sourcelist="$source_list" -o Dir::Etc::sourceparts=- \
  -o Acquire::Retries=3 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 "$@"
