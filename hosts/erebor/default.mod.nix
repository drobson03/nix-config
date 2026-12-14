# erebor: moria's T3 Code box as a Proxmox VE LXC container.
#
# Build the template, then copy it to the Proxmox host's template storage:
#   nix build .#nixosConfigurations.erebor.config.system.build.tarball
#   scp result/tarball/*.tar.xz root@pve:/var/lib/vz/template/cache/erebor.tar.xz
#
# Create it unprivileged, with nesting (systemd in NixOS needs it) and the
# Tailscale TUN device:
#   pct create <vmid> local:vztmpl/erebor.tar.xz \
#     --ostype nixos --unprivileged 1 --features nesting=1 \
#     --hostname erebor --cores 4 --memory 12288 --swap 0 \
#     --rootfs local-lvm:256 --net0 name=eth0,bridge=vmbr0,ip=dhcp,ip6=auto \
#     --dev0 /dev/net/tun --onboot 1
#
# Later changes deploy over SSH instead of a new template:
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
      "${modulesPath}/virtualisation/proxmox-lxc.nix"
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
      # Proxmox writes /etc/systemd/network/eth0.network from the CT's network
      # settings; only the hostname is fixed here.
      proxmoxLXC.manageHostName = true;
      networking.hostName = hostname;

      # Resolve through resolved's stub on loopback, so the user's own DNS
      # queries don't need the LAN resolver the egress filter blocks.
      services.resolved.enable = true;

      # Pinned so the egress filter can match it by number at build time.
      users.users.drobson03.uid = uid;

      # Internet only, as for moria: T3, the agents (running as drobson03) and
      # Nix builds may not open connections to the LAN, Proxmox or other
      # private ranges. System daemons (DNS, Tailscale, SSH) are unaffected.
      # The unprivileged user cannot change this; a Proxmox firewall on the CT
      # adds a layer the container itself cannot touch.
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
