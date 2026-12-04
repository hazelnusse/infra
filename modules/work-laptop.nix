{
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      x86_64 = pkgs.stdenv.hostPlatform.system == "x86_64-linux";
    in
    {
      packages = lib.optionalAttrs x86_64 {
        workLaptop = pkgs.buildEnv {
          name = "work-laptop";
          paths = config.packageSets.workLaptop;
        };
      };
      checks = lib.optionalAttrs x86_64 {
        inherit (config.packages) workLaptop;
      };
    };
}
