{
  flake.modules.nixos.withings-sync =
    { lib, pkgs, ... }:
    let
      package = pkgs.python3Packages.withings-sync;
      stateDir = "/var/lib/withings-sync";
      garminLogin =
        pkgs.writers.writePython3Bin "withings-sync-garmin-login"
          {
            libraries = [ package ];
          }
          ''
            import getpass
            import os

            from withings_sync.garmin import GarminConnect

            user = os.environ.get("GARMIN_USERNAME") or input("Garmin username: ")
            garmin = GarminConnect(config_folder="${stateDir}")
            garmin.login(user, getpass.getpass("Garmin password: "))
            print("Garmin tokens saved")
          '';
    in
    {
      users.users.withings-sync = {
        isSystemUser = true;
        group = "withings-sync";
        home = stateDir;
      };
      users.groups.withings-sync = { };

      systemd.tmpfiles.rules = [ "d ${stateDir} 0700 withings-sync withings-sync -" ];

      environment.systemPackages = [
        package
        garminLogin
      ];

      systemd.services.withings-sync = {
        description = "Sync Withings measurements to Garmin Connect";
        wants = [ "network-online.target" ];
        after = [ "network-online.target" ];
        serviceConfig = {
          Type = "oneshot";
          User = "withings-sync";
          Group = "withings-sync";
          StateDirectory = "withings-sync";
          StateDirectoryMode = "0700";
          ExecStart = "${lib.getExe package} --config-folder ${stateDir}";
          CapabilityBoundingSet = "";
          LockPersonality = true;
          NoNewPrivileges = true;
          PrivateDevices = true;
          PrivateTmp = true;
          ProtectClock = true;
          ProtectControlGroups = true;
          ProtectHome = true;
          ProtectHostname = true;
          ProtectKernelLogs = true;
          ProtectKernelModules = true;
          ProtectKernelTunables = true;
          ProtectSystem = "strict";
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          RestrictNamespaces = true;
          RestrictRealtime = true;
          RestrictSUIDSGID = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = [ "@system-service" ];
        };
      };

      systemd.timers.withings-sync = {
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = "00/3:00";
          RandomizedDelaySec = "1h";
          Persistent = true;
        };
      };
    };
}
