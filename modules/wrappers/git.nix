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
        # Reach GitHub over HTTPS with gh's token: port 22 is blocked on
        # some networks. The empty helper clears any helper set before it.
        url."https://github.com/".insteadOf = "git@github.com:";
        credential."https://github.com".helper = [
          ""
          "!${pkgs.gh}/bin/gh auth git-credential"
        ];
      };
      configFile.content = ''
        [include]
        	path = ~/.config/git/local
      '';
    };
}
