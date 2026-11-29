# Retired Agni host-action wrappers

All 21 `local/{fatline,shoal,vm}/host-actions/*.sh` wrappers were deleted in commit `6e9292d4b1bc46c220a97f0099a0165fafa90d31`.

The exact pre-deletion source files were copied to the private `xd-dash/huram-abi-backup` repository:

- Branch: `archive/agni-host-actions-20261129`
- Archive commit: `9d610567c1159392e803948d70fd64af5e4aff50`
- Directory: `archives/agni/01732efdcc77/`
- Source Agni revision: `01732efdcc779d89475d9631c4ba8afec38b41be`
- Archived count: 21 scripts, independently verified before deletion.

This removes obsolete wrapper entrypoints; it does not remove their underlying VM, Shoal, or Fatline implementation modules. Historical references may be consulted in the backup repository but must not be invoked as live compatibility interfaces.

New VM and Shoal qualification must use Agni-owned flake targets and generic nix.xd Nix-Alpine transport, with source SHA, boot identity, resource identity and evidence recorded. No `project-host-run` or host-operated GHXD adapter may be restored. Production activation remains blocked.
