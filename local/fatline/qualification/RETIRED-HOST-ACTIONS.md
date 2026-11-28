# Host-action retirement inventory (2026-11-28)

The nix.xd `project-host-run` dispatcher was removed in the architecture-cleanup candidate. Agni still contains 21 historical `host-actions/*.sh` entrypoints. Their existence does **not** imply they remain callable through the canonical nix.xd Make interface.

| Owner | Files | Disposition |
| --- | ---: | --- |
| `local/vm/host-actions` | 6 | Preserve VM lifecycle implementation temporarily; move to explicit Agni flake/guest actions, then remove host-action wrappers |
| `local/shoal/host-actions` | 14 | Reconcile network/storage/World1 actions into Agni-owned topology qualifications; backup and migration actions require separate review for disposable qualification scope |
| `local/fatline/host-actions` | 1 | Retire `resource-qualify.sh` only after replacing its dependency on `nix.xd/lib/fatline_logmash.py` with an Agni-owned qualification |

## Migration contract

1. Inventory callers, open PRs, SHA-pinned workflows, and required evidence before deleting a wrapper.
2. Keep application topology and lifecycle in Agni; use nix.xd only for generic Nix-Alpine execution, grants, store access, and guest transport.
3. Prefer an Agni flake target invoked by nix.xd `run`/`guest-app` over a host-action compatibility dispatcher.
4. Preserve boot ID, host-key fingerprint, runtime resource identity and evidence in any replacement Shoal qualification.
5. Do not restore `project-host-run` or host-operated GHXD to make these scripts executable.
6. Host backup/migration recovery is not a default requirement for a destroyable macOS qualification sandbox.

This is an inventory and migration plan, not evidence that all 21 entrypoints are unreferenced. No branch or application resource is authorized for deletion solely by this document.
