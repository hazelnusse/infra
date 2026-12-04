{
  flake.wrappers.git =
    { wlib, pkgs, ... }:
    let
      difft = "-c diff.external=${pkgs.difftastic}/bin/difft";
    in
    {
      imports = [ wlib.wrapperModules.git ];
      settings = {
        user.name = "Luke Peterson";
        user.email = "hazelnusse@gmail.com";
        init.defaultBranch = "main";
        alias = {
          ddiff = "${difft} diff";
          dshow = "${difft} show --ext-diff";
          dlog = "${difft} log -p --ext-diff";
        };
      };
      configFile.content = ''
        [include]
        	path = ~/.config/git/local
      '';
    };
}
