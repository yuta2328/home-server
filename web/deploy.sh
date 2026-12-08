#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

host="${1:?usage: $0 user@host}"

rsync -av --filter=':- .gitignore' --exclude=deploy.sh ./ "$host:web/"
