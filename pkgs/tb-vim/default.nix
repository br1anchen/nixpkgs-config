{
  bun,
  cctools,
  darwin,
  fetchFromGitHub,
  lib,
  stdenvNoCC,
}:

# Vim keys for terminal-browser, from the vim/ package of my fork. It attaches
# to the browser over CDP; the stock terminal-browser package is unchanged.
# `bun build --compile` appends the script to a bun binary, so stripping or
# fixup would cut it off, and on macOS the result needs signing again.
stdenvNoCC.mkDerivation {
  pname = "tb-vim";
  version = "0-unstable-2026-12-08";

  src = fetchFromGitHub {
    owner = "br1anchen";
    repo = "terminal-browser";
    rev = "8e159f84046e87c4e3906bd56c9db154b6cf5dd2";
    hash = "sha256-HoAomx/SxvClFow/64H7VljebyjWK96A6vLHx6/IVj0=";
  };

  sourceRoot = "source/vim";

  nativeBuildInputs = [ bun ] ++ lib.optionals stdenvNoCC.hostPlatform.isDarwin [
    cctools
    darwin.sigtool
  ];

  dontConfigure = true;
  dontStrip = true;
  dontFixup = true;

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    bun build src/main.ts --compile --outfile tb-vim
  ''
  + lib.optionalString stdenvNoCC.hostPlatform.isDarwin ''
    codesign --force --sign - tb-vim
  ''
  + ''
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 tb-vim $out/bin/tb-vim
    runHook postInstall
  '';

  meta = {
    description = "Vim mode for terminal-browser over the Chrome DevTools Protocol";
    homepage = "https://github.com/br1anchen/terminal-browser";
    license = lib.licenses.mit;
    mainProgram = "tb-vim";
    platforms = bun.meta.platforms;
  };
}
