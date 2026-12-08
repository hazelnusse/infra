{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      sops.defaultSopsFile = ../../secrets/librem.yaml;
      sops.secrets.root-password-hash.neededForUsers = true;
      users.users.root.hashedPasswordFile = config.sops.secrets.root-password-hash.path;
      users.mutableUsers = false;
    };
}
