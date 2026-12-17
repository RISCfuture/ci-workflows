#!/usr/bin/env bash
# Runs swift-package.yml's "Derive legs" step against manifest fixtures and checks the legs it
# emits. Needs bash, jq and yq.

set -euo pipefail

workflow="$(dirname "$0")/../.github/workflows/swift-package.yml"
script=$(yq -r '.jobs.plan.steps[] | select(.id == "matrix") | .run' "$workflow")
failures=0

# derive TOOLS MACOS LINUX [LINUX_MINIMUM]: prints the step's outputs for a manifest with that tools-version and
# minimum macOS ("" for a manifest that declares no macOS platform).
derive() {
  local tools=$1 macos=$2 linux=$3 linux_minimum=${4:-} temp
  temp=$(mktemp -d)
  jq -n --arg tools "$tools" --arg macos "$macos" '{
    toolsVersion: {_version: $tools},
    platforms: (if $macos == "" then [] else [{platformName: "macos", version: $macos}] end)
  }' > "$temp/package.json"
  local status=0
  RUNNER_TEMP=$temp GITHUB_OUTPUT=$temp/output LINUX=$linux LINUX_MINIMUM=$linux_minimum bash -c "$script" || status=$?
  cat "$temp/output" 2> /dev/null || true
  rm -rf "$temp"
  return "$status"
}

expect() {
  local description=$1 expected=$2 actual=$3
  if [[ $actual == "$expected" ]]; then
    echo "ok - $description"
  else
    echo "not ok - $description"
    diff <(echo "$expected") <(echo "$actual") | sed 's/^/    /'
    failures=$((failures + 1))
  fi
}

expect "6.2 on macOS 13 runs every toolchain, plus macos-15" \
  'macos=[{"os":"macos-26","xcode":"26.3","route":""},{"os":"macos-15","xcode":"26.3","route":""},{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]
linux=["swift:6.2-noble","swift:6.3-noble","swift:6.4-noble","swift:6.4-resolute"]' \
  "$(derive 6.2.0 13.0 test)"

expect "6.2 on macOS 15 still runs on macos-15" \
  'macos=[{"os":"macos-26","xcode":"26.3","route":""},{"os":"macos-15","xcode":"26.3","route":""},{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]' \
  "$(derive 6.2.0 15.0 test | head -1)"

expect "6.2 on macOS 26 skips macos-15" \
  'macos=[{"os":"macos-26","xcode":"26.3","route":""},{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]' \
  "$(derive 6.2.0 26.0 test | head -1)"

expect "6.3 drops Swift 6.2 everywhere" \
  'macos=[{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]
linux=["swift:6.3-noble","swift:6.4-noble","swift:6.4-resolute"]' \
  "$(derive 6.3.0 15.0 test)"

expect "macOS 27 runs only Xcode 27, on the macOS 27 pool" \
  'macos=[{"os":"macos-27","xcode":"27","route":"macos-27"}]
linux=["swift:6.4-noble","swift:6.4-resolute"]' \
  "$(derive 6.4.0 27.0 test)"

expect "no macOS platform counts as the oldest macOS" \
  'macos=[{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]' \
  "$(derive 6.3.0 "" test | head -1)"

expect "linux none emits no Linux legs" \
  'linux=[]' \
  "$(derive 6.4.0 15.0 none | tail -1)"

expect "linux-minimum-swift drops older Linux toolchains only" \
  'macos=[{"os":"macos-26","xcode":"26.3","route":""},{"os":"macos-26","xcode":"26.6","route":""},{"os":"macos-26","xcode":"27","route":"xcode-27"}]
linux=["swift:6.3-noble","swift:6.4-noble","swift:6.4-resolute"]' \
  "$(derive 6.2.0 26.0 test 6.3)"

if derive 6.5.0 15.0 test > /dev/null 2>&1; then
  echo "not ok - a tools-version newer than every toolchain fails"
  failures=$((failures + 1))
else
  echo "ok - a tools-version newer than every toolchain fails"
fi

exit $((failures > 0))
