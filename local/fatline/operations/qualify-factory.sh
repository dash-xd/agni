#!/usr/bin/env bash
set -Eeuo pipefail
operation=${1:?Select contract or live}
case "$operation" in contract|live) ;; *) echo 'Unsupported factory qualification' >&2; exit 2 ;; esac
source "$(dirname "${BASH_SOURCE[0]}")/qualification-context.sh"
factory_revision="$(python3 - "$here/local/fatline/qualification/probot-factory-ghxd-sources.json" <<'PY'
import json,re,sys
with open(sys.argv[1], encoding="utf-8") as source:
    revision=json.load(source)["sources"]["probot-factory"]["revision"]
if not re.fullmatch(r"[0-9a-f]{40}", revision):
    raise SystemExit("Invalid pinned factory revision")
print(revision)
PY
)"
xd_make stage CHECKOUT="$checkout" | tee "$log_dir/stage.log"
grep -Fq "Staged $checkout at $revision" "$log_dir/stage.log" || fail staged-source-not-pinned
if [[ "$operation" == contract ]]; then
  run_step "$log_dir/factory-contract.log" xd_make run FLAKE="$flake" TARGET='#subscription-factory-contract'
  grep -Fxq "AGNI_PROBOT_FACTORY_CONTRACT=passed source=${factory_revision} subscription=isolated ingress=shared production=unchanged" \
    "$log_dir/factory-contract.log" || fail factory-contract-not-qualified
  echo 'AGNI_DEPLOYMENT=passed deployment=vm1 operation=qualify-factory-contract source=pinned production=unchanged'
  exit 0
fi

if [[ "$operation" == live ]]; then
  run_step "$log_dir/factory-artifact.log" xd_make run FLAKE="$flake" TARGET='#subscription-factory-source-artifact'
  factory_artifact="$(agni_capture_value AGNI_PROBOT_FACTORY_ARTIFACT "$log_dir/factory-artifact.log")"
  [[ "$factory_artifact" =~ ^/nix/store/[a-z0-9]{32}-probot-factory20261116$ ]] || fail factory-source-artifact-not-pinned
  grep -Fxq "AGNI_PROBOT_FACTORY_ARTIFACT_QUALIFIED=passed revision=${factory_revision} rooted=true" \
    "$log_dir/factory-artifact.log" || fail factory-source-artifact-not-qualified
  run_step "$log_dir/factory-live.log" guest qualify-worker-live factory-live "$factory_artifact"
  for marker in \
    'AGNI_PROBOT_FACTORY_LIVE=passed groups=2 execution=normal-factory backing=real-redis-skymill' \
    'AGNI_PROBOT_FACTORY_RECOVERY=passed group_b=reclaimed factory=recreated effects=one-per-group' \
    'AGNI_WORKER_LIVE_QUALIFICATION=passed gate=factory-live backing=real service_invocations=unchanged worker=isolated promotion=blocked'
  do
    grep -Fxq "$marker" "$log_dir/factory-live.log" || fail factory-live-not-qualified
  done
  echo 'AGNI_DEPLOYMENT=passed deployment=vm1 operation=qualify-factory-live backing=real factory=normal promotion=blocked'
  exit 0
fi
