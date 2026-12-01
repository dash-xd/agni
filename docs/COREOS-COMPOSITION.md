# Agni consolidation: CoreOS profiles and composable deployment

Status: design candidate (2026-12-01). This document is **not** evidence of a built ISO, deployed VM, or successful runtime qualification. Existing qualified source locks and activation blockers remain authoritative.

## Scope

Agni is a library of **CoreOS machine profiles, Butane/Ignition generation, systemd/Quadlet composition, and Terraform deployment modules**. It owns the desired boot configuration and application placement, not a multitenant service, generic host execution engine, credential issuer, or application implementation.

- **nix.xd:** bootstrap the disposable Mac Nix-Alpine owner; generic Nix flake build/run/check, immutable source staging, store/grants, provider/QEMU execution and guest transport. Its Makefile is the operator entry point.
- **Agni:** select and compose CoreOS profiles (Astrochicken, Starwisp, Shoal World), produce artifacts, declare Fatline/Farcaster service topology, validate boot and application acceptance, provide Terraform modules.
- **Smoke:** GHXD GitHub authentication/source sync, reusable Go tools and generic qualification utilities.
- **Application repositories:** Skymill, Logma, Probot Runtime, etc. own their binaries, image recipes, tests, and application behavior. Agni consumes pinned artifacts.

No Agni-specific application commands or Fatline topology should be introduced into nix.xd. No tenant scheduling, isolation control plane, or production failover is required for the disposable qualification environment.

## One logical profile, several delivery artifacts

A profile selects machine identity, users/public SSH keys, systemd units, storage/network expectations and optional first-boot services. Butane renders to Ignition with a pinned toolchain and no secrets in the Nix store.

| Delivery target | Output | Provider-specific mechanism |
| --- | --- | --- |
| ISO/bare metal | Pinned Fedora CoreOS live installer ISO with embedded Ignition | `coreos-installer iso ignition embed` after the Ignition artifact is built |
| Local QEMU | Pinned FCOS QCOW2 plus Ignition JSON | Generic nix.xd QEMU runner injects Ignition at first boot; it does not need to boot an ISO |
| Google Cloud | Compatible FCOS GCP image reference plus Ignition JSON | Terraform provisions instance/image/network and supplies Ignition via the supported cloud metadata path |

These are separate artifacts generated from the same profile. Do not assume a QEMU image or installer ISO is bootable on Google. Pin image release, architecture, checksum and installer version. For Ignition, validate the final rendered JSON, not just the Butane YAML.

Suggested future module layout (not yet implemented):

```text
agni/
  modules/
    coreos/          # pure profile, Butane/Ignition and artifact builders
    systemd/         # reusable unit and Quadlet rendering
    terraform/       # local-independent cloud deployment modules
  profiles/
    astrochicken/
    starwisp/
    shoal-world1/
  compositions/
    fatline/farcaster/ # service selection and dependency wiring
  local/fatline/       # existing implementation, migrated incrementally
  qemu/coreos-live/    # existing profiles/artifacts, migrated incrementally
  terraform/          # existing Google implementation, migrated incrementally
```

Do not relocate existing profiles or Terraform state as a first step. Preserve current qualification references until their replacements are verified.

## Fatline on Farcaster

Agni is the **composition root**. It should expose a flake output that consumes exact component inputs and emits a deterministic, non-secret **deployment bundle**: systemd/Quadlet units, networks, configuration templates, an image digest/source manifest, placement constraints and acceptance checks. This is a separate concern from the machine's first-boot Ignition.

- Required: Redis, Logma, Skymill, Nginx and Squid; Probot is an optional separately qualified integration.
- Application binaries and OCI images come from their owning flakes/repositories or from an explicitly pinned qualified artifact ledger. Do not copy application build logic into Agni.
- Nginx ingress and Redis transport proxy are distinct roles; the current `deployment.nix` only emits a conditional Redis proxy, not a complete Farcaster ingress.
- The existing Squid Quadlet is Terraform-specific and must be extracted into the provider-independent composition before claiming a complete Farcaster bundle.
- Redis's current 40 MiB volatile/no-AOF configuration is a qualification profile, not evidence of durable production streams.
- Secrets and runtime credentials are provisioned **after boot** from protected runtime sources. Do not embed them in Butane, Ignition, derivations, Terraform variables that persist them in state, or OCI image layers.

The initial buildable `local/fatline#farcaster-fatline-plan` output is an **inventory/contract only**. It records the gaps and explicitly blocks activation. It is not a deployable Fatline bundle.

## Execution contract

Use nix.xd's existing generic Makefile rather than an Agni host-side orchestrator:

```sh
make -C /path/to/nix.xd stage CHECKOUT=agni20261201
make -C /path/to/nix.xd build FLAKE=agni20261201/local/fatline TARGET='#farcaster-fatline-plan'
```

The source checkout must first be staged at an **exact commit SHA**; the path is illustrative. Do not run against a mutable branch head. For future boot profiles, use the same generic `build`, `run` and `guest-app` interfaces with named flake outputs. Keep provider selection in a deployment adapter: local QEMU through nix.xd, Google through Terraform. Terraform `plan/apply` is an explicitly authorized runtime operation, **not a Nix derivation build side effect**.

## Ordered consolidation gates

1. **Contract:** agree on Agni's narrower ownership; update `AGENTS.md`, canonical architecture and architecture guards together. Retire historical host orchestration only after confirming no remaining callers.
2. **Profiles:** convert current environment-dependent `builtins.getEnv` Butane selection to pure Nix inputs and profile functions; test Astrochicken and Starwisp. Keep a single source for common units with profile-specific overlays.
3. **Artifacts:** build and validate deterministic Ignition and ARM64 QEMU output; add ISO embedding with pinned FCOS installer media and installer. Test first boot, SSH identity and systemd units on a disposable guest.
4. **Composition:** migrate existing Fatline `deployment.nix` into a reusable Farcaster bundle, add missing Nginx ingress and Squid units, consume exact component image digests and validate generated Quadlets. No activation by merely building the bundle.
5. **Provider adapters:** local QEMU and Google Terraform consume the same profile manifest and service bundle. Keep Terraform remote-state backend and resource migration separate; no `terraform apply` during static qualification.
6. **Acceptance:** run exact-SHA architecture, artifact, Ignition, local boot, service and failure-path gates. Only separately authorize a Google plan/apply or retained-service activation after corresponding evidence.

## Explicit exclusions

No multitenant Agni control plane; no application-owned runtime in nix.xd; no secrets in Nix store or Ignition; no cloud credentials embedded in artifacts; no automatic production promotion; no production-grade crash journal for disposable CoreOS qualification machines. Retained service deployments may later require their own explicit recovery contract.
