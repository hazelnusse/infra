{ config, ... }:
let
  inherit (config.flake.modules.nixos) homelab;
in
{
  configurations.nixos.librem.module =
    { config, ... }:
    let
      storageBox = "u744022.your-storagebox.de";
      storageBoxUser = "u744022";
    in
    {
      imports = [ homelab ];

      homelab = {
        domain = "dlpeterson.com";
        lanAddress = "192.168.50.42";
        acme = {
          credentialsFile = config.sops.templates."acme-cloudflare.env".path;
        };
        backupPaths = [ "/var/lib/withings-sync" ];
        trustedNetworks = [ "192.168.50.0/24" ];
      };

      sops.secrets.cloudflare-api-token = { };
      sops.secrets.acme-email = { };
      sops.templates."acme-cloudflare.env".content = ''
        CF_DNS_API_TOKEN=${config.sops.placeholder.cloudflare-api-token}
        LEGO_EMAIL=${config.sops.placeholder.acme-email}
        LEGO_DNS_PROPAGATION_WAIT=60s
      '';

      sops.secrets.restic-password = { };
      sops.secrets.storagebox-ssh-key = { };

      programs.ssh.knownHosts.storagebox = {
        hostNames = [ "[${storageBox}]:23" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICf9svRenC/PLKIL9nk6K/pxQgoiFC41wTNvoIncOxs";
      };

      services.restic.backups.storagebox = {
        repository = "sftp:${storageBoxUser}@${storageBox}:restic/librem";
        passwordFile = config.sops.secrets.restic-password.path;
        initialize = true;
        paths = config.homelab.allBackupPaths;
        exclude = config.homelab.backupExclude;
        backupPrepareCommand = config.homelab.backupPrepareCommand;
        extraOptions = [
          "sftp.command='ssh -p 23 -i ${config.sops.secrets.storagebox-ssh-key.path} -o IdentitiesOnly=yes ${storageBoxUser}@${storageBox} -s sftp'"
        ];
        timerConfig = {
          OnCalendar = "03:00";
          RandomizedDelaySec = "30m";
          Persistent = true;
        };
        pruneOpts = [
          "--keep-daily 7"
          "--keep-weekly 5"
          "--keep-monthly 12"
        ];
        runCheck = true;
        checkOpts = [ "--read-data-subset=5%" ];
      };
    };
}
