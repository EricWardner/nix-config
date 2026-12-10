# Tether's daemon and tray icon as user services, so a switch restarts
# them on a new build instead of leaving the old one running until the next
# login. The system installs Tether and sets up Bluetooth and the network
# (modules/nixos/tether.nix); both use the flake's overlay build.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.tether;
  unit = "${pkgs.tether}/share/systemd/user/tetherd.service";
in
{
  options.modules.tether.enable = lib.mkEnableOption "Tether's daemon and tray icon as user services";

  config = lib.mkIf cfg.enable {
    # tetherd from Tether's own unit, but with the graphical session rather
    # than default.target as upstream installs it. Started at boot, before
    # Hyprland, it never has the session's environment, nor does what it
    # launches: notification buttons and shared links open Chrome with no
    # Hyprland to put it on, and apps with no display. The session's
    # variables are imported before its target starts, so it gets them here.
    # Any .wants link makes the unit enabled, which is how clients know
    # systemd runs the daemon and leave starting their own to it. The unit
    # names the build, so a new one restarts it.
    xdg.configFile = {
      "systemd/user/tetherd.service".source = unit;
      "systemd/user/graphical-session.target.wants/tetherd.service".source = unit;
      "systemd/user/tetherd.service.d/session.conf".text = ''
        [Unit]
        After=graphical-session.target
        PartOf=graphical-session.target
      '';
    };

    # The tray icon, with the graphical session
    systemd.user.services.tether-gtk = {
      Unit = {
        Description = "Tether's tray icon";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${pkgs.tether}/bin/tether-gtk --tray";
        Restart = "on-failure";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
