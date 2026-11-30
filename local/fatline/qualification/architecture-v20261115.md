# Agni / Fatline composition authority — consolidated

Status: **canonical ownership contract** for the architecture-cleanup candidate.
This document does not itself approve CoreOS activation or production promotion.
Runtime actions use immutable exact SHAs.

## One composition authority

`macOS bootstrap -> nix.xd provider/transport -> Nix-Alpine pinned Agni/Smoke
flake -> Agni guest plan -> CoreOS systemd/Podman`.

Agni owns VM identity and topology, CoreOS boot/service composition, Quadlets,
service ACLs, credential-mount contracts, application placement and
qualification acceptance. nix.xd owns generic execution, stores, grants,
logging and guest transport. Smoke owns GHXD credential/source behavior and
reusable Go workflow composition. Application packages own execution semantics.

An operation's policy and pass/fail contract belong to its owning repository;
using nix.xd transport does not transfer application ownership to nix.xd.

## Canonical interfaces

- Source selection uses exact 40-hex SHAs and clean immutable generations.
  Smoke GHXD owns authenticated source materialization; nix.xd only supplies
  generic grants and execution.
- Agni flakes own packages, derivations, topology and guest plans.
- `make qualification QUALIFICATION=<gate>` selects Agni-owned qualification
  policy. Do not recreate a catalog of host dispatch wrappers.
- Generic guest execution goes through nix.xd `guest-app`; Agni validates VM
  identity, service state and application-specific acceptance.
- Secrets remain runtime grants/VM state, never Nix derivation inputs or outputs.
- The macOS qualification environment is disposable; do not add migration,
  failover or backwards-compatibility machinery solely to preserve old sandbox
  interfaces.

## Removed interfaces

Application host-actions are prohibited. The monolithic
`operations/guest-migration.sh`, nix.xd `project-host-run`, Smoke's host
GHXD operator/actions, and application-specific nix.xd Fatline/Shoal modules
have been retired. They must not return as compatibility paths. Archived code
may be consulted to rewrite a required behavior in its proper owner, but its
old calling convention is not an interface.

## GHXD boundary

Agni selects the exact Smoke revision and source manifest. It does not implement
OAuth, SOPS+age refresh, worktree seeding or credential mutation.

Smoke's `#ghxd-native` executes inside the authorized Nix-Alpine owner.
Smoke's `#ghxd-native-qualify` owns authenticated refresh/source acceptance.
nix.xd owns grant isolation, owner lifecycle and teardown around that harness.
A static architecture pass is not live GHXD acceptance.

The writable GHXD secret grant gives the trusted Nix-Alpine owner explicit
credential authority. Do not add a second host writer or broad Podman socket.

## Qualification discipline

Each gate has an exact source pin, stable result marker, meaningful negative
case, bounded side effects and cleanup evidence. A marker is not a pass unless
the command exits zero. Previously passed application gates are independent of
this architecture consolidation and are rerun only when their accepted
interface or fixture changes.

CoreOS activation and production promotion remain separate Agni decisions.
Architecture consolidation must not silently activate services.

## Exact architecture source lock

`local/fatline/qualification/architecture-sources.json` pins the nix.xd and
Smoke candidates consumed by the cross-repository architecture test. Do not
substitute moving branch heads after qualification. Update the lock whenever
either candidate SHA changes and rerun the architecture/static gates.

host-actions are prohibited. Restoration of a host-action wrapper, monolithic
migration dispatcher, legacy GHXD caller, or application-specific nix.xd
surface is an architecture failure.
