{ pkgs, omarchy }:
pkgs.stdenvNoCC.mkDerivation {
  pname = "omarchy-shell";
  version = "unstable-2026-12-22";
  src = omarchy;
  nativeBuildInputs = [ pkgs.makeWrapper pkgs.perl pkgs.python3 ];
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/omarchy" "$out/bin"
    cp -R . "$out/share/omarchy/"
    chmod -R u+w "$out/share/omarchy"
    patchShebangs "$out/share/omarchy"
    substituteInPlace "$out/share/omarchy/shell/Commons/InputMethodState.qml" \
      "$out/share/omarchy/shell/plugins/services/idle/Service.qml" \
      --replace-fail '"/usr/bin/python3"' '"${pkgs.python3}/bin/python3"'
    makeWrapper ${pkgs.quickshell}/bin/qs "$out/bin/omarchy-desktop-shell" \
      --add-flags "-p $out/share/omarchy/shell" \
      --set OMARCHY_PATH "$out/share/omarchy" \
      --prefix PATH : "$out/share/omarchy/bin:${pkgs.lib.makeBinPath (with pkgs; [ bash coreutils findutils gnugrep gnused gawk jq perl python3 inotify-tools iproute2 networkmanager wireplumber procps util-linux ])}"
    runHook postInstall
  '';
}
