#!/usr/bin/env bash
# Prints the change list of a fork release: release_changes.sh <previous sha> <this sha>
# Upstream merges are expanded into the upstream commits that matter on Windows and Android.
set -euo pipefail
range="$1..$2"

own=$(git log --first-parent --format='%s' "$range" |
  sed -E "/^CI:/d; /^Merge .*upstream\/master/d; s/^/- /")

upstream=$(git log --first-parent --merges --format='%H %s' "$range" |
  { grep 'upstream/master' || true; } |
  while read -r merge _; do
    git log --no-merges --format='%s' "$merge^1..$merge^2"
  done)

shown=$(sed -E \
  -e '/^(docs?|ci|test|tests|chore|build|deps|i18n|refactor|style)(\([^)]*\))?!?:/Id' \
  -e '/^[a-z]+\((ci|docker|linux|macos|ios|wayland|x11|web|agents|docs|i18n)\)!?:/Id' \
  -e '/^[0-9.]+$/d; /^(PR template|dump build|Update .*\.rs|Fix typos)/Id' \
  -e 's/ \(#[0-9]+\)//g; s/^(fix|feat|perf|revert)(\(([^)]*)\))?!?: */\3: /; s/^: //' \
  -e '/^$/d; s/^(.)/- \U\1/' <<< "$upstream")

if [ -z "$own$upstream" ]; then
  echo "- Rebuild, no app changes"
  exit
fi
if [ -n "$own" ]; then
  echo "$own"
fi
if [ -n "$upstream" ]; then
  total=$(wc -l <<< "$upstream")
  if [ -n "$own" ]; then echo; fi
  echo "### From upstream RustDesk"
  echo
  if [ -n "$shown" ]; then
    echo "$shown"
    total=$((total - $(wc -l <<< "$shown")))
  fi
  if [ "$total" -gt 0 ]; then
    echo "- $total other commits (Linux, macOS, iOS, web, translations, build)"
  fi
fi
