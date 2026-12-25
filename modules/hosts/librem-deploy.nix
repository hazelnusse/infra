{
  # LAN fallback when the tailnet is down: deploy-librem root@192.168.50.42
  deploy.librem = {
    target = "root@librem.tail.dlpeterson.com";
    gcRoot = true;
  };
}
