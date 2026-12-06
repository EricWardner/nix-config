{
  config,
  pkgs,
  lib,
  ...
}:
let
  chromeHere = pkgs.writeShellApplication {
    name = "chrome-here";
    runtimeInputs = [
      pkgs.hyprland
      pkgs.jq
      config.programs.google-chrome.finalPackage
    ];
    text = builtins.readFile ./chrome-here;
  };
in
{
  imports = [
    ./wms
    ./git
    ./yubikey
    ./editors
    ./shells
    ./terminals
    ./ai
    ../stylix
  ];
  config = {
    stylix.targets.gnome.enable = false;
    # No Plasma session: the target builds a look-and-feel package with the
    # wallpaper inside it, tries to apply it on every switch, and puts its
    # kdeglobals first in XDG_CONFIG_DIRS. Qt apps are themed by the qt
    # target (qtct + Kvantum), not this.
    stylix.targets.kde.enable = false;
    # Off by default on standalone Home Manager (it can't see the NixOS
    # config, home-manager#6565), which left Qt apps half-themed: the NixOS
    # target sets QT_QPA_PLATFORMTHEME but the qtct configs stayed empty and
    # Kvantum was never installed.
    stylix.targets.qt.enable = true;
    # Stylix's Kvantum theme fills an unticked checkbox or radio with base02,
    # the menu's own colour, and rims it with base01: in material-darker
    # (#353535 on #353535, rim #303030) the box vanishes. Kvantum uses a
    # copy, "Islands", with a dimmed base04 rim.
    qt.kvantum.settings.General.theme = lib.mkForce "Islands";
    xdg.configFile."Kvantum/Islands".source =
      let
        inherit (config.lib.stylix) colors;
        stylixTheme = "${lib.head config.qt.kvantum.themes}/share/Kvantum/Base16Kvantum";
        unticked = "fill:#${colors.base02};stroke:#${colors.base01}";
      in
      pkgs.runCommandLocal "islands-kvantum" { } ''
        mkdir $out
        cp ${stylixTheme}/Base16Kvantum.kvconfig $out/Islands.kvconfig
        grep -q '${unticked}' ${stylixTheme}/Base16Kvantum.svg
        sed 's/${unticked}/fill:#${colors.base02};stroke:#${colors.base04};stroke-opacity:0.55/g' \
          ${stylixTheme}/Base16Kvantum.svg > $out/Islands.svg
      '';
    stylix.targets.hyprlock.enable = lib.mkForce false;
    stylix.targets.hyprpaper.enable = lib.mkForce false;
    # The hyprland target would also turn hyprpaper on to show stylix.image;
    # the wallpaper is swaybg (wms/hypr/wallpaper.nix).
    stylix.targets.hyprland.hyprpaper.enable = false;

    fonts.fontconfig = {
      # Fonts from home.packages, through each generation's own font folder
      # and a cache built with it. Otherwise they're only found through
      # ~/.nix-profile, whose cache never looks out of date (store paths are
      # all dated 1970), so a font change didn't show until fc-cache -f.
      enable = true;

      # The icon fonts: Nerd Font icons in text come from Symbols Nerd Font.
      # - Symbols Nerd Font goes straight after the UI font, ahead of
      #   Cascadia Code NF, whose icons are sized for a terminal cell and came
      #   out far smaller in the bar.
      # - They have only a Regular face, so in bold GTK text (waybar's
      #   workspace labels were) fontconfig fakes bold by thickening their
      #   outlines. Qt fakes its own bold and ignores this, so the islands
      #   bar sets the icons apart in the regular weight. 90-synthetic.conf
      #   does that to a font no heavier than medium; user rules come before
      #   it (50-user.conf), so this calls them bold when bold is asked for.
      configFile.icon-fonts = {
        enable = true;
        priority = 60;
        text = ''
          <?xml version="1.0"?>
          <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
          <fontconfig>
            <match target="pattern">
              <test name="family"><string>${config.stylix.fonts.sansSerif.name}</string></test>
              <edit name="family" mode="append" binding="strong"><string>Symbols Nerd Font</string></edit>
            </match>
          ${
            lib.concatMapStrings
              (family: ''
                <match target="font">
                  <test name="family"><string>${family}</string></test>
                  <test target="pattern" name="weight" compare="more_eq"><const>bold</const></test>
                  <edit name="weight" mode="assign"><const>bold</const></edit>
                </match>
              '')
              [
                "Symbols Nerd Font"
                "Symbols Nerd Font Mono"
              ]
          }</fontconfig>
        '';
      };
    };

    xdg = {
      enable = true;
      mimeApps = {
        enable = true;
        defaultApplications = {
          "x-scheme-handler/https" = [ "chrome-here.desktop" ];
          "x-scheme-handler/http" = [ "chrome-here.desktop" ];
          "text/html" = [ "chrome-here.desktop" ];
          # Chrome claims PDFs itself, through google-chrome.desktop, which
          # skips chrome-here and opens them on some other workspace
          "application/pdf" = [ "chrome-here.desktop" ];
          "inode/directory" = [ "thunar.desktop" ];
        }
        # Text and code in VS Code. Only text/plain was claimed (by code),
        # so .sh went to gvim and .md/.json/.yaml to nothing in particular.
        // lib.genAttrs [
          "text/plain"
          "text/markdown"
          "text/x-log"
          "text/x-patch"
          "text/x-shellscript"
          "application/x-shellscript"
          "text/x-python3"
          "text/x-nix"
          "text/x-go"
          "text/rust"
          "text/javascript"
          "application/typescript"
          "text/x-lua"
          "text/x-qml"
          "application/json"
          "application/yaml"
          "application/toml"
          "application/xml"
        ] (_: [ "code.desktop" ])
        # Archives in File Roller, which is also what thunar-archive-plugin's
        # Extract Here runs; without an archiver installed it did nothing
        // lib.genAttrs [
          "application/zip"
          "application/x-7z-compressed"
          "application/vnd.rar"
          "application/x-tar"
          "application/x-compressed-tar"
          "application/x-bzip-compressed-tar"
          "application/x-xz-compressed-tar"
          "application/x-zstd-compressed-tar"
          "application/gzip"
          "application/x-xz"
          "application/zstd"
        ] (_: [ "org.gnome.FileRoller.desktop" ])
        # Images in Loupe: with nothing set they opened in a browser, which
        # claims them. SVGs too, to look at; Inkscape is in Open With.
        // lib.genAttrs [
          "image/apng"
          "image/avif"
          "image/bmp"
          "image/gif"
          "image/heic"
          "image/jpeg"
          "image/jxl"
          "image/png"
          "image/svg+xml"
          "image/tiff"
          "image/webp"
        ] (_: [ "org.gnome.Loupe.desktop" ]);
      };
      desktopEntries."com.google.Chrome" = {
        name = "Google Chrome (duplicate)";
        noDisplay = true;
        exec = "";
      };
      # Links open in Chrome on the workspace they're clicked from
      desktopEntries.chrome-here = {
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
    };
    home = {
      # CLI tools open links through $BROWSER, not xdg-open
      sessionVariables.BROWSER = "${chromeHere}/bin/chrome-here";
      packages = with pkgs; [
        # DevOpts
        awscli2
        kind
        fluxcd
        kubectl
        kubelogin-oidc
        kubernetes-helm
        kustomize
        istioctl
        cilium-cli

        # Shell Utils
        gh
        forgejo-cli # fj: Forgejo CLI for code.grail.tiberius.com (replaces tea)
        tmux
        tree
        jq
        yubikey-manager
        outfieldr
        libsecret # secret-tool: the keyring from the shell

        # Clipboard
        grim
        wl-clipboard-rs

        # Fonts: Nerd Font icons for text in any font (fonts.fontconfig
        # above), and Ghostty's font-codepoint-map
        nerd-fonts.symbols-only

        # Chat
        slack
        signal-desktop

        # Image viewer (the default for images, above)
        loupe
        # Archiver (the default for archives, above); thunar-archive-plugin
        # finds it through its org.gnome.FileRoller.tap
        file-roller
      ];
      file."Wallpapers" = {
        recursive = true;
        source = ../stylix/assets/walls;
        target = "Wallpapers/Wallpapers/..";
      };
    };
    # fj (forgejo-cli) only offers `fj auth login` (OAuth + PKCE) for hosts it
    # has a client id for; otherwise it says "doesn't support login". This is a
    # dedicated "fj" OAuth2 app registered under my Forgejo user (public client,
    # redirect http://127.0.0.1:26218/). Forgejo's built-in tea app can't be shared:
    # one grant per user per app, and tea's grant has a different scope.
    xdg.configFile."forgejo-cli/client_ids".text = ''
      code.grail.tiberius.com 5cba57d5-9fcf-4707-af96-3a3bc9e7ef5a
    '';
    xdg.userDirs = {
      enable = true;
      setSessionVariables = true;

      createDirectories = true;
      desktop = null;
      documents = null;
      music = null;
      templates = null;
      publicShare = null;
    };
    programs = {
      direnv = {
        enable = true;
        nix-direnv.enable = true;
        config.global.hide_env_diff = true;
      };
      btop.enable = true;
      fzf = {
        enable = true;
        enableZshIntegration = true;
      };
      fastfetch.enable = true;
    };
  };
}
