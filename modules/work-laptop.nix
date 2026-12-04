{
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      packages.workLaptop = pkgs.buildEnv {
        name = "work-laptop";
        paths = config.packageSets.workLaptop;
      };
      checks = lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        workLaptop = config.packages.workLaptop;
      };
    };
}
