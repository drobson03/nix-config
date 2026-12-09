{inputs, ...}: {
  flake.homeModules.anomaly-hex = {
    config,
    lib,
    ...
  }: let
    hex = lib.getExe config.programs.hex.package;
  in {
    imports = [inputs.anomaly-hex.homeManagerModules.hex];

    programs.hex = {
      enable = true;
      autostart = true;
    };

    programs.niri.settings.binds = {
      "Alt+Space" = {
        press.spawn = [hex "dictation" "start"];
        release.spawn = [hex "dictation" "stop"];
      };
      "Ctrl+Alt+Space" = {
        repeat = false;
        action.spawn = [hex "paste-last"];
      };
    };
  };
}
