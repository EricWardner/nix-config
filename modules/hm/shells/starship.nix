{ config, lib, ... }:
let
  cfg = config.modules.shells;
in
{
  # The zsh prompt. Nothing on the right and no fill: a prompt line as wide
  # as the window gets rewrapped by the terminal on resize and zsh redraws
  # over the wreck (what Powerlevel10k's framed two-line prompt did).
  config = lib.mkIf cfg.zsh.enable {
    # Starship's init puts $(starship prompt) in PROMPT and RPROMPT, so zsh
    # runs it twice on every redraw, resizes included, and the prompt
    # blinks out meanwhile. Render once per command into a variable
    # instead: a redraw only reprints it. Through ${…} rather than
    # assigning PROMPT, so prompt_subst never evaluates a $ or ` that
    # came in with a branch or directory name. Ghostty's integration adds
    # its prompt marks to PS1 after this, at the end of precmd.
    #
    # Transient prompt (Starship has none for zsh): on Enter the prompt
    # just used shrinks to its ❯, so scrollback is commands and output.
    # The variable changes, not PS1, so Ghostty's marks stay around it.
    programs.zsh.initContent =
      let
        starship = lib.getExe config.programs.starship.package;
      in
      lib.mkAfter ''
        if (( $+functions[prompt_starship_precmd] )); then
          _starship_render() {
            _starship_prompt="$(${starship} prompt \
              --terminal-width="$COLUMNS" --keymap="''${KEYMAP:-}" \
              --status="''${STARSHIP_CMD_STATUS:-}" \
              --pipestatus="''${STARSHIP_PIPE_STATUS[*]:-}" \
              --cmd-duration="''${STARSHIP_DURATION:-}" \
              --jobs="$STARSHIP_JOBS_COUNT")"
          }
          precmd_functions+=(_starship_render)
          PROMPT='$_starship_prompt'
          RPROMPT=

          _starship_transient() {
            _starship_prompt="$(${starship} module character \
              --keymap="''${KEYMAP:-}" --status="''${STARSHIP_CMD_STATUS:-}")"
            zle .reset-prompt
            zle -R
          }
          autoload -Uz add-zle-hook-widget
          add-zle-hook-widget line-finish _starship_transient
        fi
      '';

    programs.starship = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        add_newline = false;
        format = lib.concatStrings [
          # Only inside a toolbox/distrobox/podman container.
          "$container"
          # Only over SSH, as root or as another user.
          "$username"
          "$hostname"
          "$directory"
          "$git_branch"
          "$git_commit"
          "$git_state"
          "$git_status"
          "$nix_shell"
          "$python"
          "$aws"
          "$cmd_duration"
          "$line_break"
          "$jobs"
          "$sudo"
          "$status"
          "$character"
        ];

        # Our own colours, not Stylix's base16: Powerlevel10k lean's picks
        # from the xterm 256-colour cube, coloured by kind. Stylix's
        # starship target still writes its base16 palette; this one wins.
        palette = lib.mkForce "classic";
        palettes.classic = {
          path = "#0087af"; # 31 DeepSkyBlue4
          anchor = "#00afff"; # 39 DeepSkyBlue1: the repo name
          branch = "#5fd700"; # 76 Chartreuse3: branch, ahead/behind
          ok = "#5faf00"; # 70 Chartreuse4: ❯ after a success
          change = "#d7af00"; # 178 Gold3: staged and unstaged changes
          alert = "#d70000"; # 160 Red3: conflicts, rebase, exit status
          error = "#ff0000"; # 196 Red1: ❯ after a failure
          quiet = "#87875f"; # 101 Wheat4: untracked, stash, duration, jobs
          env = "#5fafd7"; # 74 SkyBlue3: nix, python, aws, container, sudo
          who = "#d7af87"; # 180 Tan: user and host over SSH
        };

        # The path from ~, not from the repo root (the default in a repo),
        # with the repo name brighter (Starship can anchor the repo root
        # only, not the last folder as Powerlevel10k did). …/ marks a cut.
        directory = {
          truncation_length = 4;
          truncate_to_repo = false;
          truncation_symbol = "…/";
          style = "path";
          before_repo_root_style = "path";
          repo_root_style = "bold anchor";
          read_only = " 󰌾";
          read_only_style = "alert";
        };
        # Octicons git-branch (U+F418): the default (U+E0A0) is a full-height
        # Powerline glyph and stands taller than the text.
        git_branch = {
          symbol = " ";
          style = "bold branch";
        };
        git_commit.style = "bold branch";
        git_state.style = "bold alert";
        # Counts, no brackets: ↑1↓1 +1 !2 ?3. ↑↓ are Cascadia's own; the
        # default ⇡⇣⇕ fall back to DejaVu (ghostty.nix). Deleted is - so it
        # isn't taken for the ✘ exit status.
        git_status = {
          format = "($ahead_behind$conflicted$staged$modified$renamed$deleted$typechanged$untracked$stashed)";
          ahead = "[↑\${count}](branch) ";
          behind = "[↓\${count}](branch) ";
          diverged = "[↑\${ahead_count}↓\${behind_count}](branch) ";
          conflicted = "[=\${count}](bold alert) ";
          staged = "[+\${count}](bold change) ";
          modified = "[!\${count}](bold change) ";
          renamed = "[»\${count}](bold change) ";
          deleted = "[-\${count}](bold change) ";
          typechanged = "";
          untracked = "[?\${count}](quiet) ";
          stashed = "[\\$\${count}](quiet) ";
        };
        # Only the Nix logo (Material Design, U+F1105): the state (impure) is
        # nearly always the same, the name nix-shell-env.
        nix_shell = {
          symbol = "󱄅 ";
          format = "via [$symbol]($style)";
          style = "bold env";
        };
        # Only an active virtualenv, not every directory with .py files.
        python = {
          detect_extensions = [ ];
          detect_files = [ ];
          symbol = " ";
          style = "env";
        };
        # Nerd Font icons from Starship's nerd-font-symbols preset in place
        # of its default emoji (🐍 ☁️ 🌐 🔒); AWS from Devicons, as the
        # preset's Font Awesome one isn't in Cascadia Code NF.
        aws = {
          symbol = " ";
          style = "bold env";
        };
        container = {
          symbol = "";
          style = "bold env";
        };
        username = {
          style_user = "bold who";
          style_root = "bold alert";
        };
        hostname = {
          ssh_symbol = " ";
          style = "bold who";
        };
        cmd_duration = {
          min_time = 3000;
          style = "quiet";
        };
        jobs.style = "bold quiet";
        # Unlocked padlock while sudo still has the password cached (per
        # terminal). Checked with sudo -Nnv: no prompt, nothing logged.
        sudo = {
          disabled = false;
          symbol = " ";
          format = "[$symbol]($style)";
          style = "bold env";
        };
        # ✘ 1, ✘ 130 INT, and each stage of a pipe: ✘ 0|1|0.
        status = {
          disabled = false;
          format = "[✘ $int( $signal_name)]($style) ";
          pipestatus = true;
          pipestatus_format = "[✘ $pipestatus]($style) ";
          pipestatus_segment_format = "$int";
          style = "bold alert";
        };
        character = {
          success_symbol = "[❯](bold ok)";
          error_symbol = "[❯](bold error)";
        };
      };
    };
  };
}
