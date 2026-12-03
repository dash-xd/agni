#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
flake="$root/flake.nix"
for profile in logma logma-skymill fatline farcaster-candidate; do
  grep -q "name = \"$profile\"" "$flake"
done
grep -q 'parent = logma' "$flake"
grep -q 'parent = logma-skymill' "$flake"
grep -q 'parent = fatline' "$flake"
grep -q 'squid-deny-by-default' "$flake"
grep -q 'qualification.nix' "$flake"
echo AGNI_PROFILE_CONTRACT=passed
