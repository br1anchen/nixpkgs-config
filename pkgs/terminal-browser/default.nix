{
  fetchurl,
  lib,
  makeWrapper,
  stdenvNoCC,
}:

# Prebuilt Electron bundle from the Homebrew cask's tarballs. The launcher
# (bin/terminal-browser) finds its root from its own path, so the bundle is
# copied whole and left unpatched: fixup would break the macOS code
# signatures, and Omarchy (Arch) provides the system libraries Electron loads.
# `terminal-browser upgrade` can't write to the store; bump version + hashes.
let
  version = "0.16.7";
  platform = stdenvNoCC.hostPlatform.system;
  releases = {
    aarch64-darwin = {
      asset = "darwin-arm64";
      hash = "sha256-Y9lRkIM689Cm5X+CZDzlvPbb3bFSr6dNbyiK1rqA9Uc=";
    };
    x86_64-darwin = {
      asset = "darwin-x64";
      hash = "sha256-LMhGCsOufaqB8BRmP4m58HUtoBXQbE+Tlhs3jbB/NFE=";
    };
    aarch64-linux = {
      asset = "linux-arm64";
      hash = "sha256-JScHdeevCMvuLxAk/fqF9lIKBKPs1VdU6uZDmjnPwK4=";
    };
    x86_64-linux = {
      asset = "linux-x64";
      hash = "sha256-OT0X/aqrLyV/uGXz89M+giN3KvUDppVnkDA52hMeJbI=";
    };
  };
  release = releases.${platform};
in
stdenvNoCC.mkDerivation {
  pname = "terminal-browser";
  inherit version;

  src = fetchurl {
    url = "https://terminal-browser.sh/install/dl/stable/v${version}/terminal-browser-${release.asset}.tar.gz";
    inherit (release) hash;
  };

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share $out/bin
    # The tarball ships AppleDouble ._* files that break the app's code seal
    find . -name '._*' -delete
    cp -R . $out/share/terminal-browser
    makeWrapper $out/share/terminal-browser/bin/terminal-browser $out/bin/terminal-browser \
      --set-default TERMINAL_BROWSER_NO_TELEMETRY 1
    runHook postInstall
  '';

  meta = {
    description = "Chromium in the terminal over the kitty graphics protocol";
    homepage = "https://terminal-browser.com";
    license = lib.licenses.mit;
    mainProgram = "terminal-browser";
    platforms = builtins.attrNames releases;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
