#!/bin/bash
set -u
cd -P -- "$(dirname -- "$0")" || exit 1
exec /bin/bash ./start.command --lean --samples 7 --interval 5 "$@"
