{
  # Built on p14s-personal under boot.binfmt emulation; the GC root keeps
  # that slow build from being collected and redone on the next deploy.
  deploy.pi4 = {
    target = "root@192.168.50.234";
    gcRoot = true;
  };
}
