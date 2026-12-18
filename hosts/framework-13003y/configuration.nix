{
  inputs,
  lib,
  pkgs,
  user,
  ...
}:
{
  imports = [
    ./hardware-configuration.nix
    ./disks.nix
    ../../modules/nixos
    inputs.tiberius-nix.nixosModules.default
  ];
  networking.hostName = "framework-13003y";
  modules = {
    peripherals.enable = true;
  };
  # power-auto (the islands HM module) switches its profiles as the power
  # changes; nixos-hardware turns it on too, but this doesn't rely on that
  services.power-profiles-daemon.enable = true;
  # stable virtual keyboard for push-to-talk (see modules/nixos/peripherals)
  modules.peripherals.keyd.enable = true;
  tiberius = {
    hostName = "framework-13003y";
    tailscale.operatorUser = user.username;
    cmmc.autoUpgrade.flake = "github:${user.personal.githubUsername}/nix-config#framework-13003y";
    endpointVerification.browsers = [ "chrome" ];
  };
  # Trayscale registers its tray icon once and loses it when the bar restarts.
  # A Home Manager switch stops the bar and then starts it: partOf passes on
  # the stop, and only wantedBy brings Trayscale back with the start.
  systemd.user.services.trayscale = {
    partOf = [ "islands.service" ];
    after = [ "islands.service" ];
    wantedBy = [ "islands.service" ];
  };
  warnings = lib.optional (lib.versionOlder "0.21.0" pkgs.trayscale.version) ''
    Trayscale ${pkgs.trayscale.version} re-registers its tray icon by itself:
    drop the systemd.user.services.trayscale workaround and this warning.
  '';
  # sops decrypts the TiberiusNix secrets with the host key; sshd stays off
  services.openssh.generateHostKeys = true;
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
