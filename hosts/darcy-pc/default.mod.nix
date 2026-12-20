{inputs, ...}: let
  hostname = "darcy-pc";
in {
  flake.nixosConfigurations.${hostname} = let
    system = "x86_64-linux";
    stateVersion = "26.11";
  in
    inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      modules = with inputs.self.nixosModules; [
        {nixpkgs.hostPlatform = system;}

        bluetooth
        docker
        obsidian
        nixvim
        preset-desktop
        t3code
        tailscale

        user-drobson03
        user-root

        {
          home-manager.sharedModules = [inputs.self.homeModules.pi];

          nix.settings = {
            extra-substituters = ["https://cache.numtide.com"];
            extra-trusted-public-keys = [
              "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
            ];
          };
        }

        ./audio.nix
        ./hardware.nix
        (import ./packages.nix {inherit inputs;})
        (import ./prismlauncher.nix {inherit inputs;})

        {
          home-manager.sharedModules = with inputs.self.homeModules; [
            anomaly-hex
            vim-mode

            ({pkgs, ...}: {
              home.packages = [
                inputs.nur.legacyPackages.${pkgs.stdenv.hostPlatform.system}.repos.Ev357.helium
                inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.antigravity-cli
                inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.claude-code
              ];
            })
            {home.stateVersion = stateVersion;}
          ];

          hardware.keyboard.qmk.enable = true;

          services.scx-loader.config.default_mode = "Gaming";

          system.stateVersion = stateVersion;

          networking.hostName = hostname;

          time.timeZone = "Australia/Brisbane";
          i18n.defaultLocale = "en_AU.UTF-8";
        }
      ];
    };
}
