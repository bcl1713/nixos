{
  description = "Brian's NixOS desktop";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/1fbe61b5b277";
    nixos-hardware.url = "github:NixOS/nixos-hardware/871e0eb6ffbab3507db702f2757c55455e5e9ef5";
    hermes.url = "github:NousResearch/hermes-agent";
    cua.url = "github:trycua/cua";
    omarchy = {
      url = "github:omacom/omarchy/d69d037444173c6ada50aa0ce821bd15d1da81e4";
      flake = false;
    };
  };

  outputs = { nixpkgs, nixos-hardware, hermes, cua, omarchy, ... }: {
    packages.x86_64-linux.omarchy-shell = import ./omarchy-shell.nix {
      pkgs = import nixpkgs { system = "x86_64-linux"; };
      inherit omarchy;
    };
    packages.x86_64-linux.cua-driver = cua.packages.x86_64-linux.cua-driver;
    packages.x86_64-linux.hermes-desktop = hermes.packages.x86_64-linux.desktop;
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./configuration.nix
        nixos-hardware.nixosModules.microsoft-surface-common
        ({ pkgs, ... }: {
          # Opt in to CUA's experimental native Wayland backend on Hyprland.
          environment.sessionVariables.CUA_DRIVER_RS_ENABLE_WAYLAND = "1";
          fonts.packages = [ pkgs.inter pkgs.nerd-fonts.jetbrains-mono ];
          environment.systemPackages = [
            hermes.packages.x86_64-linux.desktop
            cua.packages.x86_64-linux.cua-driver
            (import ./omarchy-shell.nix { inherit pkgs omarchy; })
            pkgs.at-spi2-core
            pkgs.impala
            pkgs.wiremix
            pkgs.quickshell
          ];
        })
      ];
    };
  };
}
