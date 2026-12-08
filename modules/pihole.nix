{
  flake.modules.nixos.pihole =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      allowlist = pkgs.writeText "pihole-allowlist" ''
        aic-common.lgthinq.com
        common.iot.aic.lgthinq.com
      '';
    in
    {
      services.pihole-ftl = {
        enable = true;
        openFirewallDNS = true;
        openFirewallWebserver = true;
        settings.dns.queryLogging = false;
        settings.dns.upstreams = [
          "9.9.9.9" # Quad9
          "1.1.1.1" # Cloudflare
          "8.8.8.8" # Google
          "1.0.0.1" # Cloudflare (secondary)
        ];
        lists = [
          {
            url = "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts";
            description = "Steven Black's unified adlist";
          }
          {
            url = "file:///etc/pihole/allowlist.txt";
            type = "allow";
            description = "Local allowlist (LG ThinQ onboarding)";
          }
        ];
      };

      services.pihole-web = {
        enable = true;
        ports = [ 80 ];
      };

      environment.etc."pihole/allowlist.txt".source = allowlist;

      systemd.services.pihole-ftl-setup.restartTriggers = [ allowlist ];
      systemd.services.pihole-ftl-setup.serviceConfig.RemainAfterExit = true;

      # Upstream's setup only adds services.pihole-ftl.lists entries to
      # gravity.db and never removes them, so a list dropped from (or
      # whose URL changed in) the config would otherwise stay in use.
      # Delete every list not configured here before setup runs; its own
      # `pihole -g` then rebuilds gravity from exactly these lists. This
      # also removes any list added through the web admin.
      systemd.services.pihole-ftl-setup.serviceConfig.ExecStartPre =
        let
          cfg = config.services.pihole-ftl;
          sqlString = s: "'${lib.replaceStrings [ "'" ] [ "''" ] s}'";
          typeId = type: if type == "allow" then "1" else "0";
          configured = lib.concatMapStringsSep ", " (
            list: "(${sqlString list.url}, ${typeId list.type})"
          ) cfg.lists;
          pruneLists = pkgs.writeShellScript "prune-pihole-lists" ''
            set -euo pipefail
            db=${lib.escapeShellArg cfg.settings.files.gravity}
            [ -f "$db" ] || exit 0
            ${lib.getExe pkgs.sqlite} "$db" ${lib.escapeShellArg ''
              DELETE FROM adlist
              WHERE (address, type) NOT IN (VALUES ${configured})
              RETURNING 'Removed list: ' || address;
            ''}
          '';
        in
        [ "${pruneLists}" ];

      # Upstream's pihole-ftl-setup script only signals FTL to reload
      # gravity.db in the "database doesn't exist yet" branch -- the
      # normal "refresh gravity on every boot" path at the end (`pihole
      # -g`) rebuilds the database but never tells the already-running
      # FTL daemon to pick it up, so blocking silently goes stale on
      # every reboot until something restarts pihole-ftl (confirmed
      # live: doubleclick.net resolved to a real IP after a reboot,
      # despite gravity having rebuilt successfully with fresh domains;
      # a plain `systemctl restart pihole-ftl` fixed it instantly).
      # This replicates the same SIGRTMIN reload signal upstream already
      # uses for the other case, unconditionally after every setup run.
      systemd.services.pihole-ftl-setup.serviceConfig.ExecStartPost =
        let
          reloadFtl = pkgs.writeShellScript "reload-pihole-ftl" ''
            set -euo pipefail
            pid="$(systemctl show --property MainPID --value pihole-ftl.service)"
            kill -s SIGRTMIN "$pid"
          '';
        in
        [ "${reloadFtl}" ];
    };
}
