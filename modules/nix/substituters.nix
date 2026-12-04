{
  flake.modules.nixos.base.nix.settings = {
    extra-substituters = [ "https://hazelnusse.cachix.org" ];
    extra-trusted-public-keys = [
      "hazelnusse.cachix.org-1:23tF/zbz44/qx0jLyNnhKMuXeFEI9lbaOy5ajbTh2vs="
    ];
  };
}
