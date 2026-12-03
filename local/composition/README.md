# Agni composition profiles

This flake is Agni's domain consumer of the generic Nix-Alpine composition
kernel. It defines the profile chain, policies, and service contracts; it does
not provide a second Makefile or a second generic composer.

The current profile graph is:

```text
logma → logma-skymill → fatline → farcaster-candidate
```

`fatline` is Redis + Logma + Skymill + nginx. Squid is added only by
`farcaster-candidate`. The generated manifests, static outputs, and
manifest-driven Podman runtime contract are active. The runtime adapter loads
only archives declared by the manifest and can start Smoke's Logmash observer
when `SMOKE_LOGMASH_BIN` and `LOGMASH_REDIS_URL` are supplied. Service startup
bindings remain explicit because image references are qualification inputs,
not values inferred from profile names.

At runtime, `profile-runtime.sh` resolves each service's image from the
corresponding OCI archive's `podman load` result, orders services using the
manifest dependency graph, and optionally reads private environment files from
`AGNI_RUNTIME_ENV_DIR/<service>.env`. Those files are runtime inputs and are
never copied into the manifest, Nix store, OCI archive, or cache.

Use the Nix-Alpine Makefile to invoke this flake:

```sh
make -C /path/to/nix-alpine \
  compose-manifest COMPOSITION_FLAKE=/path/to/agni/local/composition PROFILE=fatline
```

Development may override the locked `nix-alpine` input with a local path.
Qualification must use the immutable input revision recorded in the manifest.
