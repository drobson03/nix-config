{
  flake.nixosModules.scx = {lib, ...}: {
    services.scx-loader = {
      enable = true;
      config = {
        default_sched = "scx_lavd";
        # Auto runs lavd with --autopilot, which picks performance/balanced/
        # powersave from load. Hosts override this (e.g. "Gaming").
        default_mode = lib.mkDefault "Auto";
      };
    };
  };
}
