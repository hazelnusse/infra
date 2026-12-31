{
  flake.modules.nixos.laptop-power =
    { config, ... }:
    let
      bootctl = "${config.systemd.package}/bin/bootctl";
      clear = [
        ''${bootctl} set-oneshot ""''
        ''${bootctl} set-timeout ""''
      ];
    in
    {
      systemd.services.resume-current-generation = {
        description = "Boot the running generation without a menu on resume";
        wantedBy = [ "sleep.target" ];
        before = [ "sleep.target" ];
        unitConfig.StopWhenUnneeded = true;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          # set-timeout-oneshot would force the menu on, whatever its value
          ExecStart = [
            "${bootctl} set-oneshot @current"
            "${bootctl} set-timeout 0"
          ];
          ExecStop = clear;
        };
      };

      systemd.services.clear-resume-boot-settings = {
        description = "Clear boot settings left over from a failed resume";
        wantedBy = [ "multi-user.target" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = clear;
        };
      };

      services.power-profiles-daemon.enable = false;

      services.logind.settings.Login = {
        HandleLidSwitch = "suspend-then-hibernate";
        HandleLidSwitchExternalPower = "suspend-then-hibernate";
        HandleLidSwitchDocked = "ignore";
      };

      systemd.sleep.settings.Sleep.HibernateDelaySec = "30min";

      systemd.tmpfiles.rules = [ "w /sys/power/pm_async - - - - 0" ];

      services.tlp = {
        enable = true;
        settings = {
          CPU_SCALING_GOVERNOR_ON_AC = "performance";
          CPU_SCALING_GOVERNOR_ON_BAT = "powersave";

          CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
          CPU_ENERGY_PERF_POLICY_ON_BAT = "power";

          CPU_BOOST_ON_AC = 1;
          CPU_BOOST_ON_BAT = 0;

          PLATFORM_PROFILE_ON_AC = "performance";
          PLATFORM_PROFILE_ON_BAT = "low-power";

          RADEON_DPM_PERF_LEVEL_ON_AC = "auto";
          RADEON_DPM_PERF_LEVEL_ON_BAT = "low";

          PCIE_ASPM_ON_AC = "default";
          PCIE_ASPM_ON_BAT = "powersupersave";
          USB_AUTOSUSPEND = 1;

          START_CHARGE_THRESH_BAT0 = 40;
          STOP_CHARGE_THRESH_BAT0 = 80;
        };
      };
    };
}
