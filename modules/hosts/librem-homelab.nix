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
      sops.templates."acme-cloudflare.env".content = ''
        CF_DNS_API_TOKEN=${config.sops.placeholder.cloudflare-api-token}
        LEGO_DNS_PROPAGATION_WAIT=60s
      '';

      sops.secrets.restic-password = { };

      programs.ssh.knownHosts.storagebox = {
        hostNames = [ "[${storageBox}]:23" ];
        publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICf9svRenC/PLKIL9nk6K/pxQgoiFC41wTNvoIncOxs";
      };

      programs.ssh.extraConfig = ''
        Host ${storageBox}
          Port 23
          IdentityFile /var/lib/restic-storagebox/id_ed25519
          IdentitiesOnly yes
          KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512@openssh.com
          Ciphers aes256-gcm@openssh.com
      '';

      services.restic.backups.storagebox = {
        repository = "sftp:${storageBoxUser}@${storageBox}:restic/librem";
        passwordFile = config.sops.secrets.restic-password.path;
        initialize = true;
        paths = config.homelab.allBackupPaths;
        exclude = config.homelab.backupExclude;
        backupPrepareCommand = config.homelab.backupPrepareCommand;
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
