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
if [[ "${1:-}" == configure-playwright ]]; then
  [[ "${RUNNER_ENVIRONMENT:-}" == github-hosted ]] || { echo "Requires a disposable GitHub runner" >&2; exit 1; }
  printf 'Dir::Etc::sourcelist "%s";\nDir::Etc::sourceparts "-";\nAcquire::Retries "3";\n' "$source_list" \
    | sudo tee /etc/apt/apt.conf.d/99openrc-playwright >/dev/null
  exit 0
fi
exec sudo apt-get -o Dir::Etc::sourcelist="$source_list" -o Dir::Etc::sourceparts=- \
  -o Acquire::Retries=3 -o Acquire::http::Timeout=30 -o Acquire::https::Timeout=30 "$@"
