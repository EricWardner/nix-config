{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkIf mkEnableOption mkOption;
  cfg = config.modules.islands;
  inherit (config.lib.stylix) colors;

  # Each time it opens a camera with pan/tilt/zoom (the Brio's digital
  # ones count), cameractrls runs three helpers in turn to list gamepad,
  # MIDI and SpaceMouse controllers for steering it: ~0.8s of a ~1.6s
  # start. None are used here, so it lists none; the PTZ sliders remain.
  cameractrls = pkgs.cameractrls-gtk4.overrideAttrs (old: {
    postPatch = old.postPatch + ''
      substituteInPlace cameractrls.py --replace-fail \
        "self.controllers = get_ptz_hw_controllers(ptz_hw_executables)" \
        "self.controllers = []"
    '';
  });
  # The camera icon's right click: opens the camera settings, or closes them
  # if they're already open, instead of stacking another window. The app
  # runs in a named scope that the next click stops. GTK's software renderer
  # skips loading Mesa.
  cameraSettings = pkgs.writeShellScriptBin "camera-settings" ''
    if ${pkgs.systemd}/bin/systemctl --user --quiet is-active camera-settings.scope; then
      exec ${pkgs.systemd}/bin/systemctl --user stop camera-settings.scope
    fi
    export GSK_RENDERER=cairo
    exec ${pkgs.systemd}/bin/systemd-run --user --scope --collect --quiet \
      --unit=camera-settings -- ${cameractrls}/bin/cameractrlsgtk4
  '';
  # The capture overlay's work (shell/Capture.qml): cropping, recording,
  # reading text, picking colours, and the preview
  islandsCapture = pkgs.writeShellApplication {
    name = "islands-capture";
    runtimeInputs = with pkgs; [
      grim
      imagemagick
      wl-screenrec
      ffmpeg
      wl-clipboard-rs
      libnotify
      qrtool
      # English is all it reads; every language would be ~650 MB
      (tesseract.override { enableLanguages = [ "eng" ]; })
      coreutils
      findutils
      gawk
      gnugrep
      gnused
      (import ./capture-preview.nix { inherit config pkgs; })
    ];
    text = builtins.readFile ./islands-capture;
  };
  islandsSharePick = pkgs.writeShellApplication {
    name = "islands-share-pick";
    runtimeInputs = with pkgs; [
      quickshell
      coreutils
      gawk
    ];
    text = builtins.readFile ./islands-share-pick;
  };
  # The work calendar's events for the bar (shell/Events.qml), from its
  # secret iCal address in the keyring
  islandsCalendar =
    pkgs.writers.writePython3Bin "islands-calendar"
      {
        libraries = with pkgs.python3Packages; [
          icalendar
          recurring-ical-events
        ];
        flakeIgnore = [ "E501" ];
      }
      (
        builtins.replaceStrings [ "@secretTool@" ] [ "${pkgs.libsecret}/bin/secret-tool" ] (
          builtins.readFile ./islands-calendar.py
        )
      );
  islandsWeather = pkgs.writeShellApplication {
    name = "islands-weather";
    runtimeInputs = with pkgs; [
      curl
      jq
      coreutils
      # timedatectl, to follow the place's time zone
      systemd
    ];
    text = builtins.readFile ./islands-weather;
  };
  # What's using the CPU now (top, with programs named), and what used it
  # on battery and today, by app, from below's recording (the battery page's
  # lists), and when the charger went in or out. It reads the store with
  # the system's below, the recorder's own build.
  islandsUsage = pkgs.writeShellApplication {
    name = "islands-usage";
    runtimeInputs = with pkgs; [
      gawk
      procps
      coreutils
      util-linux
      systemd
    ];
    text = builtins.readFile ./islands-usage;
  };
  # Claude Code's prompt and agent hooks (~/.claude/settings.json) call it to
  # put a prompt still being worked on in the job island
  islandsClaudeJob = pkgs.writeShellApplication {
    name = "islands-claude-job";
    runtimeInputs = with pkgs; [
      jq
      coreutils
      util-linux
    ];
    text = builtins.readFile ./islands-claude-job;
  };
  # Those hooks, by event. Claude Code keeps its own settings in the same
  # file (the model, permissions), so they're merged into it on each switch
  # rather than the file being a link into the store. Hooks already there
  # that call islands-claude-job are replaced; any others are left alone.
  claudeHooks = pkgs.writeText "islands-claude-hooks.json" (
    builtins.toJSON (
      lib.mapAttrs
        (_: action: [
          {
            hooks = [
              {
                type = "command";
                command = "islands-claude-job ${action} 2>/dev/null || true";
                timeout = 5;
              }
            ];
          }
        ])
        {
          UserPromptSubmit = "start";
          Stop = "stop";
          SessionEnd = "end";
          SubagentStart = "agent-start";
          SubagentStop = "agent-stop";
        }
    )
  );
  installClaudeHooks = pkgs.writeShellApplication {
    name = "islands-install-claude-hooks";
    runtimeInputs = with pkgs; [
      jq
      coreutils
    ];
    text = ''
      settings=$HOME/.claude/settings.json
      mkdir -p "$(dirname "$settings")"
      [ -s "$settings" ] || echo "{}" >"$settings"
      # Through a link (into a dotfiles checkout, say) to the file itself,
      # so the link stays one
      settings=$(realpath "$settings")
      # A file jq can make nothing of (a slip in a hand edit) is left as it
      # is, with a warning: failing here would stop the whole switch
      if ! jq --slurpfile ours ${claudeHooks} '
        def ours: (.command? // "") | tostring | contains("islands-claude-job");
        # A group of hooks less ours: gone if ours were all it had
        def others:
          if type == "object" and (.hooks | type) == "array" and any(.hooks[]; ours)
          then .hooks |= map(select(ours | not)) | select(.hooks | length > 0)
          else . end;
        .hooks = (reduce ($ours[0] | to_entries[]) as $event (.hooks // {};
          .[$event.key] = ((.[$event.key] // [])
            | if type == "array" then map(others) else error("not a list") end
          ) + $event.value))
      ' "$settings" >"$settings.new"; then
        echo "islands: $settings could not be read; the job island hooks were not installed" >&2
        rm -f "$settings.new"
        exit 0
      fi
      # Only when the hooks differ: not for formatting alone
      if [ "$(jq -S . "$settings")" = "$(jq -S . "$settings.new")" ]; then
        rm "$settings.new"
      else
        chmod --reference="$settings" "$settings.new"
        mv "$settings.new" "$settings"
      fi
    '';
  };
  # system-monitor [FILTER]: btop in a window, showing only the processes
  # that match FILTER if there is one. The control centre's load line opens
  # it, and so does a row of the battery page's "right now" list, for that
  # job. A job is named for the process at its top, so the filtered list is
  # a tree, where btop keeps what a match runs: its own config (the theme)
  # with that turned on. The class must be a valid app ID (with a dot) or
  # ghostty ignores it; the floating rule in hypr/lua/rules.lua matches it.
  systemMonitor = pkgs.writeShellScriptBin "system-monitor" ''
    if [ -n "''${1:-}" ]; then
      tree=''${XDG_RUNTIME_DIR:-/tmp}/islands-btop-tree.conf
      {
        cat "''${XDG_CONFIG_HOME:-$HOME/.config}/btop/btop.conf" 2>/dev/null
        echo
        echo "proc_tree = True"
      } >"$tree"
      exec ${pkgs.ghostty}/bin/ghostty --class=com.mitchellh.ghostty.btop -e ${pkgs.btop}/bin/btop -c "$tree" --filter "$1"
    fi
    exec ${pkgs.ghostty}/bin/ghostty --class=com.mitchellh.ghostty.btop -e ${pkgs.btop}/bin/btop
  '';
  # usage-look FROM TO TITLE APP...: a row of the battery page's "On
  # battery" and "Today" lists, looked into in a window: islands-usage's
  # report of how much the apps used between those times and when, and of
  # what ran as part of them in their busiest five minutes, as a tree
  # (`look` there). `b` goes on to below's own recording of those minutes,
  # replayed (the system's below, the recorder's own build): less is told
  # to quit with that key's code.
  usageLook = pkgs.writeShellScriptBin "usage-look" ''
    exec ${pkgs.ghostty}/bin/ghostty --class=com.mitchellh.ghostty.usage --window-width=120 --window-height=44 -e ${usageReport} "$@"
  '';
  usageReport = pkgs.writeShellScript "usage-report" ''
    from=$1 to=$2
    ${lib.getExe islandsUsage} look "$@" |
      LESSKEY_CONTENT=$'#command\nb quit b' ${pkgs.less}/bin/less -R -S -~ "-Psb  the same minutes in below      q  close"
    if [ $? = 98 ]; then
      shift 3
      exec /run/current-system/sw/bin/below replay -t "$(${lib.getExe islandsUsage} peak "$from" "$to" "$@")"
    fi
  '';
in
{
  # The islands desktop shell (Quickshell): the bar, the islands that grow
  # out of it (notifications, the volume popup, the notification and control
  # centres, Wi-Fi, pairing and password prompts), the notification server
  # and the polkit agent. It replaced waybar, mako, swayosd, net-panel,
  # blueman's applet and hyprpolkitagent. Home Manager installs a copy as
  # the `islands` config, which the service below runs. To work on it with
  # reload on every save:
  #
  #   systemctl --user stop islands
  #   qs -p ~/nix-config/modules/hm/wms/islands/shell
  #
  # (Run a second copy beside the service with ISLANDS_NO_AGENT=1, so it
  # leaves the prompts, polkit's too, to the running one.)
  options.modules.islands = {
    # The Hyprland module turns it on (wms/hypr): the shell still needs
    # Hyprland for its workspaces, windows and captures (see its README)
    enable = mkEnableOption "the islands Quickshell shell";
    sessionTarget = mkOption {
      type = lib.types.str;
      default = "graphical-session.target";
      description = ''
        The systemd user target the shell starts and stops with. Any
        graphical session unless a compositor's module names its own.
      '';
    };
    temperatureSensor = mkOption {
      type = lib.types.str;
      default = "/sys/class/thermal/thermal_zone0/temp";
      description = ''
        The file the bar reads the temperature from, in millidegrees. A
        shell glob, so a hwmon directory whose number changes between boots
        can be matched.
      '';
    };
    powerSensor = mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        The file the battery page reads the chip's power draw from, in
        microwatts (an AMD APU's amdgpu power1_average, say), as a shell
        glob; "" leaves it out.
      '';
    };
    fanSensor = mkOption {
      type = lib.types.str;
      default = "";
      description = ''
        The file the battery page reads the fan's speed from, in rpm, as a
        shell glob; "" leaves it out.
      '';
    };
    temperatureUnit = mkOption {
      type = lib.types.enum [
        "fahrenheit"
        "celsius"
      ];
      default = "fahrenheit";
      description = "The weather island's temperatures.";
    };
    followTimeZone = mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Set the system to the time zone of the place the weather island
        finds the machine in, each time it looks. That needs a system
        with no fixed zone (modules.timeZone left null in the NixOS
        config), which lets this user set one unasked; with a fixed zone
        it does nothing.
      '';
    };
  };

  config = mkIf cfg.enable {
    home.packages = [
      # nixpkgs' build is in cache.nixos.org; the upstream flake's isn't,
      # and overriding it would compile it locally on every Qt update
      pkgs.quickshell
      # Push-to-talk (pttd), micctl for keybinds, and the status watchers
      # the bar runs (pkgs/bar-tools)
      pkgs.bar-tools
      cameraSettings
      systemMonitor
      usageLook
      # the brightness keys go through the shell (shell/Osd.qml)
      pkgs.brightnessctl
      # NetworkManager's secret agent, BlueZ's pairing agent and
      # gnome-keyring's prompter, whose questions the shell asks in its
      # centre island (shell/Agent.qml)
      pkgs.islands-agent
      islandsCapture
      islandsCalendar
      islandsWeather
      islandsClaudeJob
      islandsUsage
      # nm-connection-editor, behind the Wi-Fi page's "Network settings…"
      pkgs.networkmanagerapplet
    ];

    xdg.configFile."quickshell/islands".source = ./shell;

    # Tells the bar what each terminal is running, for its job island
    # (shell/Jobs.qml)
    programs.zsh.initContent = lib.mkAfter (builtins.readFile ./islands-jobs.zsh);

    # And what each Claude Code session is doing: its hooks, kept in
    # ~/.claude/settings.json (claudeHooks, above)
    home.activation.islandsClaudeHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe installClaudeHooks}
    '';

    # blueman-manager (Bluetooth settings…) starts blueman's applet, whose
    # agent would take pairing from islands-agent, with a tray icon
    dconf.settings."org/blueman/general".plugin-list = [
      "!AuthAgent"
      "!StatusNotifierItem"
    ];

    # Screen shares are chosen in the shell's capture overlay. Joined to the
    # restore-token setting from the Hyprland module; the portal reads it at
    # start.
    xdg.configFile."hypr/xdph.conf".text = ''
      screencopy:custom_picker_binary = ${islandsSharePick}/bin/islands-share-pick
    '';

    # The stylix theme for shell/Theme.qml, and this machine's settings for
    # shell/Host.qml. They live outside the config directory so a checkout
    # run with `qs -p` finds them too.
    xdg.configFile."islands/theme.json".text = builtins.toJSON {
      colours = lib.genAttrs [
        "base00"
        "base01"
        "base02"
        "base03"
        "base04"
        "base05"
        "base06"
        "base07"
        "base08"
        "base09"
        "base0A"
        "base0B"
        "base0C"
        "base0D"
        "base0E"
        "base0F"
      ] (name: "#${colors.${name}}");
      fonts = {
        sans = config.stylix.fonts.sansSerif.name;
        mono = config.stylix.fonts.monospace.name;
      };
    };
    xdg.configFile."islands/config.json".text = builtins.toJSON {
      inherit (cfg)
        temperatureSensor
        temperatureUnit
        followTimeZone
        powerSensor
        fanSensor
        ;
      attentionSound = "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop/stereo/dialog-warning.oga";
    };

    # Kept alive by systemd, within the session it belongs to (sessionTarget:
    # Hyprland's, where that module sets it). Quickshell's
    # crash handler would restart it in place behind a crash report window,
    # where systemd can't see it; off, a crash ends the process and systemd
    # starts a new one. The start-rate limit is off so a burst of crashes
    # (a monitor hotplug bug, say) can't leave the session without a bar.
    systemd.user.services.islands = {
      Unit = {
        Description = "islands, the Quickshell desktop shell";
        After = [ cfg.sessionTarget ];
        PartOf = [ cfg.sessionTarget ];
        StartLimitIntervalSec = 0;
        # A new config, agent or watchers: restart into them on switch. The
        # theme and settings files are read once, at start.
        X-Restart-Triggers = [
          "${./shell}"
          "${pkgs.islands-agent}"
          "${pkgs.bar-tools}"
          "${config.xdg.configFile."islands/theme.json".source}"
          "${config.xdg.configFile."islands/config.json".source}"
        ];
      };
      Service = {
        # The job island watches this for the shells' files (shell/Jobs.qml)
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p %t/islands/jobs";
        ExecStart = "${pkgs.quickshell}/bin/qs -c islands";
        Environment = [
          "QS_DISABLE_CRASH_HANDLER=1"
          # Apps' and notifications' icons, from the GTK apps' theme
          "QS_ICON_THEME=${config.gtk.iconTheme.name}"
          # The agent is handed the keyring's and the networks' passwords:
          # this build of it, not whichever islands-agent is first on PATH
          # (shell/Agent.qml)
          "ISLANDS_AGENT=${lib.getExe pkgs.islands-agent}"
        ];
        Restart = "always";
        RestartSec = 1;
      };
      Install.WantedBy = [ cfg.sessionTarget ];
    };

    # Adds below's new samples to islands-usage's per-app totals every five
    # minutes and notes whether the charger's in, so the battery page reads
    # back days of them in a few hundredths of a second. On a machine
    # without below's store it's skipped.
    systemd.user.services.islands-usage = {
      Unit = {
        Description = "Add up what used the CPU, for the islands battery page";
        ConditionPathIsDirectory = "/var/log/below/store";
      };
      Service = {
        Type = "oneshot";
        ExecStart = "${lib.getExe islandsUsage} update";
        Nice = 19;
        IOSchedulingClass = "idle";
      };
    };
    systemd.user.timers.islands-usage = {
      Unit.Description = "Add up what used the CPU every five minutes";
      Timer = {
        OnCalendar = "*:0/5";
        AccuracySec = "1min";
      };
      Install.WantedBy = [ "timers.target" ];
    };

    # Annotating a screenshot, from the preview's Annotate or run by hand.
    # Enter copies the result and closes; Ctrl+S saves it (over a saved
    # screenshot, or a new file in ~/Pictures/Screenshots for one not saved
    # yet).
    programs.satty = {
      enable = true;
      settings = {
        general = {
          copy-command = "${pkgs.wl-clipboard-rs}/bin/wl-copy";
          actions-on-enter = [
            "save-to-clipboard"
            "exit"
          ];
          output-filename = "~/Pictures/Screenshots/%m-%d-%Y-%H-%M-%S.png";
          initial-tool = "arrow";
          no-window-decoration = true;
          # An image too big for the screen opens scaled down to fit, not
          # at its own size in pixels, which a whole screen's is well past
          resize.mode = "smart";
          # Named for Hyprland's float rule (rules.lua)
          app-id = "com.gabm.satty";
        };
        font = {
          family = config.stylix.fonts.sansSerif.name;
          style = "Regular";
        };
      };
    };

    # Push-to-talk (pkgs/bar-tools/src/bin/pttd.rs): while armed from the mic
    # icon, every mic stays muted except while Right Alt is held. It reads
    # keyd's virtual keyboard (stable by-id symlink, see
    # modules/nixos/peripherals), so real keyboards coming and going never
    # matter, and reopens it if keyd itself restarts. User service (you're in
    # the `input` group) on graphical-session.target, unlike the bar: it's
    # evdev + audio with no compositor dependency, and a shell crash must
    # never leave a mic open.
    systemd.user.services.pttd = {
      Unit = {
        Description = "Push-to-talk (hold Right Alt while armed)";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        StartLimitIntervalSec = 0;
      };
      Service = {
        ExecStart = "${pkgs.bar-tools}/bin/pttd /dev/input/by-id/keyd-virtual-keyboard-event-kbd";
        # Stopped or crashed, pttd controls nothing: drop its flags so the
        # bar shows the mics as they are.
        ExecStopPost = "${pkgs.coreutils}/bin/rm -f %t/ptt/muted %t/ptt/talking";
        Restart = "always";
        RestartSec = 1;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
  };
}
