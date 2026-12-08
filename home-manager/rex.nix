{
  config,
  lib,
  inputs,
  isDarwin,
  isOmarchy,
  ...
}:

let
  # config/rex/link-view-watch.lua: opens clicked links in terminal-browser and
  # saves mouse selections for ctrl+a o. rex.on only runs under `rex do`, so it
  # is a service; --all hears every session, and it restarts with the server.
  linkViewWatch = ../config/rex/link-view-watch.lua;
in
{
  imports = [ inputs.rex.homeManagerModules.default ];

  config = lib.mkMerge [
    # Rex personal server on Omarchy, reachable from the Mac app as its own
    # tailnet device (built-in Tailscale, https://blade-rex.<tailnet>.ts.net).
    # First start prints a sign-in link in `rex server status`. The user service
    # stops on logout unless `loginctl enable-linger` was run once.
    (lib.mkIf isOmarchy {
      services.rex = {
        enable = true;
        tailscale = {
          enable = true;
          hostname = "blade-rex";
        };
      };

      # The guard needs programs.ssh, which would make ~/.ssh/config a
      # home-manager symlink. Run `rex terminfo setup` once instead.
      programs.rex.sshGuard = false;

      systemd.user.services.rex-link-view = {
        Unit = {
          Description = "Rex link-view watcher (clicked links, selections)";
          After = [ "rex.service" ];
          Wants = [ "rex.service" ];
        };
        Service = {
          ExecStart = "${config.services.rex.package}/bin/rex do --all ${linkViewWatch}";
          Restart = "always";
          RestartSec = 5;
        };
        Install.WantedBy = [ "default.target" ];
      };
    })

    # The Mac app ships its own server and CLI; use its current one.
    (lib.mkIf isDarwin {
      launchd.agents.rex-link-view = {
        enable = true;
        config = {
          ProgramArguments = [
            "${config.home.homeDirectory}/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
            "do"
            "--all"
            "${linkViewWatch}"
          ];
          RunAtLoad = true;
          KeepAlive = true;
          ThrottleInterval = 10;
          StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/rex-link-view.log";
        };
      };
    })
  ];
}
