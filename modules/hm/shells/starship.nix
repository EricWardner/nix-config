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

    # Colours come from Stylix's starship target (base16 palette).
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
        # Colours by kind: where (cyan), branch (purple), working tree
        # (green/yellow/red), background (base04 grey), environment (blue).
        #
        # The path from ~, not from the repo root (the default in a repo).
        directory = {
          truncation_length = 4;
          truncate_to_repo = false;
          # Parents faded, the repo name bold (Starship can anchor the repo
          # root only, not the last folder as Powerlevel10k did).
          style = "cyan";
          before_repo_root_style = "dimmed cyan";
          repo_root_style = "bold cyan";
        };
        # Octicons git-branch (U+F418): the default (U+E0A0) is a full-height
        # Powerline glyph and stands taller than the text.
        git_branch.symbol = " ";
        # Counts, no brackets: ↑1↓1 +1 !2 ?3. Ahead/behind take the branch's
        # purple, as they describe the branch. ↑↓ are Cascadia's own; the
        # default ⇡⇣⇕ fall back to DejaVu (ghostty.nix). Deleted is - so it
        # isn't taken for the ✘ exit status.
        git_status = {
          format = "($ahead_behind$conflicted$staged$modified$renamed$deleted$typechanged$untracked$stashed)";
          ahead = "[↑\${count}](purple) ";
          behind = "[↓\${count}](purple) ";
          diverged = "[↑\${ahead_count}↓\${behind_count}](purple) ";
          conflicted = "[=\${count}](bold red) ";
          staged = "[+\${count}](bold green) ";
          modified = "[!\${count}](bold yellow) ";
          renamed = "[»\${count}](bold yellow) ";
          deleted = "[-\${count}](bold yellow) ";
          typechanged = "";
          untracked = "[?\${count}](base04) ";
          stashed = "[\\$\${count}](base04) ";
        };
        # Only the Nix logo (Material Design, U+F1105): the state (impure) is
        # nearly always the same, the name nix-shell-env.
        nix_shell = {
          symbol = "󱄅 ";
          format = "via [$symbol]($style)";
        };
        # Only an active virtualenv, not every directory with .py files.
        python = {
          detect_extensions = [ ];
          detect_files = [ ];
        };
        cmd_duration = {
          min_time = 3000;
          style = "base04";
        };
        # Unlocked padlock while sudo still has the password cached (per
        # terminal). Checked with sudo -Nnv: no prompt, nothing logged.
        sudo = {
          disabled = false;
          symbol = " ";
          format = "[$symbol]($style)";
        };
        # ✘ 1, ✘ 130 INT, and each stage of a pipe: ✘ 0|1|0.
        status = {
          disabled = false;
          format = "[✘ $int( $signal_name)]($style) ";
          pipestatus = true;
          pipestatus_format = "[✘ $pipestatus]($style) ";
          pipestatus_segment_format = "$int";
        };
      };
    };
  };
}
