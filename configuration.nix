{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./nocturne-screensaver.nix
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
  # Standard UEFI text mode is more legible on the high-DPI display.
  boot.loader.systemd-boot.consoleMode = "0";
  boot.loader.efi.canTouchEfiVariables = true;

  # Match the Nocturne terminal palette on Linux virtual consoles.
  console.earlySetup = true;
  console.colors = [
    "181926" "f7768e" "9ece6a" "e0af68"
    "7aa2f7" "bb9af7" "7dcfff" "cdd6f4"
    "565f89" "f7768e" "9ece6a" "e0af68"
    "7aa2f7" "bb9af7" "7dcfff" "dfe6f5"
  ];

  # Leave commented out so nixos-hardware supplies the patched linux-surface kernel
  # boot.kernelPackages = pkgs.linuxPackages_latest;

  # Networking
  networking.hostName = "nixos";
  networking.networkmanager.enable = true;

  # Tailscale VPN for home + away connectivity to forge
  services.tailscale.enable = true;
  services.openssh = {
    enable = true;
    openFirewall = false;
    settings = { PasswordAuthentication = false; KbdInteractiveAuthentication = false; PermitRootLogin = "no"; };
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -p tcp -s 10.10.50.30 --dport 22 -j nixos-fw-accept
    # GQRX remote control is unauthenticated; allow Forge only.
    iptables -A nixos-fw -p tcp -s 10.10.50.30 --dport 7356 -j nixos-fw-accept
  '';

  # Surface Book 3 hardware & touchscreen/pen support
  hardware.microsoft-surface.kernelVersion = "stable";

  # Wayland Tiling WM (Hyprland) + GNOME login screen
  programs.hyprland = {
    enable = true;
    withUWSM = true;
    xwayland.enable = true;
  };
  # Enable the locker and its PAM authentication without enabling idle locking.
  security.pam.services.hyprlock = {};
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # Match the Surface keyboard to its internal touchpad for libinput DWT.
  environment.etc."libinput/local-overrides.quirks".text = ''
    [Microsoft Surface 09AE Keyboard]
    MatchUdevType=keyboard
    MatchName=Microsoft Surface 045E:09AE
    AttrKeyboardIntegration=internal
  '';

  # 3. DoD CAC smart card support & Firefox security module
  services.pcscd.enable = true;
  environment.etc."pkcs11/modules/opensc-pkcs11".text = ''
    module: ${pkgs.opensc}/lib/opensc-pkcs11.so
  '';
  programs.firefox = {
    enable = true;
    policies = {
      SecurityDevices."p11-kit-proxy" = "${pkgs.p11-kit}/lib/p11-kit-proxy.so";
      OfferToSaveLogins = false;
      ExtensionSettings."{446900e4-71c2-419f-a6a7-df9c091e268b}" = {
        installation_mode = "normal_installed";
        install_url = "https://addons.mozilla.org/firefox/downloads/latest/bitwarden-password-manager/latest.xpi";
      };
    };
  };

  # 4. Essential desktop utilities, CAC tools, and Bitwarden
  hardware.rtl-sdr.enable = true;

  environment.systemPackages = with pkgs; [
    # Avoid the UHD discovery deadlock; retain RTL-SDR support.
    (gqrx.overrideAttrs (old: {
      buildInputs = map (p:
        if p == gnuradioMinimal.pkgs.osmosdr then
          p.overrideAttrs (osmo: {
            cmakeFlags = osmo.cmakeFlags ++ [ "-DENABLE_UHD=OFF" "-DENABLE_SOAPY=OFF" ];
          })
        else p) old.buildInputs;
    }))
    (writeShellScriptBin "nix-switch" ''
      exec /run/wrappers/bin/sudo /run/current-system/sw/bin/nixos-rebuild switch --flake /home/brian/nixos-config#nixos
    '')
    (writeShellScriptBin "nocturne-capture-geometry" ''
      set -eu
      case "''${1:-region}" in
        region) exec ${pkgs.slurp}/bin/slurp ;;
        window) hyprctl -j clients | ${pkgs.jq}/bin/jq -r '.[] | select(.mapped == true and .hidden == false) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' | ${pkgs.slurp}/bin/slurp -r ;;
        screen) exec ${pkgs.slurp}/bin/slurp -o -r ;;
        *) exit 2 ;;
      esac
    '')
    (writeShellScriptBin "nocturne-capture-menu" ''
      set -eu
      kind="''${1:-screenshot}"
      if [ "$kind" = recording ] && systemctl --user is-active --quiet nocturne-screen-recording; then
        exec nocturne-record
      fi
      case "$kind" in screenshot|recording) ;; *) exit 2 ;; esac
      choice="$(printf '%s\n' 'Region' 'Window' 'Full screen' | ${pkgs.wofi}/bin/wofi --dmenu --prompt "''${kind^}" --lines 3)" || exit 0
      case "$choice" in 'Region') mode=region ;; 'Window') mode=window ;; 'Full screen') mode=screen ;; *) exit 0 ;; esac
      if [ "$kind" = screenshot ]; then exec nocturne-screenshot "$mode"; else exec nocturne-record "$mode"; fi
    '')
    (writeShellScriptBin "nocturne-screenshot" ''
      set -eu
      mkdir -p "$HOME/Pictures/Screenshots"
      file="$HOME/Pictures/Screenshots/Screenshot-$(date +%Y%m%d-%H%M%S-%N).png"
      if [ "''${1:-region}" = full ]; then
        ${pkgs.grim}/bin/grim "$file"
      else
        region="$(nocturne-capture-geometry "''${1:-region}")" || exit 0
        ${pkgs.grim}/bin/grim -g "$region" "$file"
      fi
      ${pkgs.wl-clipboard}/bin/wl-copy --type image/png < "$file"
      ${pkgs.libnotify}/bin/notify-send "Screenshot saved and copied" "$file"
    '')
    (writeShellScriptBin "nocturne-record" ''
      set -eu
      unit=nocturne-screen-recording
      if systemctl --user is-active --quiet "$unit"; then
        systemctl --user kill --kill-whom=main --signal=SIGINT "$unit"
        ${pkgs.libnotify}/bin/notify-send "Screen recording stopped" "Saved in Videos/Recordings"
      else
        region="$(nocturne-capture-geometry "''${1:-region}")" || exit 0
        mkdir -p "$HOME/Videos/Recordings"
        file="$HOME/Videos/Recordings/Recording-$(date +%Y%m%d-%H%M%S-%N).mp4"
        systemd-run --user --collect --unit="$unit" --setenv="WAYLAND_DISPLAY=''${WAYLAND_DISPLAY:-wayland-1}" ${pkgs.wf-recorder}/bin/wf-recorder -g "$region" -f "$file"
        ${pkgs.libnotify}/bin/notify-send "Screen recording started" "Alt+Print stops recording; no audio"
      fi
    '')
    (writeShellScriptBin "nocturne-session-action" ''
      set -eu
      action="''${1:-}"
      case "$action" in
        lock) exec ${pkgs.hyprlock}/bin/hyprlock ;;
        logout|restart|shutdown) ;;
        *) exit 2 ;;
      esac
      answer="$(printf '%s\n' "Cancel" "Confirm $action" | ${pkgs.wofi}/bin/wofi --dmenu --prompt "Confirm $action?" --lines 2)" || exit 0
      [ "$answer" = "Confirm $action" ] || exit 0
      # Close Hermes normally before leaving the graphical session. If it
      # cannot exit, keep the session alive rather than discarding work.
      hermes_launcher="$(readlink -f /run/current-system/sw/bin/hermes-desktop)"
      hermes_app="''${hermes_launcher%/bin/hermes-desktop}/share/hermes-desktop"
      if ! ${pkgs.python3}/bin/python3 ${./hermes-prelogout.py} "$hermes_app"; then
        ${pkgs.libnotify}/bin/notify-send -u critical "Session action cancelled" "Hermes did not close. Check its window on workspace 10."
        exit 1
      fi
      case "$action" in
        logout) exec hyprctl dispatch 'hl.dsp.exit()' ;;
        restart) exec systemctl reboot ;;
        shutdown) exec systemctl poweroff ;;
      esac
    '')
    (makeDesktopItem { name = "nocturne-lock"; desktopName = "Lock Screen"; exec = "nocturne-session-action lock"; icon = "system-lock-screen"; categories = [ "System" ]; })
    (makeDesktopItem { name = "nocturne-logout"; desktopName = "Log Out"; exec = "nocturne-session-action logout"; icon = "system-log-out"; categories = [ "System" ]; })
    (makeDesktopItem { name = "nocturne-restart"; desktopName = "Restart"; exec = "nocturne-session-action restart"; icon = "system-reboot"; categories = [ "System" ]; })
    (makeDesktopItem { name = "nocturne-reboot"; desktopName = "Reboot"; exec = "nocturne-session-action restart"; icon = "system-reboot"; categories = [ "System" ]; })
    (makeDesktopItem { name = "nocturne-shutdown"; desktopName = "Shut Down"; exec = "nocturne-session-action shutdown"; icon = "system-shutdown"; categories = [ "System" ]; })
    appimage-run
    btop
    git
    gh
    hyprlock      # Manual screen lock
    grim          # Wayland screenshots
    slurp         # Select a screen region
    wl-clipboard  # Wayland clipboard
    wf-recorder   # Wayland screen recording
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
    signal-desktop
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
    openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBjzyzs8dhmprDCH6j5dZPH9y3eNkgKoiauwe5LcFj8w" ];
    packages = with pkgs; [
      # thunderbird
    ];
  };

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "26.11";
}
