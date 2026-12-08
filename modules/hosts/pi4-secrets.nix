{
  configurations.nixos.pi4.module =
    { config, ... }:
    {
      sops.defaultSopsFile = ../../secrets/pi4.yaml;
      # Without this, the secret decrypts to /run/secrets *after* user/shadow
      # activation already ran, so hashedPasswordFile below silently never
      # takes effect (confirmed live: /run/secrets/root-password-hash had
      # the right hash, but /etc/shadow's root entry didn't match it).
      sops.secrets.root-password-hash.neededForUsers = true;

      users.users.root.hashedPasswordFile = config.sops.secrets.root-password-hash.path;

      # neededForUsers alone wasn't enough (still confirmed live): under the
      # default mutableUsers = true, hashedPasswordFile only ever applies
      # the *first* time an account is created -- and root always
      # pre-exists, so it was never actually "created" from NixOS's point
      # of view, meaning it would never take effect regardless of ordering.
      # false makes it enforced on every activation instead. Safe here:
      # this host has no other interactive users, and root already has
      # both a password and an SSH key, satisfying the module's own
      # lockout-prevention assertion.
      users.mutableUsers = false;

      # FTL reads FTLCONF_<section>_<key> environment variables at startup
      # and hashes webserver.api.password itself. A value set this way
      # can't be changed through the API, web UI or `pihole setpassword`,
      # so the sops secret stays the single source of truth. FTL has no
      # *_FILE variant, hence the template. systemd reads EnvironmentFile
      # as root, so the secret keeps sops-nix's root-only default. The
      # value is unquoted: it must not contain quotes, backslashes or
      # leading/trailing whitespace.
      sops.secrets.pihole-admin-password = { };
      sops.templates."pihole-ftl.env" = {
        content = ''
          FTLCONF_webserver_api_password=${config.sops.placeholder.pihole-admin-password}
        '';
        restartUnits = [ "pihole-ftl.service" ];
      };
      systemd.services.pihole-ftl.serviceConfig.EnvironmentFile =
        config.sops.templates."pihole-ftl.env".path;
    };
}
