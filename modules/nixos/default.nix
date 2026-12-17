{
  pkgs,
  config,
  lib,
  user,
  ...
}:
let
  inherit (lib)
    mkIf
    mkOption
    types
    ;
  cfg = config.modules;
in
{
  imports = [
    ./packages.nix
    ./wms
    ./peripherals
    ./users
    ./virtualizations
    ../stylix
  ];

  options = {
    modules.timeZone = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "America/New_York";
      description = ''
        The system time zone. Left null, it follows where the machine is:
        the weather island sets it to the zone of the place it finds
        (modules.islands.followTimeZone in the home config).
      '';
    };
  };
  config = {
    nix = {
      channel.enable = false;
      settings = {
        trusted-users = [ user.username ];
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        # numtide's cache, for the llm-agents flake input
        substituters = [
          "https://cache.numtide.com"
        ];
        trusted-substituters = [
          "https://cache.numtide.com"
        ];
        trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
        # Give up on an unreachable cache after 5s instead of hanging, and
        # build locally when substituting fails instead of erroring out.
        connect-timeout = 5;
        fallback = true;
      };
      # Hard-link identical files across the store, weekly at low priority
      # (catches up after the laptop was asleep).
      optimise = {
        automatic = true;
        dates = [ "weekly" ];
      };
    };

    # Let nix-daemon read private flake inputs (tokens etc.) from a file
    # kept out of the repo. "-": a host without the file (a fresh install)
    # still gets a nix-daemon.
    systemd.services.nix-daemon.serviceConfig.EnvironmentFile = "-/etc/nix/private-modules.env";

    boot = {
      loader.systemd-boot = {
        enable = true;
        # No boot counting: a resume from hibernate goes through systemd-boot
        # and uses up a try of the newest generation, and the next switch
        # then fails on systemd-bless-boot. Off by default, but set here so a
        # changed default can't bring it back.
        bootCounting.enable = false;
        # No editing the kernel command line from the boot menu.
        editor = false;
      };
      # Boot the default entry straight away; hold Space as the machine
      # starts to get the menu.
      loader.timeout = 0;
      # Themed boot splash (stylix's plymouth target) that also asks for the
      # disk password. The GPU driver (amdgpu) loads in the initrd, so it
      # comes up at native resolution.
      plymouth.enable = true;
      # Disable(quiet) most of the logging that happens during boot. The
      # initrd is systemd's (nixpkgs dropped the scripted one).
      consoleLogLevel = 0;
      kernelParams = [
        "quiet"
        "udev.log_level=0"
      ];
    };

    networking = {
      firewall = {
        enable = true;
      };
      networkmanager = {
        enable = true;
        # Lets NetworkManager tell a working connection from a captive
        # portal or one with no internet (the control centre's "No
        # internet", and the tray's amber Wi-Fi). GNOME's endpoint is made for NetworkManager
        # and served from Fastly; captive portals don't special-case it the
        # way some let Apple's and Google's probes through to hide the login
        # popup, which would read as online before signing in.
        settings.connectivity = {
          uri = "http://nmcheck.gnome.org/check_network_status.txt";
          interval = 300;
        };
      };
      # NetworkManager turns this on for mobile broadband; this host has
      # no cellular modem.
      modemmanager.enable = false;
    };

    hardware = {
      bluetooth = {
        # off on hosts whose compliance baseline forbids it (tiberius.cmmc)
        enable = lib.mkDefault true;
        powerOnBoot = true;
        settings = {
          General = {
            Experimental = true;
            FastConnectable = true;
          };
          LE = {
            EnableAdvMonInterleaveScan = "true";
          };
        };
      };
    };

    security = {
      sudo.enable = true;
      auditd.enable = true;
      audit = {
        enable = true;
        # Whoever signals PID 1 to power off (SIGRTMIN+4, 38)
        rules = [
          "-a always,exit -F arch=b64 -S kill,rt_sigqueueinfo -F a0=1 -F a1=38 -k pid1-poweroff"
          "-a always,exit -F arch=b64 -S tgkill -F a0=1 -F a2=38 -k pid1-poweroff"
        ];
      };
      rtkit.enable = true;
      pam.services = {
        hyprlock = { };
        greetd.enableGnomeKeyring = true;
      };
    };

    programs = {
      zsh.enable = true;
      ssh.startAgent = false;
      seahorse.enable = true;
      system-config-printer.enable = true;
      nh = {
        enable = true;
        clean.enable = true;
        # --no-gcroots is load-bearing: without it, nh clean deletes any
        # gcroot older than --keep-since, including home-manager's
        # current-home root. Standalone HM generations are rooted ONLY by
        # that link, so the next `nix store gc` sweeps the live home
        # closure (2026-07-13 incident: all ~/.config/hypr symlinks went
        # dangling after the weekly timer fired 4.5 days after the last
        # `nh home switch`).
        clean.extraArgs = "--keep-since 7d --keep 5 --no-gcroots";
        flake = user.flake;
      };

      thunar = {
        enable = true;
        plugins = with pkgs; [
          thunar-archive-plugin
          thunar-volman
        ];
      };
      xfconf.enable = true;
    };

    powerManagement.enable = true;

    # One report has below's recorder growing to 60 GB over weeks; past
    # this it's killed and restarted (Restart=always upstream)
    systemd.services.below.serviceConfig.MemoryMax = "1G";

    systemd.sleep.settings.Sleep = {
      HibernateDelaySec = "1h";
      HibernateOnACPower = "no";
    };

    services = {
      upower.enable = true;
      devmon.enable = true;
      gvfs.enable = true;
      udisks2.enable = true;
      tumbler.enable = true;
      printing = {
        enable = true;
        # The Brother HL-2280DW predates driverless printing (it takes PCL only)
        drivers = [ pkgs.brlaser ];
      };
      system-config-printer.enable = true;
      # mDNS, so CUPS can find network printers and resolve their .local names
      avahi = {
        enable = true;
        nssmdns4 = true;
      };
      # Monthly checksum pass over the disk, an early warning of a failing
      # SSD (metadata is DUP, so its errors get repaired; data is single,
      # so data errors are only reported). "/" alone: the other mounts are
      # subvolumes of the same filesystem and would scrub it again.
      btrfs.autoScrub = {
        enable = true;
        interval = "monthly";
        fileSystems = [ "/" ];
      };
      # A recording of what every app and service used (CPU, memory, IO,
      # pressure), every 5 s, to look back at a slow stretch with
      # `below replay -t "20 min ago"`: three days of it, compressed. Its
      # btrfs stats stay off (the default): upstream warns they can corrupt
      # data. A busy day stores about 1.1 GB, so 2 GiB only covered two of
      # those days; 4 GiB lets the three-day limit apply.
      below = {
        enable = true;
        compression.enable = true;
        retention = {
          time = 3 * 24 * 3600;
          size = 4 * 1024 * 1024 * 1024;
        };
      };
      blueman.enable = config.hardware.bluetooth.enable;
      pcscd.enable = true;
      gnome.gnome-keyring.enable = true;
      # The keyring is for passwords only, with its SSH agent off: ssh and git
      # read the key files in ~/.ssh directly, through no agent.
      gnome.gcr-ssh-agent.enable = false;

      logind.settings.Login = {
        HandleLidSwitch = "suspend-then-hibernate";
        HandleLidSwitchDocked = "suspend-then-hibernate";
        HandleLidSwitchExternalPower = "suspend-then-hibernate";
        HandlePowerKey = "suspend-then-hibernate";
        HandlePowerKeyLongPress = "poweroff";
      };
    };

    # The time zone follows the machine unless a host pins one. The weather
    # island already looks up where the machine is (by its IP address, so
    # a VPN can move it) and sets the zone to match, which this lets the
    # user's own session do without being asked for a password. The zone
    # then lives in /etc/localtime, not the config: UTC until the first
    # lookup, and `timedatectl set-timezone` sets it by hand.
    time.timeZone = cfg.timeZone;
    security.polkit.extraConfig = mkIf (cfg.timeZone == null) ''
      polkit.addRule(function (action, subject) {
        if (action.id == "org.freedesktop.timedate1.set-timezone"
            && subject.user == "${user.username}" && subject.local && subject.active) {
          return polkit.Result.YES;
        }
      });
    '';
    i18n.defaultLocale = "en_US.UTF-8";
    i18n.extraLocaleSettings = {
      LC_ADDRESS = "en_US.UTF-8";
      LC_IDENTIFICATION = "en_US.UTF-8";
      LC_MEASUREMENT = "en_US.UTF-8";
      LC_MONETARY = "en_US.UTF-8";
      LC_NAME = "en_US.UTF-8";
      LC_NUMERIC = "en_US.UTF-8";
      LC_PAPER = "en_US.UTF-8";
      LC_TELEPHONE = "en_US.UTF-8";
      LC_TIME = "en_US.UTF-8";
    };
  };
}
