#!/usr/bin/env bash
set -Eeuo pipefail

manifest=${1:?usage: profile-runtime.sh MANIFEST}
archive_root=${AGNI_ARCHIVE_ROOT:-.}
runtime_engine=${AGNI_RUNTIME_ENGINE:-podman}
retain=${AGNI_RETAIN:-0}

[[ -f "$manifest" ]] || { echo "manifest not found: $manifest" >&2; exit 2; }
[[ "$runtime_engine" == podman ]] || { echo "unsupported runtime engine: $runtime_engine" >&2; exit 2; }
command -v podman >/dev/null || { echo 'podman is required' >&2; exit 2; }
command -v python3 >/dev/null || { echo 'python3 is required for manifest decoding' >&2; exit 2; }

readarray -t plan < <(python3 - "$manifest" <<'PY'
import json
import sys
from pathlib import Path

document = json.loads(Path(sys.argv[1]).read_text())
if document.get("schema") != 1:
    raise SystemExit("unsupported composition manifest schema")
print(f"PROFILE\t{document['profile']}")
services = {service["name"]: service for service in document.get("services", [])}
ordered = []
visiting = set()
visited = set()
def visit(name):
    if name in visited:
        return
    if name in visiting:
        raise SystemExit(f"service dependency cycle at {name}")
    visiting.add(name)
    for dependency in services[name].get("requires", []):
        if dependency not in services:
            raise SystemExit(f"missing service dependency: {name} requires {dependency}")
        visit(dependency)
    visiting.remove(name)
    visited.add(name)
    ordered.append(services[name])
for name in services:
    visit(name)
for service in ordered:
    print(f"SERVICE\t{service['name']}\t{service.get('archive') or ''}\t{','.join(service.get('requires', []))}\t{';'.join(service.get('mounts', []))}")
PY
)

profile=
services=()
for row in "${plan[@]}"; do
  IFS=$'\t' read -r kind a b c d <<<"$row"
  case "$kind" in
    PROFILE) profile=$a ;;
    SERVICE) services+=("$a\t$b\t$c\t${d:-}") ;;
  esac
done
[[ -n "$profile" ]] || { echo 'manifest has no profile' >&2; exit 2; }

network="agni-${profile}-${RANDOM}"
containers=()
declare -A loaded_images
cleanup() {
  local status=$?
  if [[ "$retain" != 1 ]]; then
    for container in "${containers[@]}"; do
      podman rm -f "$container" >/dev/null 2>&1 || true
    done
    podman network rm "$network" >/dev/null 2>&1 || true
  fi
  exit "$status"
}
trap cleanup EXIT

for row in "${services[@]}"; do
  IFS=$'\t' read -r name archive requires mounts <<<"$row"
  [[ -n "$archive" ]] || continue
  path="$archive_root/$archive"
  [[ -f "$path" ]] || { echo "declared archive missing for $name: $path" >&2; exit 2; }
  loaded_ref=$(podman load --input "$path" | sed -n 's/^Loaded image: //p' | tail -n 1)
  [[ -n "$loaded_ref" ]] || { echo "Podman did not report a loaded image for $name" >&2; exit 2; }
  loaded_images["$name"]=$loaded_ref
done

podman network create --internal "$network" >/dev/null
echo "AGNI_PROFILE_RUNTIME_PLAN=passed profile=$profile engine=podman services=${#services[@]}"

for row in "${services[@]}"; do
  IFS=$'\t' read -r name archive requires mounts <<<"$row"
  image=${loaded_images[$name]:-}
  [[ -n "$image" ]] || { echo "no loaded image for declared service: $name" >&2; exit 2; }
  container="${profile}-${name}"
  args=(run --detach --name "$container" --network "$network" --label "agni.profile=$profile" --label "agni.service=$name")
  env_file="${AGNI_RUNTIME_ENV_DIR:-}/$name.env"
  if [[ -n "${AGNI_RUNTIME_ENV_DIR:-}" && -f "$env_file" ]]; then
    args+=(--env-file "$env_file")
  fi
  if [[ -n "$mounts" ]]; then
    IFS=';' read -ra declared_mounts <<<"$mounts"
    for mount in "${declared_mounts[@]}"; do
      [[ "$mount" != *$'\n'* ]] || { echo "invalid newline in mount for $name" >&2; exit 2; }
      args+=(--volume "$mount")
    done
  fi
  podman "${args[@]}" "$image" >/dev/null
  containers+=("$container")
  echo "AGNI_SERVICE_STARTED=$name image=$image"
done

echo "AGNI_PROFILE_RUNTIME_EXECUTION=started network=$network"

if [[ -n "${SMOKE_LOGMASH_BIN:-}" ]]; then
  [[ -x "$SMOKE_LOGMASH_BIN" ]] || { echo 'SMOKE_LOGMASH_BIN is not executable' >&2; exit 2; }
  [[ -n "${LOGMASH_REDIS_URL:-}" ]] || { echo 'LOGMASH_REDIS_URL is required with SMOKE_LOGMASH_BIN' >&2; exit 2; }
  "$SMOKE_LOGMASH_BIN" logmash --redis-url "$LOGMASH_REDIS_URL" --attached &
  observer_pid=$!
  trap 'kill "$observer_pid" 2>/dev/null || true; cleanup' EXIT
  echo "SMOKE_LOGMASH_OBSERVER=started profile=$profile"
fi

echo 'AGNI_PROFILE_RUNTIME=ready; service start requires declared runtime image bindings'
