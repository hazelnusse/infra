{ config, ... }:
let
  inherit (config.flake.modules.nixos) nix-ld;
in
{
  # Keeps cc_kitt's dependencies current (cc_kitt ADR-0006). Renovate acts
  # as the GitHub App hazelnusse-renovate, installed on cc_kitt only; the
  # host supplies the App's private key as the credential github-app-key.
  flake.modules.nixos.renovate =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      app = {
        slug = "hazelnusse-renovate";
        id = "6452531";
        installationId = "199072648";
        botUserId = "375244796";
      };
      # Renovate runs `bazel mod deps` to update MODULE.bazel.lock.
      bazel = pkgs.writeShellScriptBin "bazel" ''
        exec ${lib.getExe pkgs.bazelisk} "$@"
      '';
      bazelrc = pkgs.writeText "bazel.bazelrc" ''
        startup --batch
      '';
      resolvConf = pkgs.writeText "resolv.conf" ''
        nameserver 9.9.9.9
        nameserver 1.1.1.1
        options edns0
      '';
    in
    {
      # cc_kitt's tools/bazel runs the Bazel release bazelisk downloads.
      imports = [ nix-ld ];

      services.renovate = {
        enable = true;
        schedule = "daily";
        # cc_kitt's tools/bazel is a bash script that builds its Bazel
        # wrapper with Nix.
        runtimePackages = [
          pkgs.bash
          config.nix.package
          pkgs.bazelisk
          bazel
        ];
        settings = {
          platform = "github";
          repositories = [ "hazelnusse/cc_kitt" ];
          username = "${app.slug}[bot]";
          gitAuthor = "${app.slug}[bot] <${app.botUserId}+${app.slug}[bot]@users.noreply.github.com>";
          onboarding = false;
          requireConfig = "required";
          # Use the tools above instead of installing Renovate's own.
          binarySource = "global";
          allowedUnsafeExecutions = [ "bazelModDeps" ];
          allowedCommands = [ "^bazelisk run //tools:preset\\.update$" ];
        };
      };

      # Mint a one-hour installation token on each run, so no long-lived
      # token exists.
      systemd.services.renovate.script = lib.mkForce ''
        RENOVATE_TOKEN="$(${lib.getExe pkgs.gh-token} generate \
          --app-id ${app.id} \
          --installation-id ${app.installationId} \
          --key "$CREDENTIALS_DIRECTORY/github-app-key" \
          --token-only)"
        export RENOVATE_TOKEN
        exec ${lib.getExe config.services.renovate.package}
      '';

      # Renovate runs new upstream code when it regenerates cc_kitt's
      # lockfile and preset, before anyone has reviewed the update. Keep it
      # off loopback, the LAN and the tailnet: it reaches only the internet.
      systemd.services.renovate.serviceConfig = {
        IPAddressDeny = [
          "localhost"
          "link-local"
          "multicast"
          "10.0.0.0/8"
          "172.16.0.0/12"
          "192.168.0.0/16"
          "100.64.0.0/10"
          "fc00::/7"
        ];
        BindReadOnlyPaths = [
          # Bazel's client talks to its server over loopback; run it
          # without a server instead.
          "${bazelrc}:/etc/bazel.bazelrc"
          # Nix resolves names itself from resolv.conf, and the LAN's DNS
          # server is out of reach. Most tools resolve through nscd's
          # socket instead, which still works.
          "${resolvConf}:/etc/resolv.conf"
        ];
        # Bazel and its downloads run from the state directory, which
        # systemd mounts noexec for a dynamic user.
        ExecPaths = [ "/var/lib/renovate" ];
      };

      systemd.timers.renovate.timerConfig = {
        Persistent = true;
        RandomizedDelaySec = "1h";
      };
    };
}
