#!/bin/bash
# Checks the driver on a temporary window. Leave the mouse and keyboard alone for a moment when
# asked: opening a pop-up menu waits until the user pauses.
set -eu
cd "$(dirname "$0")/.."
out=$(mktemp -d)
pid=
trap 'if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi; rm -rf "$out"' EXIT
swiftc Bench/Fixture.swift -o "$out/fixture" & build=$!
swiftc -j 4 Sources/MacControl/*.swift Bench/Probe.swift -o "$out/probe"
wait "$build"
status=0
for mode in window sheet; do
  echo "== $mode"
  "$out/fixture" "$mode" & pid=$!
  sleep 1
  "$out/probe" "$pid" "$mode" || status=1
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  pid=
done
exit "$status"
