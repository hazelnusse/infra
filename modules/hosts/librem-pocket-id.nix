{ config, ... }:
let
  inherit (config.flake.modules.nixos) pocket-id;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    {
      imports = [ pocket-id ];
      sops.secrets.pocket-id-encryption-key = { };
      services.pocket-id.credentials.ENCRYPTION_KEY = config.sops.secrets.pocket-id-encryption-key.path;
    };
}
