{
  perSystem =
    { config, pkgs, ... }:
    {
      packages.workLaptop = pkgs.buildEnv {
        name = "work-laptop";
        paths = config.packageSets.workLaptop;
      };
    };
}
