{
  configurations.nixos.pi4.module = {
    boot.loader.generic-extlinux-compatible.configurationLimit = 5;

    services.journald.settings.Journal.SystemMaxUse = "200M";
  };
}
