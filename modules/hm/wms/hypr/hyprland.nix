{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.hyprland;
  inherit (lib)
    mkIf
    mkEnableOption
    mkOption
    types
    ;
  inherit (builtins) map;

  # Binary paths
  ghostty = "${pkgs.ghostty}/bin/ghostty";
  thunar = "${pkgs.thunar}/bin/thunar";
  vicinae = "${config.programs.vicinae.package}/bin/vicinae";
  wpctl = "${pkgs.wireplumber}/bin/wpctl";
  playerctl = "${pkgs.playerctl}/bin/playerctl";
  islands = config.modules.islands.ipc;
  slack = "${pkgs.slack}/bin/slack";
  toLua = lib.generators.toLua { };
  commands = {
    terminal = ghostty;
    files = thunar;
    launcher = "${vicinae} toggle";
    clipboard = "${vicinae} deeplink vicinae://launch/clipboard/history";
    oath = "oath 19125157";
    # From the Chrome module, like the launcher's "Open Gather"
    gather = "gather";
    lock = "${pkgs.systemd}/bin/loginctl lock-session";
    away = lib.getExe away;
    # The islands shell's capture overlay (wms/islands): Print to choose,
    # Shift+Print and Ctrl+Print to take the window or the screen at once
    screenshot = "${islands} capture open screenshot area";
    screenshotWindow = "${islands} capture now window";
    screenshotScreen = "${islands} capture now screen";
    screenshotText = "${islands} capture open text area";
    colorPicker = "${islands} capture open colour area";
    record = "${islands} capture record";
    # The islands shell is the notification server (wms/islands)
    doNotDisturb = "${islands} notifications toggleDnd";
    openNotification = "${islands} notifications activate";
    dismissNotification = "${islands} notifications dismiss";
    keepAwake = "${islands} keepawake toggle";
    controlCentre = "${islands} panel toggle control";
    notificationCentre = "${islands} panel toggle centre";
    weather = "${islands} panel toggle weather";
    shortcuts = "${islands} panel toggle keys";
    # The bar's centre island shows any volume change for a moment
    # (wms/islands). Raising it unmutes, as swayosd's did; 150% at most.
    volumeUp = "${wpctl} set-mute @DEFAULT_AUDIO_SINK@ 0; ${wpctl} set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+";
    volumeDown = "${wpctl} set-volume @DEFAULT_AUDIO_SINK@ 5%-";
    volumeMute = "${wpctl} set-mute @DEFAULT_AUDIO_SINK@ toggle";
    # micctl is from bar-tools (islands module)
    micMute = "micctl mute";
    pushToTalk = "micctl ptt";
    # The shell makes the change, so the island shows it (idle dimming
    # changes the brightness too, and shouldn't)
    brighter = "${islands} brightness up";
    dimmer = "${islands} brightness down";
    mediaNext = "${playerctl} next";
    mediaPlayPause = "${playerctl} play-pause";
    mediaPrevious = "${playerctl} previous";
  };
  # Lock with the screen off but never sleep, so jobs keep running while
  # you're away. Idle isn't blocked, so a woken lock screen dims and goes
  # off again. The block also refuses UPower's critical action, hence the
  # flat-battery exit.
  away = pkgs.writeShellApplication {
    name = "away";
    runtimeInputs = [
      pkgs.procps
      pkgs.systemd
      pkgs.libnotify
    ];
    text = ''
      if [ "''${1:-}" != hold ]; then
        # Keep Awake blocks idle, which would keep a woken lock screen lit;
        # it comes back on at the unlock
        keepAwake=$(cat "$XDG_RUNTIME_DIR/islands/keep-awake" 2>/dev/null || echo off)
        ${islands} keepawake set false || true
        exec systemd-inhibit --what=sleep:handle-lid-switch:handle-power-key \
          --who=Away --why="Locked with jobs running" --mode=block "$0" hold "$keepAwake"
      fi

      flat() {
        for battery in /sys/class/power_supply/BAT*; do
          [ "$(cat "$battery/status")" = Discharging ] && [ "$(cat "$battery/capacity")" -le 10 ] && return 0
        done
        return 1
      }

      loginctl lock-session
      for _ in {1..50}; do
        pidof -q hyprlock && break
        sleep 0.1
      done
      # A black but unlocked screen would look locked to someone walking away
      if ! pidof -q hyprlock; then
        notify-send --app-name=Away --urgency=critical "Away didn't lock" "The screen locker didn't start, so the screen stays on."
        exit 1
      fi
      sleep 1
      hyprctl dispatch 'hl.dsp.dpms({ action = "off" })'

      while pidof -q hyprlock; do
        if flat; then
          notify-send --app-name=Away "Away is off" "The battery ran low, so the laptop could sleep."
          exit
        fi
        sleep 10
      done

      if [ "''${2:-}" = on ]; then
        ${islands} keepawake set true || true
      fi
    '';
  };
  # nm-online returns before the kernel adds the IPv6 privacy (temporary)
  # address, about 2s later. That address change fails Slack's first page
  # load (ERR_NETWORK_CHANGED) and Slack never retries, so it waits for the
  # address, or 5s on a network without one.
  waitForTemporaryAddress = pkgs.writeShellScript "wait-for-temporary-address" ''
    for _ in {1..25}; do
      [ -n "$(${pkgs.iproute2}/bin/ip -6 addr show scope global temporary)" ] && exit 0
      ${pkgs.coreutils}/bin/sleep 0.2
    done
  '';
  launchOnWorkspace =
    command: workspace:
    "${pkgs.hyprland}/bin/hyprctl dispatch "
    + lib.escapeShellArg "hl.dsp.exec_cmd(${toLua command}, ${toLua { inherit workspace; }})";
in
{
  options = {
    modules.hyprland.enable = mkEnableOption "Enable hyprland window Manager" // {
      default = true;
    };
    modules.hyprland.monitors = mkOption {
      type = types.listOf (
        types.submodule {
          options = {
            transform = mkOption {
              type = types.ints.between 0 7;
              default = 0;
              description = "Monitor rotation/flip: 0 normal, 1–3 rotations, 4–7 flipped.";
            };
            name = mkOption {
              type = types.str;
              example = "DP-1";
            };

            resolution = mkOption {
              type = types.str;
              default = "preferred";
              example = "highres";
              description = ''
                Monitor resolution. Can be:
                - "highres" - Highest supported resolution
                - "preferred" - Use monitor's preferred mode
                - "highrr" - Highest supported refresh rate
                - "1920x1080@60" - An explicit mode
              '';
            };

            scale = mkOption {
              type = types.either types.str types.numbers.positive;
              default = "1";
            };
            position = mkOption {
              type = types.str;
              default = "auto";
            };
            enabled = mkOption {
              type = types.bool;
              default = true;
            };
            workspace = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Default workspace to bind to this monitor.";
            };
            chat = mkOption {
              type = types.bool;
              default = false;
              description = "Open the chat workspace (special:chat: Slack, Gather) here.";
            };
          };
        }
      );
      default = [ ];
    };
    modules.hyprland.mainMod = mkOption {
      type = types.str;
      default = "SUPER";
      example = "CTRL";
      description = "The main modifier key for Hyprland bindings.";
    };
  };
  config = mkIf cfg.enable {
    # The islands shell (wms/islands) is this session's bar: on wherever
    # Hyprland is unless a host says otherwise, and started and stopped
    # with Hyprland's session
    modules.islands = {
      enable = lib.mkDefault true;
      sessionTarget = "hyprland-session.target";
    };
    # On PATH for the power menu's Away (islands shell/PowerList.qml)
    home.packages = [ away ];

    # The same Rosé Pine cursor as stylix's XCursor theme (BreezeX-RosePine),
    # as a hyprcursor theme: Hyprland draws it from SVGs at each monitor's
    # scale (1.25, 1.6) instead of scaling bitmaps up blurry. Apps that load
    # cursors themselves (XWayland) keep the XCursor theme. HM's own
    # pointerCursor.hyprcursor option reuses the XCursor name, which differs.
    xdg.dataFile."icons/rose-pine-hyprcursor".source =
      "${pkgs.rose-pine-hyprcursor}/share/icons/rose-pine-hyprcursor";

    wayland.windowManager.hyprland = {
      enable = true;
      # Explicit because home.stateVersion predates Home Manager's Lua default.
      configType = "lua";
      package = null;
      portalPackage = null;
      xwayland.enable = true;
      systemd = {
        enable = true;
        variables = [ "--all" ];
        # Run only after HM imports the complete environment and starts the
        # session target. Chromium caches portal availability on first launch.
        # Setting this option replaces HM's default list, so keep its target
        # stop/start commands before app startup.
        extraCommands = [
          "systemctl --user stop hyprland-session.target"
          "systemctl --user start hyprland-session.target"
          "systemctl --user restart xdg-desktop-portal.service"
          # Returns once the tray is up: an app started before it (Slack)
          # never shows its icon
          "systemctl --user start tray.target || true"
          # Slack started before the Wi-Fi connected stays broken after the
          # network comes up, so the apps wait for a connection (offline,
          # they start after 30s anyway).
          "${pkgs.networkmanager}/bin/nm-online -q -t 30 || true"
          (launchOnWorkspace commands.gather "special:chat silent")
          # Gather reloads on its own after the address change; Slack doesn't
          "${waitForTemporaryAddress}"
          (launchOnWorkspace slack "special:chat silent")
        ];
      };
      extraLuaFiles = {
        bindings = ./lua/bindings.lua;
        animations = ./lua/animations.lua;
        rules = ./lua/rules.lua;
        nix = {
          autoLoad = false;
          content =
            "return "
            + toLua {
              mainMod = cfg.mainMod;
              inherit commands;
            };
        };
      };
      extraConfig = ''
        -- The islands shell and swaybg are supervised by their systemd
        -- user services.
        hl.on("hyprland.start", function()
          hl.exec_cmd(${toLua ghostty}, { workspace = "1 silent" })
        end)
      '';
      settings =
        let
          inherit (config.lib.stylix) colors;
          rgb = color: "rgb(${color})";
          activeGradient = {
            colors = [
              (rgb colors.base0B)
              (rgb colors.base0A)
            ];
            angle = 45;
          };
          inactiveGradient = rgb colors.base00;
        in
        {
          env =
            lib.mapAttrsToList
              (name: value: {
                _args = [
                  name
                  value
                ];
              })
              {
                XCURSOR_SIZE = "24";
                HYPRCURSOR_THEME = "rose-pine-hyprcursor";
                HYPRCURSOR_SIZE = "24";
                GDK_BACKEND = "wayland,x11,*";
                QT_QPA_PLATFORM = "wayland;xcb";
                QT_STYLE_OVERRIDE = "kvantum";
                SDL_VIDEODRIVER = "wayland";
                ELECTRON_OZONE_PLATFORM_HINT = "wayland";
                OZONE_PLATFORM = "wayland";
                XDG_SESSION_DESKTOP = "Hyprland";
              };

          monitor =
            map (m: {
              output = m.name;
              disabled = !m.enabled;
              mode = m.resolution;
              inherit (m) position scale transform;
            }) cfg.monitors
            ++ [
              {
                output = "";
                mode = "preferred";
                position = "auto";
                scale = 1;
              }
            ];

          workspace_rule =
            map (m: {
              workspace = "special:chat";
              monitor = m.name;
            }) (lib.filter (m: m.enabled && m.chat) cfg.monitors)
            ++ map (m: {
              workspace = m.workspace;
              monitor = m.name;
              default = true;
            }) (lib.filter (m: m.enabled && m.workspace != null) cfg.monitors);

          # Home Manager renders this as hl.config(); Stylix merges colors here.
          config = {
            xwayland = {
              force_zero_scaling = false;
            };

            cursor = {
              hide_on_key_press = true;
            };

            ecosystem = {
              no_update_news = true;
            };

            # Omarchy input config
            input = {
              kb_layout = "us";
              kb_options = "compose:caps";
              repeat_rate = 40;
              repeat_delay = 600;
              numlock_by_default = true;
              follow_mouse = 1;
              sensitivity = 0;

              touchpad = {
                natural_scroll = true;
                scroll_factor = 0.4;
              };
            };

            # Omarchy look and feel
            general = {
              "col.active_border" = lib.mkDefault activeGradient;
              "col.inactive_border" = lib.mkDefault inactiveGradient;
              gaps_in = 4;
              gaps_out = 8;
              border_size = 2;
              resize_on_border = false;
              allow_tearing = false;
              layout = "dwindle";
            };

            decoration = {
              rounding = 12;

              shadow = {
                enabled = true;
                range = 8;
                render_power = 2;
                color = lib.mkForce "rgba(00000040)";
              };

              blur = {
                enabled = true;
                size = 8;
                passes = 3;
                special = true;
                # Off so blur frosts the windows behind, not just the
                # wallpaper. Hyprland 0.56.2 fades a closing layer out with
                # this global value and ignores the layer's own xray rule
                # (LayerFadeout.cpp), so with it on the launcher flashed a
                # wallpaper cutout on close. Tiled windows still use the
                # cached wallpaper blur (new_optimizations).
                xray = false;
                popups = true;
              };
            };

            animations.enabled = true;

            dwindle = {
              preserve_split = true;
              force_split = 2; # Always split on the right
            };

            master = {
              new_status = "master";
            };

            group = {
              "col.border_active" = lib.mkDefault activeGradient;
              "col.border_inactive" = lib.mkDefault inactiveGradient;

              groupbar = {
                font_size = 12;
                font_family = "sans-serif";
                font_weight_active = "ultraheavy";
                font_weight_inactive = "normal";
                indicator_height = 0;
                indicator_gap = 5;
                height = 22;
                gaps_in = 5;
                gaps_out = 0;
                text_color = lib.mkDefault (rgb colors.base05);
                text_color_inactive = "rgba(${colors.base04}90)";
                "col.active" = lib.mkForce "rgba(${colors.base0D}bf)";
                "col.inactive" = lib.mkForce "rgba(${colors.base03}80)";
                gradients = true;
                gradient_rounding = 0;
                gradient_round_only_edges = false;
              };
            };

            misc = {
              disable_hyprland_logo = true;
              disable_splash_rendering = true;
              focus_on_activate = true;
              anr_missed_pings = 3;
              on_focus_under_fullscreen = 1;
              key_press_enables_dpms = true;
              mouse_move_enables_dpms = true;
              # If hyprlock dies, a new hyprlock can take the lock back
              # instead of leaving the "lockscreen died" screen
              allow_session_lock_restore = true;
            };

          };
        };
    };

    # HM normally generates this only when it also installs the compositor.
    xdg.configFile."hypr/.luarc.json".text = builtins.toJSON {
      workspace.library = [ "${pkgs.hyprland}/share/hypr/stubs" ];
      diagnostics.globals = [ "hl" ];
    };

    # Chrome opens several portal sessions for one screen share and hands each
    # the restore token, so with it allowed the share picker asks only once.
    # Chrome wants the cursor as metadata, which the portal doesn't offer, so
    # it asks for no cursor mode and gets the spec's default (hidden); 2
    # draws the cursor into the stream instead.
    xdg.configFile."hypr/xdph.conf".text = ''
      screencopy {
        allow_token_by_default = true
        cursor_mode = 2
      }
    '';
  };
}
