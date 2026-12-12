# Standalone home-manager for Darcy's work login (`darcyr`, an Entra account
# on the Veracity fleet host VT-DEV-01). The fleet owns the system; this owns
# only the home directory:
#
#   home-manager switch --flake github:drobson03/nix-config#darcyr
#
# Under NixOS, the preset-desktop and niri/stylix nixosModules inject a lot of
# this through home-manager.sharedModules. Standalone gets none of that, so
# the pieces are wired in explicitly here.
{
  inputs,
  lib,
  ...
}: let
  system = "x86_64-linux";
  username = "darcyr";
  fullName = "Darcy Robson";
  # Personal identity for now; switch to the work address if commits from this
  # machine should be attributed to Veracity.
  vcsEmail = "17976794+drobson03@users.noreply.github.com";
  signingKey = "~/.ssh/id_ed25519.pub";

  # What the NixOS side collects in `unfree.allowedNames`.
  unfreeNames = [
    "obsidian"
    # nixvim (also allowed inside nixvim's own nixpkgs; see nixvim.mod.nix)
    "intelephense"
    "nvim-vtsls"
    "telescope-sg"
  ];

  pkgs = import inputs.nixpkgs {
    inherit system;
    # The system's niri is niri-unstable from this overlay; validate the
    # config against the same build.
    overlays = [inputs.niri.overlays.niri];
    config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) unfreeNames;
  };

  llm-agents = inputs.llm-agents.packages.${system};
in {
  flake.homeConfigurations.${username} = inputs.home-manager.lib.homeManagerConfiguration {
    inherit pkgs;
    modules = with inputs.self.homeModules; [
      # Supplied by the NixOS stylix/niri/agenix modules on NixOS hosts.
      stylix
      inputs.niri.homeModules.config
      inputs.niri.homeModules.stylix
      agenix

      preset-desktop

      # What darcy-thinkpad adds through sharedModules.
      agent-toolbox
      anomaly-hex
      bluetooth
      obsidian
      pi
      t3code
      vim-mode

      {
        home.username = username;
        home.homeDirectory = "/home/${username}";
        home.stateVersion = "26.11";

        programs.home-manager.enable = true;

        programs.niri.package = pkgs.niri-unstable;

        home.packages = [
          pkgs.teams-for-linux
          pkgs.github-cli

          llm-agents.chatgpt
          llm-agents.antigravity-cli
          llm-agents.claude-code
          llm-agents.codex
        ];

        programs.chromium.package = lib.mkForce inputs.nur.legacyPackages.${system}.repos.Ev357.helium;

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

        home.shellAliases.ls = "eza --git --icons -h";
        home.shellAliases.find = "fd";

        # ThinkPad P14s Gen 6 panel and the desk monitor above it.
        programs.niri.settings.outputs = {
          "HP Inc. HP P24 G5 CNC3291ZLV" = {
            mode = {
              width = 1920;
              height = 1080;
              refresh = 74.973;
            };
            position = {
              x = 0;
              y = 0;
            };
          };

          "Lenovo Group Limited MNE007JA1-3 Unknown" = {
            scale = 1.0;
            position = {
              x = 0;
              y = 1080;
            };
          };
        };
      }
    ];
  };
}
