# erebor: moria's T3 Code box as a Proxmox VE virtual machine. Like moria it
# runs its own kernel, so agent code has to escape KVM to reach the host.
#
# Build the image (a vzdump backup), copy it to the Proxmox host and restore it
# as a new VM, choosing the storage for its disk:
#   nix build .#nixosConfigurations.erebor.config.system.build.VMA
#   scp result/*.vma.zst root@pve:/var/lib/vz/dump/
#   qmrestore /var/lib/vz/dump/vzdump-qemu-erebor.vma.zst <vmid> --unique --storage local-lvm
#
# The disk is only as large as the system; grow it and the root filesystem
# follows on the next boot:
#   qm disk resize <vmid> virtio0 256G
#
# Proxmox's firewall on the VM's NIC is the egress filter the guest cannot
# change: enable it for the VM with an outbound policy of ACCEPT, and add OUT
# rules dropping the LAN and the Proxmox host.
#
# Later changes deploy over SSH instead of a new image:
#   nixos-rebuild switch --flake .#erebor --target-host root@erebor

{inputs, ...}: let
  hostname = "erebor";
  system = "x86_64-linux";
  stateVersion = "26.11";
  uid = 1000;
in {
  flake.nixosModules.host-erebor = {
    config,
    lib,
    modulesPath,
    ...
  }: let
    cfg = config.hosts.erebor;
    nixbldGid = config.ids.gids.nixbld;

    privateRanges = [
      "10.0.0.0/8"
      "100.64.0.0/10"
      "169.254.0.0/16"
      "172.16.0.0/12"
      "192.168.0.0/16"
      "224.0.0.0/4"
    ];
    privateRanges6 =
      [
        "fc00::/7"
        "fe80::/10"
        "ff00::/8"
      ]
      ++ cfg.sitePrefixes6;
  in {
    imports = [
      "${modulesPath}/virtualisation/proxmox-image.nix"
      "${modulesPath}/profiles/qemu-guest.nix"
      # moria takes valinor's pkgs; erebor needs its own unfree allowances.
      inputs.self.nixosModules.nix
      inputs.self.nixosModules.nixvim
      inputs.self.nixosModules.t3code-box
    ];

    options.hosts.erebor.sitePrefixes6 = lib.mkOption {
      type = lib.types.listOf lib.types.singleLineStr;
      default = [];
      example = ["2001:db8:1234:5678::/64"];
      description = ''
        The LAN's global IPv6 prefixes. The private ranges are always blocked,
        but a LAN with public IPv6 is reachable outside them.
      '';
    };

    config = {
      proxmox = {
        filenameSuffix = hostname;
        # Static config rather than cloud-init: the network is plain DHCP and
        # SLAAC, and keys and hostname come from this flake.
        cloudInit.enable = false;
        qemuConf = {
          name = hostname;
          cores = 4;
          memory = 12 * 1024;
        };
        qemuExtraConf = {
          cpu = "host";
          onboot = 1;
          # No ballooning: builds want all of the memory when they run.
          balloon = 0;
        };
      };

      networking.hostName = hostname;
      networking.useNetworkd = true;
      systemd.network.networks."10-uplink" = {
        matchConfig.Type = "ether";
        networkConfig = {
          DHCP = "yes";
          IPv6AcceptRA = true;
        };
      };

      # Resolve through resolved's stub on loopback, so the user's own DNS
      # queries don't need the LAN resolver the egress filter blocks.
      services.resolved.enable = true;

      # Pinned so the egress filter can match it by number at build time.
      users.users.drobson03.uid = uid;

      # Internet only, as for moria: T3, the agents (running as drobson03) and
      # Nix builds may not open connections to the LAN, Proxmox or other
      # private ranges. System daemons (DNS, Tailscale, SSH) are unaffected.
      # The unprivileged user cannot change this, but root in the guest could;
      # the Proxmox firewall on the NIC (see the top of this file) cannot be.
      networking.nftables.enable = true;
      networking.nftables.tables.t3-egress = {
        family = "inet";
        content = ''
          set private4 {
            type ipv4_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " privateRanges} }
          }
          set private6 {
            type ipv6_addr
            flags interval
            elements = { ${lib.concatStringsSep ", " privateRanges6} }
          }

          chain output {
            type filter hook output priority filter; policy accept;
            ct state established,related accept
            oifname "lo" accept
            # Tailnet peers stay reachable, as from moria.
            oifname "tailscale0" accept
            meta skuid ${toString uid} jump restricted
            meta skgid ${toString nixbldGid} jump restricted
          }

          chain restricted {
            ip daddr @private4 reject with icmpx admin-prohibited
            ip6 daddr @private6 reject with icmpx admin-prohibited
          }
        '';
      };

      system.stateVersion = stateVersion;
    };
  };

  flake.nixosConfigurations.${hostname} = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      {nixpkgs.hostPlatform = system;}
      inputs.self.nixosModules.host-erebor
      # The /48 covers whatever /56 or /64 of it the ISP delegates.
      {hosts.erebor.sitePrefixes6 = ["2400:a846:4300::/48"];}
    ];
  };
}
