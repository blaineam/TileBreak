#!/bin/zsh
# Thin wrapper around the shared screenshot pipeline.
# See ../../_shared/update-screenshots.sh for full behavior and flags.
# Per-project config lives in .local-screenshots.conf next to the .xcodeproj.
exec "$(cd "$(dirname "$0")/../../_shared" && pwd)/update-screenshots.sh" "$@"
