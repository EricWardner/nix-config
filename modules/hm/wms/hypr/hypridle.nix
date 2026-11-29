{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.modules.hypridle;
  # The islands shell dims and undims, as it makes the brightness keys'
  # changes: a key press that wakes the screen would otherwise race
  # hypridle's restore
  brightness = "${pkgs.quickshell}/bin/qs ipc -c islands call brightness";
in
{
  options.modules.hypridle = {
    enable = mkEnableOption "Enable hypridle" // {
      default = true;
    };
    dimTimeout = mkOption {
      type = types.int;
      default = 150;
      description = "Seconds before dimming screen";
    };
    lockTimeout = mkOption {
      type = types.int;
      default = 300;
      description = "Seconds before locking screen";
    };
    screenOffTimeout = mkOption {
      type = types.int;
      default = 600;
      description = "Seconds before turning off screen";
    };
    suspendTimeout = mkOption {
      type = types.int;
      default = 1200;
      description = "Seconds before suspending system";
    };
  };

  config = mkIf cfg.enable {
    services.hypridle = {
      enable = true;
      # Only under Hyprland: the lock/dpms commands are hyprctl/hyprlock.
      systemdTarget = "hyprland-session.target";
      settings = {
        general = {
          # Own scope, not hypridle's cgroup: a home-manager switch that
          # restarts hypridle would otherwise kill hyprlock mid-lock
          lock_cmd = "pidof hyprlock || systemd-run --user --scope hyprlock";
          before_sleep_cmd = "loginctl lock-session";
          after_sleep_cmd = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })'";
        };

        listener = [
          # Dim screen
          {
            timeout = cfg.dimTimeout;
            on-timeout = "${brightness} dim";
            on-resume = "${brightness} undim";
          }
          # Lock screen
          {
            timeout = cfg.lockTimeout;
            on-timeout = "loginctl lock-session";
          }
          # Screen off
          {
            timeout = cfg.screenOffTimeout;
            on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'";
            on-resume = "hyprctl dispatch 'hl.dsp.dpms({ action = \"on\" })' && ${brightness} undim";
          }
          # Suspend
          {
            timeout = cfg.suspendTimeout;
            on-timeout = "systemctl suspend-then-hibernate";
          }
        ];
      };
    };
  };
}
