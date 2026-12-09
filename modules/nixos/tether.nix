# Tether from its own flake's module (programs.tether): the package, and
# what the system around it needs. tetherd and the tray icon run as the
# home's user services (modules/hm/tether), so a switch restarts them on
# a new build.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  imports = [ inputs.tether.nixosModules.tether ];

  config = lib.mkIf config.programs.tether.enable {
    # The overlay's build (flake.nix), the same one the home's services run
    programs.tether.package = pkgs.tether;

    # Present the adapter as Apple hardware (vendor 004C), without which
    # AirPods offer it no ownership and Apple's handoff to the iPhone can't
    # work. Global to the adapter; see "Presenting as Apple hardware" in
    # Tether's docs/BLUETOOTH.md for what the buds then expect of it.
    hardware.bluetooth.settings.General.DeviceID = "bluetooth:004C:0000:0000";

    # WirePlumber's stock roles make this machine a Bluetooth speaker and
    # hands-free unit, so a linked iPhone plays its music, sounds and calls
    # here. These are the roles headphones use, without the ones a phone
    # connects to. Leaving hfp_hf to BlueZ is also what Tether's call
    # control needs.
    services.pipewire.wireplumber.extraConfig."51-tether-phone-audio" = {
      "monitor.bluez.properties"."bluez5.roles" = [
        "a2dp_source"
        "bap_source"
        "hfp_ag"
      ];
    };
  };
}
