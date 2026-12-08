# When you add custom packages, list them here
# These are similar to nixpkgs packages
{
  inputs,
  pkgs,
}:
{
  # example = pkgs.callPackage ./example { };
  jj-spr = pkgs.callPackage ./jj-spr { };
  muse-code = pkgs.callPackage ./muse-code { };
  herdr = pkgs.callPackage ./herdr {
    upstream = inputs.herdr.packages.${pkgs.stdenv.hostPlatform.system}.herdr;
  };
  pi-coding-agent = pkgs.callPackage ./pi-coding-agent { };
  plannotator = pkgs.callPackage ./plannotator { };
  plannotator-pi-extension = pkgs.callPackage ./plannotator-pi-extension { };
  rtk = pkgs.callPackage ./rtk { };
  tb-vim = pkgs.callPackage ./tb-vim { };
  terminal-browser = pkgs.callPackage ./terminal-browser { };
  "safe-chain" = pkgs.callPackage ./safe-chain { };
  vim-herdr-navigation = pkgs.callPackage ./vim-herdr-navigation {
    src = inputs.vim-herdr-navigation-src;
  };
  weave = pkgs.callPackage ./weave { };
}
