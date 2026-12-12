{inputs, ...}: let
  # The theme, shared by NixOS hosts (which pass it on to their home-manager
  # users) and standalone home-manager configurations, which have no NixOS
  # stylix to inherit from. The option names are the same on both sides.
  theme = {pkgs, ...}: {
    stylix.enable = true;
    stylix.image = ./wallpapers/gold.png;
    stylix.polarity = "dark";
    stylix.base16Scheme = "${pkgs.base16-schemes}/share/themes/chinoiserie-midnight.yaml";

    stylix.cursor = {
      name = "Adwaita";
      package = pkgs.adwaita-icon-theme;
      size = 24;
    };

    stylix.fonts = {
      sansSerif.name = "InterVariable";
      sansSerif.package = pkgs.inter;

      serif.name = "Noto Serif";
      serif.package = pkgs.noto-fonts;

      monospace.name = "JetBrainsMono Nerd Font";
      monospace.package = pkgs.nerd-fonts.jetbrains-mono;

      emoji.name = "Noto Color Emoji";
      emoji.package = pkgs.noto-fonts-color-emoji;
    };
  };
in {
  flake.nixosModules.stylix = {
    imports = [
      inputs.stylix.nixosModules.stylix
      theme
    ];
  };

  # Only for standalone home-manager. Under NixOS, home-manager users get
  # stylix from the system module instead; importing this there as well would
  # define the theme twice.
  flake.homeModules.stylix = {
    imports = [
      inputs.stylix.homeModules.stylix
      theme
    ];
  };
}
