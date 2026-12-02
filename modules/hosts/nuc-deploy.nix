{
  # nuc's SSH user isn't root (see modules/wrappers/ssh.nix) and its sudo
  # needs a password. Substitutes let nuc fetch from the binary cache
  # itself instead of receiving paths from this host over wifi.
  deploy.nuc = {
    target = "luke@192.168.50.61";
    sudo = true;
    useSubstitutes = true;
  };
}
