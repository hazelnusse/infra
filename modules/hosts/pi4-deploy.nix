{
  # Built on p14s-personal under boot.binfmt emulation; the GC root keeps
  # that slow build from being collected and redone on the next deploy.
  # LAN fallback when the tailnet is down: deploy-pi4 root@192.168.50.234
  deploy.pi4 = {
    target = "root@pi4.tail.dlpeterson.com";
    gcRoot = true;
  };
}
