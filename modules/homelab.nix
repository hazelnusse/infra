{
  flake.modules.nixos.homelab =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.homelab;
      services = lib.attrValues cfg.services;
      fqdn = sub: "${sub}.${cfg.domain}";
      indexPage = pkgs.writeTextDir "index.html" ''
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>${cfg.domain}</title>
        <style>
          body { font-family: system-ui, sans-serif; max-width: 40rem; margin: 2rem auto; padding: 0 1rem; }
          li { margin: 0.5rem 0; }
        </style>
        </head>
        <body>
        <h1>${cfg.domain}</h1>
        <ul>
        ${lib.concatMapStrings (s: ''
          <li><a href="https://${fqdn s.subdomain}">${lib.escapeXML s.subdomain}</a> - ${lib.escapeXML s.description}</li>
        '') (lib.sortOn (s: s.subdomain) services)}
        </ul>
        </body>
        </html>
      '';
    in
    {
      options.homelab = {
        domain = lib.mkOption {
          type = lib.types.str;
          description = "Domain under which services get subdomains.";
        };
        lanAddress = lib.mkOption {
          type = lib.types.str;
          description = "LAN address that service names resolve to.";
        };
        acme = {
          credentialsFile = lib.mkOption {
            type = lib.types.path;
            description = "Environment file with CF_DNS_API_TOKEN for DNS-01 and LEGO_EMAIL.";
          };
          staging = lib.mkEnableOption "the Let's Encrypt staging server";
        };
        services = lib.mkOption {
          default = { };
          description = "Web services exposed as https://<subdomain>.<domain>.";
          type = lib.types.attrsOf (
            lib.types.submodule (
              { name, ... }:
              {
                options = {
                  subdomain = lib.mkOption {
                    type = lib.types.str;
                    default = name;
                  };
                  port = lib.mkOption { type = lib.types.port; };
                  description = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                  };
                  backupPaths = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                  };
                };
              }
            )
          );
        };
        hostNames = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "Every name served by Caddy, for split DNS.";
        };
        backupPaths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Paths backed up in addition to every service's backupPaths.";
        };
        allBackupPaths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "backupPaths plus every service's backupPaths.";
        };
      };

      config = {
        homelab.hostNames = [ (fqdn "home") ] ++ map (s: fqdn s.subdomain) services;
        homelab.allBackupPaths = lib.unique (cfg.backupPaths ++ lib.concatMap (s: s.backupPaths) services);

        security.acme = {
          acceptTerms = true;
          certs.${cfg.domain} = {
            domain = cfg.domain;
            extraDomainNames = [ "*.${cfg.domain}" ];
            dnsProvider = "cloudflare";
            environmentFile = cfg.acme.credentialsFile;
            group = config.services.caddy.group;
            server = lib.mkIf cfg.acme.staging "https://acme-staging-v02.api.letsencrypt.org/directory";
          };
        };

        services.caddy = {
          enable = true;
          virtualHosts = {
            ${fqdn "home"} = {
              useACMEHost = cfg.domain;
              extraConfig = ''
                root * ${indexPage}
                file_server
              '';
            };
          }
          // lib.listToAttrs (
            map (
              s:
              lib.nameValuePair (fqdn s.subdomain) {
                useACMEHost = cfg.domain;
                extraConfig = "reverse_proxy 127.0.0.1:${toString s.port}";
              }
            ) services
          );
        };

        networking.firewall.allowedTCPPorts = [
          80
          443
        ];
      };
    };
}
