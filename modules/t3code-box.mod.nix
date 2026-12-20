{inputs, ...}: {
  # A dedicated, isolated T3 Code machine: the T3 server and agent CLIs run as
  # an unprivileged user with SSH-key-only access. Shared by moria (microVM on
  # valinor) and erebor (Proxmox LXC); each adds its own platform, storage and
  # network isolation.
  flake.nixosModules.t3code-box = {
    lib,
    pkgs,
    ...
  }: let
    admins = (import ../keys.nix).drobson03;
    user = "drobson03";
    fullName = "Darcy Robson";
    vcsEmail = "17976794+drobson03@users.noreply.github.com";
    signingKey = "~/.ssh/id_ed25519.pub";
    port = 3773;
    llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
  in {
    imports = with inputs.self.nixosModules; [
      ghostty
      home-manager
      t3code-server
      # Compressed swap in RAM, as on the other hosts; neither box has disk swap.
      zram
    ];

    networking.firewall.allowedTCPPorts = [port];

    # Log in once with `sudo tailscale up`; state persists in /var/lib.
    # Leave --accept-routes off: subnet routes would let the box reach the LAN
    # around its internet-only filtering.
    services.tailscale = {
      enable = true;
      openFirewall = true;
    };

    time.timeZone = "Australia/Brisbane";
    i18n.defaultLocale = "en_AU.UTF-8";

    services.openssh = {
      enable = true;
      settings.PasswordAuthentication = false;
    };

    users.mutableUsers = false;
    users.users.root.openssh.authorizedKeys.keys = admins;
    # SSH keys only and no wheel: nix-config's user-drobson03 needs an agenix
    # password the box cannot decrypt, and agents must not get root.
    users.users.${user} = {
      isNormalUser = true;
      description = fullName;
      openssh.authorizedKeys.keys = admins;
    };

    home-manager.sharedModules = with inputs.self.homeModules; [
      preset-server
      pi
      {
        home.packages = [
          # Interactive `agy`. T3 Code's ACP driver finds it through the
          # `agy_acp_server.par` shim that nix-config's t3code-server module adds.
          llmAgents.antigravity-cli
          llmAgents.claude-code
          llmAgents.codex
        ];
        home.stateVersion = "25.11";
      }
    ];

    home-manager.users.${user} = {
      # Commits need ~/.ssh/id_ed25519 generated inside the box.
      programs.git = {
        settings.user.name = fullName;
        settings.user.email = vcsEmail;
        signing.key = signingKey;
      };

      programs.jujutsu.settings = {
        user.name = fullName;
        user.email = vcsEmail;
        signing.key = signingKey;
      };

      # Share one pnpm virtual store across every checkout and worktree.
      xdg.configFile."pnpm/config.yaml".text = ''
        virtualStoreType: global
      '';

      # The server preset assumes zsh; use bash here so starship, atuin and
      # direnv hook into it instead.
      programs.bash.enable = true;
      programs.zsh.enable = lib.mkForce false;
      programs.tmux.shell = lib.mkForce "${pkgs.bashInteractive}/bin/bash";

      # Drop the preset's cat/less -> bat aliases.
      home.shellAliases = lib.mkForce {};
    };

    nix.settings.experimental-features = ["flakes" "nix-command"];
    nix.gc = {
      automatic = true;
      dates = "weekly";
    };

    programs.git.enable = true;
    environment.systemPackages = with pkgs; [
      gh
      jq
    ];

    services.t3code-server.user = user;
    # The module keeps T3 Code's default bind addresses; listen on every
    # address so remote access works however T3 classifies the box's address.
    # "::" is dual-stack.
    systemd.services.t3code-server.environment.T3CODE_HOST = "::";
  };
}
