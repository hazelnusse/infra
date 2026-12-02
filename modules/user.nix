{ lib, ... }:
{
  options = {
    username = lib.mkOption {
      type = lib.types.str;
      default = "luke";
      description = "Primary user account name for NixOS hosts.";
    };
    authorizedKeys = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOpSgxY5Gz86uTV5LZRyBuTaI0VAaW66oEfYX8pyteCz luke@nixos"
      ];
      description = "SSH public keys of the primary user, authorized wherever that user may log in.";
    };
  };
}
