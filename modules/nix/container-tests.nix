{
  flake.modules.nixos.pc.nix.settings = {
    auto-allocate-uids = true;
    extra-experimental-features = [
      "auto-allocate-uids"
      "cgroups"
    ];
    extra-system-features = [ "uid-range" ];
  };
}
