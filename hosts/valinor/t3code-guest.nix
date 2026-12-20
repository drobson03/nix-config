{
  domain,
  guestAddress,
  guestAddress6,
  hostAddress,
  hostAddress6,
  storeOverlayImage,
  tap,
  tmpImage,
}: {
  config,
  inputs,
  ...
}: {
  imports = with inputs.self.nixosModules; [
    t3code-box
    # Compressed swap in RAM, as on the other hosts; there is no disk swap.
    zram
  ];

  microvm = {
    hypervisor = "cloud-hypervisor";
    vcpu = 4;
    mem = 16 * 1024;
    vsock.cid = 3;

    shares = [
      {
        tag = "ro-store";
        source = "/nix/store";
        mountPoint = "/nix/.ro-store";
        proto = "virtiofs";
      }
    ];

    writableStoreOverlay = "/nix/.rw-store";

    # Sizes are in MiB; images are sparse.
    volumes = [
      {
        image = storeOverlayImage;
        mountPoint = config.microvm.writableStoreOverlay;
        size = 64 * 1024;
      }
      {
        # Root is a tmpfs of half the RAM, so /tmp gets a disk of its own. The host
        # recreates it every start, which also wipes it.
        image = tmpImage;
        mountPoint = "/tmp";
        size = 32 * 1024;
      }
      {
        image = "var.img";
        mountPoint = "/var";
        size = 8 * 1024;
      }
      {
        image = "home.img";
        mountPoint = "/home";
        fsType = "btrfs";
        size = 256 * 1024;
      }
    ];

    interfaces = [
      {
        type = "tap";
        id = tap;
        mac = "02:00:0a:4d:00:02";
      }
    ];
  };

  fileSystems."/home" = {
    neededForBoot = true;
    options = ["compress=zstd" "noatime"];
  };
  fileSystems."/var".neededForBoot = true;

  services.snapper.configs.home = {
    SUBVOLUME = "/home";
    TIMELINE_CREATE = true;
    TIMELINE_CLEANUP = true;
    TIMELINE_LIMIT_HOURLY = 24;
    TIMELINE_LIMIT_DAILY = 7;
    TIMELINE_LIMIT_WEEKLY = 4;
    TIMELINE_LIMIT_MONTHLY = 0;
    TIMELINE_LIMIT_QUARTERLY = 0;
    TIMELINE_LIMIT_YEARLY = 0;
  };

  networking.hostName = "moria";
  networking.domain = domain;
  networking.useNetworkd = true;
  systemd.network.networks."10-uplink" = {
    matchConfig.Type = "ether";
    networkConfig = {
      # A /128: valinor routes only this address, and the rest of the LAN's
      # /64 must go through it too.
      Address = ["${guestAddress}/30" "${guestAddress6}/128"];
      Gateway = [hostAddress hostAddress6];
      # Public resolvers: the LAN router is unreachable from the guest.
      DNS = ["1.1.1.1" "1.0.0.1" "2606:4700:4700::1111" "2606:4700:4700::1001"];
      DHCP = "no";
      IPv6AcceptRA = false;
    };
  };

  # /etc is ephemeral; keep host keys on the persistent /var volume.
  services.openssh.hostKeys = [
    {
      type = "ed25519";
      path = "/var/lib/ssh/ssh_host_ed25519_key";
    }
  ];

  # Root is a tmpfs; build on the overlay volume instead of in RAM.
  nix.settings.build-dir = "/nix/.rw-store/build";
  systemd.tmpfiles.rules = [
    "d /nix/.rw-store/build 0755 root root -"
    "v /home/.snapshots 0750 root root -"
  ];

  system.stateVersion = "25.11";
}
