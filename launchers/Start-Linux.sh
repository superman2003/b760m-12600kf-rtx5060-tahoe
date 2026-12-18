#!/bin/sh
set -eu
cd -P "$(dirname "$0")"
exec ./tahoe-kit-linux -interactive
