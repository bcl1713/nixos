# NixOS — Surface Book 3

The active NixOS system configuration for Brian's Surface Book 3. This replaces the older Home Manager setup; earlier versions remain in Git history.

- `flake.nix` and `flake.lock`: pinned inputs and host configuration.
- `configuration.nix` and `hardware-configuration.nix`: system and machine-specific hardware.
- `omarchy-shell.nix`: the packaged Omarchy Shell.

The live configuration currently resides at `/home/brian/nixos-config`. This repository is a snapshot: editing this checkout does not automatically update the live directory. Review changes and keep them in sync before switching.

Run `nix-switch` on the configured machine to build and activate the live flake. Its passwordless sudo rule is intentionally limited to that exact command, but the user-writable NixOS configuration grants root-equivalent access.

Desktop settings and wallpaper are in [dotfiles](https://github.com/bcl1713/dotfiles). Hardware UUIDs are specific to this machine; do not copy them unchanged to another host.
