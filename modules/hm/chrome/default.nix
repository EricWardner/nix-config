{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.modules.chrome;
  chrome = "${config.programs.google-chrome.finalPackage}/bin/google-chrome-stable";

  # A site in its own window: `launch-webapp URL`
  launchWebapp = pkgs.writeShellScriptBin "launch-webapp" ''
    exec ${chrome} --app="$1" "''${@:2}"
  '';

  chromeHere = pkgs.writeShellApplication {
    name = "chrome-here";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
      config.programs.google-chrome.finalPackage
    ];
    text = builtins.readFile ./chrome-here;
  };

  gmailOpen = pkgs.writeShellApplication {
    name = "gmail-open";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      url=https://mail.google.com/
      if [ $# -gt 0 ]; then
        url="https://mail.google.com/mail/?extsrc=mailto&url=$(jq -rn --arg u "$1" '$u|@uri')"
      fi
      exec ${chromeHere}/bin/chrome-here "$url"
    '';
  };

  profileIcons = "${config.xdg.dataHome}/icons/chrome-profiles";
in
{
  options.modules.chrome.profiles = mkOption {
    type = types.attrsOf (
      types.submodule {
        options = {
          label = mkOption {
            type = types.str;
            example = "Work";
          };
          dir = mkOption {
            type = types.str;
            example = "Default";
            description = "The profile's directory under ~/.config/google-chrome.";
          };
          keywords = mkOption {
            type = types.str;
            default = "";
            example = "work;email";
            description = "More launcher search words, separated by semicolons.";
          };
        };
      }
    );
    default = { };
    description = "A launcher entry for each Chrome profile, named by the attribute.";
  };

  config = {
    programs.google-chrome = {
      enable = true;
      package = pkgs.google-chrome;
      # Links go to chrome-here.desktop, so Chrome would keep offering to be
      # the default, and accepting overwrites the managed mimeapps.list
      commandLineArgs = [ "--no-default-browser-check" ];
    };

    home.packages = [
      launchWebapp
      # Through the company redirect to the current Gather space, so a new
      # Gather link needs no config change. The window class comes from
      # this URL (hypr/lua/rules.lua, modules.islands.apps below).
      (pkgs.writeShellScriptBin "gather" ''
        exec ${launchWebapp}/bin/launch-webapp https://work.tiberius.com "$@"
      '')
    ];

    # The class also names the profile it opened in, which can change
    modules.islands.apps = [
      {
        class = "^chrome-work\\.tiberius\\.com__";
        name = "Gather";
        logo = ./gather.svg;
      }
      # Its process is "chrome", and its app ID names the hidden duplicate
      # entry below
      {
        command = "^(chrome|com\\.google\\.Chrome)$";
        name = "Google Chrome";
        icon = "google-chrome";
      }
    ];

    # CLI tools open links through $BROWSER, not xdg-open
    home.sessionVariables.BROWSER = "${chromeHere}/bin/chrome-here";

    xdg.mimeApps.defaultApplications = {
      "x-scheme-handler/https" = [ "chrome-here.desktop" ];
      "x-scheme-handler/http" = [ "chrome-here.desktop" ];
      "text/html" = [ "chrome-here.desktop" ];
      # Chrome claims PDFs itself, through google-chrome.desktop, which
      # skips chrome-here and opens them on some other workspace
      "application/pdf" = [ "chrome-here.desktop" ];
      "x-scheme-handler/mailto" = [ "gmail.desktop" ];
    };

    xdg.desktopEntries = {
      "com.google.Chrome" = {
        name = "Google Chrome (duplicate)";
        noDisplay = true;
        exec = "";
      };
      # Links open in Chrome on the workspace they're clicked from
      chrome-here = {
        name = "Google Chrome (this workspace)";
        noDisplay = true;
        exec = "${chromeHere}/bin/chrome-here %U";
        mimeType = [
          "x-scheme-handler/http"
          "x-scheme-handler/https"
          "text/html"
          "application/pdf"
        ];
      };
      # mailto: links compose in Gmail. Launched bare (as tether's "Open in"
      # notification button does), it opens the inbox.
      gmail = {
        name = "Gmail";
        noDisplay = true;
        icon = "mail-client";
        exec = "${gmailOpen}/bin/gmail-open %u";
        mimeType = [ "x-scheme-handler/mailto" ];
      };
    }
    # A launcher entry per profile. Chrome opens a new window in that
    # profile, or hands the request to the running instance.
    // builtins.mapAttrs (name: profile: {
      name = "Google Chrome (${profile.label})";
      genericName = "Web Browser";
      icon = "${profileIcons}/${name}.png";
      exec = ''${chrome} --profile-directory="${profile.dir}" %U'';
      categories = [
        "Network"
        "WebBrowser"
      ];
      settings.Keywords = "chrome;browser;profile;${profile.keywords}";
    }) cfg.profiles;

    # Each profile's icon is the Chrome logo with the profile's account
    # picture as a badge, like Chrome's Windows profile shortcuts. Chrome
    # keeps the picture in the profile directory, outside the store, so the
    # icons are built on activation (a changed picture shows up after the
    # next switch). Without a picture yet the icon is the plain logo.
    home.activation.chromeProfileIcons = lib.mkIf (cfg.profiles != { }) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] (
        let
          magick = "${pkgs.imagemagick}/bin/magick";
          logo = "${config.programs.google-chrome.finalPackage}/share/icons/hicolor/256x256/apps/google-chrome.png";
        in
        ''
          run mkdir -p ${profileIcons}
        ''
        + lib.concatStrings (
          lib.mapAttrsToList (name: profile: ''
            picture="${config.xdg.configHome}/google-chrome/${profile.dir}/Google Profile Picture.png"
            icon=${profileIcons}/${name}.png
            if [ -f "$picture" ]; then
              run ${magick} ${logo} \( -size 136x136 xc:none -fill white -draw "circle 68,68 68,0" \
                \( "$picture" -alpha set -resize 124x124 \
                  \( -size 124x124 xc:none -fill white -draw "circle 62,62 62,0" \) \
                  -compose DstIn -composite \) \
                -gravity center -compose Over -composite \) \
                -gravity SouthEast -compose Over -composite "$icon" \
                || run install -m 644 ${logo} "$icon"
            else
              run install -m 644 ${logo} "$icon"
            fi
          '') cfg.profiles
        )
      )
    );
  };
}
