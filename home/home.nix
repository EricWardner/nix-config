{
  pkgs,
  ...
}:
let
  # Electron picks its secret store from XDG_CURRENT_DESKTOP, and under
  # Hyprland it falls back to plain text even with gnome-keyring running:
  # no saved sign-in. Its desktop entry runs claude-desktop from PATH, so
  # it gets the flag too.
  claude-desktop = pkgs.symlinkJoin {
    name = "claude-desktop";
    paths = [ pkgs.claude-desktop ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/claude-desktop --add-flags --password-store=gnome-libsecret
    '';
  };
in
{
  imports = [
    ../modules/hm
  ];
  dconf.settings = {
    "org/gnome/desktop/interface" = {
      color-scheme = "prefer-dark";
    };
  };
  stylix = {
    targets.k9s.enable = true;
    # Rofi isn't used, and the target still sets programs.rofi.font, which
    # Home Manager renamed to programs.rofi.settings.font: a warning on
    # every evaluation until stylix catches up.
    targets.rofi.enable = false;
    # The gtksourceview target also patches the library itself (its overlay),
    # which changes the hash of everything built on it: Inkscape then misses
    # cache.nixos.org and compiles from source on every nixpkgs update. The
    # target still installs its style under ~/.local/share/gtksourceview-*,
    # where GtkSourceView finds it without the patch.
    overlays.enable = false;
    cursor.package = pkgs.rose-pine-cursor;
    cursor.name = "BreezeX-RosePine-Linux";
    cursor.size = 24;
  };
  # Stylix populates home.pointerCursor from stylix.cursor but doesn't set
  # enable; home-manager deprecated inferring it. Drop once stylix does
  # this itself.
  home.pointerCursor.enable = true;
  modules = {
    ai.gitnexus.enable = true;
    ai.team-skills.enable = true;
    editors.vscode.enable = true;
    chrome.profiles = {
      chrome-work = {
        label = "Work";
        dir = "Default";
        keywords = "work;tiberius";
      };
      chrome-personal = {
        label = "Personal";
        dir = "Profile 1";
        keywords = "personal;gmail;home";
      };
    };
  };
  home.packages = with pkgs; [
    socat
    mpv
    stremio-linux-shell
    inkscape
    discord
    unzip
    claude-code
    claude-desktop # the wrapped one above: the let wins over `with pkgs`
    openssl
    libnotify
    stern
    ssm-session-manager-plugin
    v4l-utils
    cameractrls
  ];

  home.sessionVariables = {
    EDITOR = "vim";
    SOPS_AGE_SSH_PRIVATE_KEY_FILE = "$HOME/.ssh/id_ed25519_sops";
  };
  gtk = {
    enable = true;
    iconTheme = {
      package = pkgs.papirus-icon-theme;
      name = "Papirus-Dark";
    };
  };

  stylix.targets.gtk.extraCss = ''
    /* Menu hover styling for GTK apps */
    window > menu > menuitem:hover,
    window > menu > menuitem:hover > check,
    window > menu > menuitem:hover > box,
    window > menu > menuitem:hover > box > *,
    window > menu > menuitem:hover > label,
    window > menu > menuitem:hover > label > *,
    window > menu > menuitem:hover > arrow {
      background-color: @theme_selected_bg_color;
      color: @theme_selected_fg_color;
    }
  '';
}
