{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # Modern Nix Commands
  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # Brian approved passwordless activation of this writable flake. This is
  # effectively root access: a NixOS configuration can run arbitrary root code.
  security.sudo.extraRules = [{
    users = [ "brian" ];
    commands = [{
      command = "/run/current-system/sw/bin/nixos-rebuild switch --flake /home/brian/nixos-config\\#nixos";
      options = [ "NOPASSWD" ];
    }];
  }];

  # Bootloader
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Leave commented out so nixos-hardware supplies the patched linux-surface kernel
  # boot.kernelPackages = pkgs.linuxPackages_latest;

  # Networking
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  # Tailscale VPN for home + away connectivity to forge
  services.tailscale.enable = true;

  # Surface Book 3 hardware & touchscreen/pen support
  hardware.microsoft-surface.kernelVersion = "stable";

  # Wayland Tiling WM (Hyprland) + GNOME login screen
  programs.hyprland = {
    enable = true;
    withUWSM = true;
    xwayland.enable = true;
  };
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # 3. DoD CAC smart card support & Firefox security module
  services.pcscd.enable = true;
  environment.etc."pkcs11/modules/opensc-pkcs11".text = ''
    module: ${pkgs.opensc}/lib/opensc-pkcs11.so
  '';
  programs.firefox = {
    enable = true;
    policies.SecurityDevices."p11-kit-proxy" = "${pkgs.p11-kit}/lib/p11-kit-proxy.so";
  };

  # 4. Essential desktop utilities, CAC tools, and Bitwarden
  environment.systemPackages = with pkgs; [
    (writeShellScriptBin "nix-switch" ''
      exec /run/wrappers/bin/sudo /run/current-system/sw/bin/nixos-rebuild switch --flake /home/brian/nixos-config#nixos
    '')
    appimage-run
    git
    gh
    brightnessctl # Screen brightness keys
    catppuccin-cursors.mochaMauve # Previous cursor
    catppuccin-cursors.mochaLight # Nocturne foreground cursor
    kitty       # Terminal (Super + Q in Hyprland)
    waybar      # Top status bar
    wofi        # App launcher
    swaybg      # Wallpaper setter
    mako        # Notifications
    ccid        # Smart card reader driver
    opensc      # CAC middleware
    pcsc-tools  # Reader diagnostic tool
    bitwarden-desktop
  ];

  # Timezone & Locale
  time.timeZone = "America/Chicago";
  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_US.UTF-8";
    LC_IDENTIFICATION = "en_US.UTF-8";
    LC_MEASUREMENT = "en_US.UTF-8";
    LC_MONETARY = "en_US.UTF-8";
    LC_NAME = "en_US.UTF-8";
    LC_NUMERIC = "en_US.UTF-8";
    LC_PAPER = "en_US.UTF-8";
    LC_TELEPHONE = "en_US.UTF-8";
    LC_TIME = "en_US.UTF-8";
  };

  # GNOME Desktop & GDM Login Manager
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;

  # Keymap
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # Printing
  services.printing.enable = true;

  # Audio (PipeWire)
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # User account
  users.users."brian" = {
    isNormalUser = true;
    description = "Brian Lucas";
    extraGroups = [ "networkmanager" "wheel" "surface-control" ];
    packages = with pkgs; [
      # thunderbird
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "26.11";
}
