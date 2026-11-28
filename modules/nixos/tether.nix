# Tether from its own flake's module (programs.tether). tether-gtk is
# started with the Hyprland session (modules/hm/wms/hypr) and starts
# tetherd itself, as upstream runs it on a desktop.
{
  config,
  lib,
  inputs,
  ...
}:
{
  imports = [ inputs.tether.nixosModules.tether ];

  config = lib.mkIf config.programs.tether.enable {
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
