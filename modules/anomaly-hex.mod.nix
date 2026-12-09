{inputs, ...}: {
  flake.homeModules.anomaly-hex = {
    imports = [inputs.anomaly-hex.homeManagerModules.hex];

    programs.hex.enable = true;
  };
}
