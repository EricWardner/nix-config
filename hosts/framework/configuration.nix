{ ... }:
{
  imports = [
    ./hardware-configuration.nix
    ./disks.nix
    ../../modules/nixos
  ];
  networking.hostName = "framework";
  modules = {
    peripherals = {
      enable = true;
      scarlettRite.enable = true;
    };
  };
  boot.resumeDevice = "/dev/mapper/crypted";
  # Get offset with: sudo btrfs inspect-internal map-swapfile -r /.swapvol/swapfile
  boot.kernelParams = [ "resume_offset=533760" ];

  # power-auto (the islands HM module) switches its profiles as the power
  # changes; nixos-hardware turns it on too, but this doesn't rely on that
  services.power-profiles-daemon.enable = true;
  # stable virtual keyboard for push-to-talk (see modules/nixos/peripherals)
  modules.peripherals.keyd.enable = true;
  # an iPhone, linked: messages and notifications over Bluetooth, and the
  # clipboard, files and links on networks trusted with
  # `tether --trust-network`
  programs.tether = {
    enable = true;
    bluetooth.enable = true;
    wifi.enable = true;
    wifi.openFirewall = true;
  };
  services.fwupd.enable = true;
  # nixos-hardware turns this on; the reader is unused, and when its USB
  # controller died on resume fprintd hung sudo and stalled shutdown
  services.fprintd.enable = false;
  hardware = {
    enableRedistributableFirmware = true;
    keyboard.zsa.enable = true;
    # nixos-hardware turns the 32-bit graphics drivers on for Steam and
    # Wine, neither of which is here: 886 MiB of Mesa
    graphics.enable32Bit = false;
  };

  boot.extraModprobeConfig = ''
    options cfg80211 ieee80211_regdom=US
  '';

  system.stateVersion = "25.05";
}
