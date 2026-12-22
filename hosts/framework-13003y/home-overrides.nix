{
  modules = {
    themes.wallpaper = ../../modules/stylix/assets/walls/AI_UKRAINE.png;
    hyprland.monitors = [
      {
        name = "eDP-1";
        workspace = "10";
        chat = true;
        enabled = true;
        scale = "1.6";
      }
      {
        name = "desc:GIGA-BYTE TECHNOLOGY CO. LTD. Gigabyte M32U 22181B002365";
        workspace = "1";
        resolution = "3840x2160@144";
        position = "-3072x-1000";
        scale = "1.25";
      }
      {
        name = "desc:ESP eD13(2022) 0x00023552";
        resolution = "highres";
        position = "auto-left";
        scale = "1";
      }
    ];
  };

  # The bar's temperature defaults to thermal_zone0, a board sensor here
  # that runs well below the CPU. Read the CPU's own k10temp (Tctl, PCI
  # 00:18.3) so the critical threshold means something; hwmonN numbers
  # aren't stable across boots, hence the device path and the glob.
  modules.islands.temperatureSensor = "/sys/devices/pci0000:00/0000:00:18.3/hwmon/hwmon*/temp1_input";
  # The battery page's chip power (amdgpu's PPT, the whole APU) and fan
  modules.islands.powerSensor = "/sys/devices/pci0000:00/0000:00:08.1/0000:c1:00.0/hwmon/hwmon*/power1_average";
  modules.islands.fanSensor = "/sys/devices/platform/framework_laptop/hwmon/hwmon*/fan1_input";

  # TiberiusNix's background jobs (its cmmc module). clamdscan exits 1 when
  # it finds something, and only clamd logs what.
  modules.islands.systemJobs = [
    {
      unit = "nixos-upgrade.service";
      name = "System update";
    }
    {
      unit = "clamav-periodic-scan.service";
      name = "Virus scan";
      findings = {
        code = 1;
        units = [ "clamav-daemon.service" ];
        match = " FOUND$";
        strip = " FOUND$";
      };
    }
    {
      unit = "clamav-freshclam.service";
      name = "Virus definitions";
    }
  ];
}
