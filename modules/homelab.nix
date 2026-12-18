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
      sqliteDumpDir = "/var/backup/sqlite";
      postgresDumpDir = "/var/backup/postgres";
      sqliteDumps = lib.concatMap (
        s:
        map (db: {
          inherit db;
          prefix = "${sqliteDumpDir}/${s.name}-";
        }) s.sqliteDatabases
      ) services;
      postgresDumps = lib.concatMap (
        s:
        map (db: {
          inherit db;
          file = "${postgresDumpDir}/${s.name}-${db}.dump";
        }) s.postgresDatabases
      ) services;
      privateOnly = ''
        @outside not remote_ip ${lib.concatStringsSep " " cfg.trustedNetworks}
        abort @outside
      '';
      tlsPolicy = ''
        tls {
          protocols tls1.3
        }
      '';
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
            description = "Environment file with CF_DNS_API_TOKEN for DNS-01.";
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
                  name = lib.mkOption {
                    type = lib.types.str;
                    default = name;
                    readOnly = true;
                  };
                  subdomain = lib.mkOption {
                    type = lib.types.str;
                    default = name;
                  };
                  port = lib.mkOption { type = lib.types.port; };
                  description = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                  };
                  public = lib.mkEnableOption "access from outside trustedNetworks";
                  backupPaths = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                  };
                  sqliteDatabases = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = "SQLite databases backed up through a .backup copy instead of the live file. Shell globs are allowed.";
                  };
                  postgresDatabases = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = "PostgreSQL databases backed up through a pg_dump instead of the live data directory.";
                  };
                  backupExclude = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = "Paths under backupPaths left out of the backup.";
                  };
                };
              }
            )
          );
        };
        trustedNetworks = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          description = "Client ranges allowed to reach services that aren't public.";
        };
        hostNames = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "Every name served by Caddy, for split DNS.";
        };
        privateHostNames = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "Names served only to trustedNetworks, so absent from public DNS.";
        };
        backupPaths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Paths backed up in addition to every service's backupPaths.";
        };
        allBackupPaths = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "backupPaths, every service's backupPaths, and the SQLite copies.";
        };
        backupExclude = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          readOnly = true;
          description = "Live database files, which are backed up through their copies, and every service's backupExclude.";
        };
        backupPrepareCommand = lib.mkOption {
          type = lib.types.lines;
          readOnly = true;
          description = "Script that copies every SQLite and PostgreSQL database consistently.";
        };
      };

      config = {
        homelab.hostNames = [ (fqdn "home") ] ++ map (s: fqdn s.subdomain) services;
        homelab.privateHostNames = [
          (fqdn "home")
        ]
        ++ map (s: fqdn s.subdomain) (lib.filter (s: !s.public) services);
        homelab.trustedNetworks = [
          "127.0.0.0/8"
          "::1/128"
          "100.64.0.0/10"
          "fd7a:115c:a1e0::/48"
        ];
        homelab.allBackupPaths = lib.unique (
          cfg.backupPaths
          ++ lib.concatMap (s: s.backupPaths) services
          ++ lib.optional (sqliteDumps != [ ]) sqliteDumpDir
          ++ lib.optional (postgresDumps != [ ]) postgresDumpDir
        );
        homelab.backupExclude =
          lib.concatMap (d: [
            d.db
            "${d.db}-wal"
            "${d.db}-shm"
            "${d.db}-journal"
          ]) sqliteDumps
          ++ lib.optional (postgresDumps != [ ]) config.services.postgresql.dataDir
          ++ lib.concatMap (s: s.backupExclude) services;
        homelab.backupPrepareCommand = ''
          install -d -m 0700 ${sqliteDumpDir}
          rm -f ${sqliteDumpDir}/*
        ''
        + lib.concatMapStrings (d: ''
          for db in ${d.db}; do
            [ -e "$db" ] || continue
            ${lib.getExe pkgs.sqlite} "$db" ".backup '${d.prefix}$(basename "$db")'"
          done
        '') sqliteDumps
        + lib.optionalString (postgresDumps != [ ]) ''
          install -d -m 0700 ${postgresDumpDir}
          rm -f ${postgresDumpDir}/*
        ''
        + lib.concatMapStrings (d: ''
          ${lib.getExe' pkgs.util-linux "runuser"} -u postgres -- \
            ${lib.getExe' config.services.postgresql.package "pg_dump"} -Fc ${lib.escapeShellArg d.db} \
            > ${d.file}
        '') postgresDumps;

        services.postgresql.package = pkgs.postgresql_19;

        security.acme = {
          acceptTerms = true;
          certs.${cfg.domain} = {
            domain = cfg.domain;
            extraDomainNames = [ "*.${cfg.domain}" ];
            dnsProvider = "cloudflare";
            keyType = "ec384";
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
                ${tlsPolicy}
                ${privateOnly}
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
                extraConfig = ''
                  ${tlsPolicy}
                  ${lib.optionalString (!s.public) privateOnly}
                  reverse_proxy 127.0.0.1:${toString s.port}
                '';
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
