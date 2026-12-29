{ pkgs, ... }:
let
  start = pkgs.writeShellScript "nocturne-screensaver-start" ''
    set -eu
    restore="$(${pkgs.hyprland}/bin/hyprctl animations -j | ${pkgs.jq}/bin/jq -r '.[0][] | select(.name == "fadeLayersIn") | "hl.animation({leaf=\"fadeLayersIn\", enabled=\(.enabled), speed=\(.speed), bezier=\"\(.bezier)\"})"')"
    ${pkgs.hyprland}/bin/hyprctl eval 'hl.animation({leaf="fadeLayersIn", enabled=true, speed=10, bezier="almostLinear"})'
    trap '${pkgs.hyprland}/bin/hyprctl eval "$restore"' EXIT
    ${pkgs.systemd}/bin/systemd-run --user --collect --unit=nocturne-rain-overlay ${pkgs.mpvpaper}/bin/mpvpaper -l overlay -o 'no-audio loop-file=inf gpu-api=opengl panscan=1 stop-screensaver=no' eDP-1 /home/brian/Pictures/nocturne-rain-only.mp4
    sleep 2
  '';
  configFile = pkgs.writeText "nocturne-hypridle.conf" ''
    general {
      inhibit_sleep = 0
    }
    listener {
      timeout = 300
      on-timeout = ${start}
      on-resume = ${pkgs.systemd}/bin/systemctl --user stop nocturne-rain-overlay.service
    }
  '';
in {
  environment.systemPackages = [ pkgs.mpvpaper pkgs.hypridle ];
  systemd.user.services.nocturne-screensaver-idle = {
    description = "Nocturne rain screensaver idle trigger";
    partOf = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    wantedBy = [ "graphical-session.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.hypridle}/bin/hypridle -c ${configFile}";
      Restart = "on-failure";
    };
  };
}
