#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/output.sh"

# Shared Agni qualification context; nix.xd remains generic transport.
nix_xd=${NIX_XD_DIR:-}
provider=${PROVIDER:-podman}
owner_scope=${OWNER_SCOPE:-nix-xd-arm}
machine=${MACHINE:-coreos-arm64}
fail() { printf 'AGNI_DEPLOYMENT=blocked reason=%s\n' "$*" >&2; exit 1; }
source "$(dirname "${BASH_SOURCE[0]}")/vm1-profile.sh"
[[ "$provider" == podman || "$provider" == container ]] || fail unsupported-provider
[[ -n "$nix_xd" && -f "$nix_xd/Makefile" ]] || fail missing-nix-xd-directory
nix_xd="$(cd "$nix_xd" && pwd -P)"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd -P)"
checkout=${AGNI_CHECKOUT:-$(basename "$here")}
[[ "$checkout" =~ ^[A-Za-z0-9_.-]+$ ]] || fail invalid-checkout
[[ "$here" == "$(cd "$nix_xd/.." && pwd -P)/$checkout" ]] || fail workspace-checkout-mismatch
[[ -z "$(git -C "$here" status --porcelain --untracked-files=no)" ]] || fail uncommitted-agni-source
revision="$(git -C "$here" rev-parse HEAD)"
[[ "$revision" =~ ^[a-f0-9]{40}$ ]] || fail invalid-revision
flake="$checkout/local/fatline"
log_root="${NIX_XD_LOG_DIR:-$HOME/.local/nix.xd/logs}"
mkdir -p -- "$log_root"
chmod 0700 "$log_root"
log_dir="$(mktemp -d "$log_root/agni-fatline-qualification-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX")"
printf 'AGNI_QUALIFICATION_EVIDENCE=%s\n' "$log_dir"

xd_make() {
  make --no-print-directory -C "$nix_xd" "$@" MACHINE="$machine" \
    PROVIDER="$provider" SCOPE="$owner_scope"
}
guest() {
  local mode="$1" bundle="${2:-}" assessment="${3:-}" args
  args="$(python3 - "$mode" "$profile_scope" "$bundle" "$assessment" <<'PY'
import json,sys
items=sys.argv[1:3]
if sys.argv[3]: items.append(sys.argv[3])
if sys.argv[4]: items.append(sys.argv[4])
print(json.dumps(items,separators=(',',':')))
PY
)"
  xd_make guest-app FLAKE="$flake" TARGET="$guest_target" \
    GUEST_APP_REV="$revision" ARGS_JSON="$args" \
    GUEST_VM_INSTANCE="$guest_instance" GUEST_STATE_ROOT="$guest_state" \
    GUEST_SSH_USER="$guest_user" GUEST_SSH_PORT="$guest_port" \
    GUEST_SSH_HOST="$guest_host" GUEST_SSH_KEY="$guest_key"
}
run_step() {
  local output="$1"; shift
  "$@" 2>&1 | tee "$output"
}
