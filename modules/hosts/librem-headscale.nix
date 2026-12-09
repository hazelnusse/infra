{ config, ... }:
let
  inherit (config.flake.modules.nixos) headscale tailscale;
in
{
  configurations.nixos.librem.module =
    { config, lib, ... }:
    {
      imports = [
        headscale
        tailscale
      ];

      sops.secrets.headscale-oidc-secret.owner = config.services.headscale.user;

      services.headscale.settings.oidc = {
        issuer = "https://id.${config.homelab.domain}";
        client_id = "cfb68f61-1e48-46cb-9303-8ffce63c6559";
        client_secret_path = config.sops.secrets.headscale-oidc-secret.path;
        pkce.enabled = true;
        email_verified_required = false;
      };

      services.headscale.settings.dns.nameservers.global = [ "100.64.0.4" ];

      services.headscale.settings.dns.extra_records = lib.concatMap (name: [
        {
          inherit name;
          type = "A";
          value = "100.64.0.1";
        }
        {
          inherit name;
          type = "AAAA";
          value = "fd7a:115c:a1e0::1";
        }
      ]) config.homelab.privateHostNames;

      systemd.services.headscale = {
        after = [
          "pocket-id.service"
          "caddy.service"
        ];
        wants = [ "pocket-id.service" ];
      };
    };
}
