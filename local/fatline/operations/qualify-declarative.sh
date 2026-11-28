#!/usr/bin/env bash
set -Eeuo pipefail
operation=${1:?Select render or generator}
case "$operation" in render|generator) ;; *) echo 'Unsupported declarative qualification' >&2; exit 2 ;; esac
source "$(dirname "${BASH_SOURCE[0]}")/qualification-context.sh"
xd_make stage CHECKOUT="$checkout" | tee "$log_dir/stage.log"
grep -Fq "Staged $checkout at $revision" "$log_dir/stage.log" || fail staged-source-not-pinned
if [[ "$operation" == render ]]; then
  run_step "$log_dir/declarative-processors-contract.log" \
    xd_make run FLAKE="$flake" TARGET='#declarative-processors-contract'
  grep -Fxq 'AGNI_DECLARATIVE_PROCESSORS_CONTRACT=passed roles=4 subscriptions=2 unit_format=quadlet activation=blocked worker=disabled' \
    "$log_dir/declarative-processors-contract.log" || fail declarative-processors-contract-not-qualified
  echo 'AGNI_DEPLOYMENT=passed deployment=vm1 operation=qualify-declarative-processors lifecycle=render-only production=unchanged'
  exit 0
fi

if [[ "$operation" == generator ]]; then
  run_step "$log_dir/declarative-generator-artifact.log" xd_make run FLAKE="$flake" TARGET='#declarative-processors-quadlets'
  artifact="$(agni_capture_value AGNI_DECLARATIVE_PROCESSORS_QUADLET_ARTIFACT "$log_dir/declarative-generator-artifact.log")"
  [[ "$artifact" =~ ^/nix/store/[a-z0-9]{32}-agni-inert-subscription-quadlets$ ]] || fail invalid-declarative-quadlet-artifact
  grep -Fxq 'AGNI_DECLARATIVE_PROCESSORS_QUADLETS=passed activation=blocked source=agni-rendered' "$log_dir/declarative-generator-artifact.log" || fail quadlet-artifact-not-qualified
  echo 'AGNI_DECLARATIVE_GENERATOR=passed mode=render-only guest=not-executed activation=blocked'
fi
