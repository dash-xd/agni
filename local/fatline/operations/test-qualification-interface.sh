#!/usr/bin/env bash
set -Eeuo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
for file in qualification-context.sh vm1-profile.sh qualify-factory.sh qualify-declarative.sh native-source-sync.sh; do
  bash -n "$here/operations/$file"
done
test ! -e "$here/operations/guest-migration.sh"
test ! -e "$here/operations/deployment-compat.mk"
! grep -Fq 'guest-migration.sh' "$here/Makefile"
! grep -Fq 'project-host-run' "$here/operations/qualify-factory.sh"
! grep -Fq 'project-host-run' "$here/operations/qualify-declarative.sh"
grep -Fq "xd_make guest-app FLAKE=" "$here/operations/qualification-context.sh"
grep -Fq 'source "$(dirname "${BASH_SOURCE[0]}")/vm1-profile.sh"' "$here/operations/qualification-context.sh"
grep -Fq "guest_target='#vm1-probot-guest-stage'" "$here/operations/vm1-profile.sh"
! grep -Fq '1fd8aae4e8d9a9d3596b47b915c3c02644d284ec' "$here/operations/qualify-factory.sh"
grep -Fq 'factory_revision=' "$here/operations/qualify-factory.sh"
grep -Fq "TARGET='#subscription-factory-contract'" "$here/operations/qualify-factory.sh"
grep -Fq "TARGET='#declarative-processors-quadlets'" "$here/operations/qualify-declarative.sh"
grep -Fq 'mode=render-only guest=not-executed' "$here/operations/qualify-declarative.sh"
for dispatch in 'qualify-factory.sh live' 'qualify-factory.sh contract' 'qualify-declarative.sh generator'; do
  grep -Fq "$dispatch" "$here/Makefile"
done
for script in qualify-factory.sh qualify-declarative.sh; do
  if bash "$here/operations/$script" unsupported >/dev/null 2>&1; then
    echo "Unsupported operation accepted: $script" >&2
    exit 1
  fi
done
if make --no-print-directory -s -C "$here" legacy-help >/dev/null 2>&1; then
  echo 'Legacy deployment aliases remain enabled' >&2
  exit 1
fi
echo 'AGNI_QUALIFICATION_INTERFACE_TEST=passed focused=true legacy_dispatch=absent guest=not_executed'
