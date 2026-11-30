{ config, lib, ... }:
let
  cfg = config.modules.shells;
in
{
  # The zsh prompt. One line, nothing on the right: a prompt line as wide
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
    programs.zsh.initContent = lib.mkAfter ''
      if (( $+functions[prompt_starship_precmd] )); then
        _starship_render() {
          _starship_prompt="$(${lib.getExe config.programs.starship.package} prompt \
            --terminal-width="$COLUMNS" --keymap="''${KEYMAP:-}" \
            --status="''${STARSHIP_CMD_STATUS:-}" \
            --pipestatus="''${STARSHIP_PIPE_STATUS[*]:-}" \
            --cmd-duration="''${STARSHIP_DURATION:-}" \
            --jobs="$STARSHIP_JOBS_COUNT")"
        }
        precmd_functions+=(_starship_render)
        PROMPT='$_starship_prompt'
        RPROMPT=
      fi
    '';

    # Colours come from Stylix's starship target (base16 palette).
    programs.starship = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        add_newline = false;
        format = lib.concatStrings [
          "$os"
          "$directory"
          "$git_branch"
          "$git_commit"
          "$git_state"
          "$git_status"
          "$nix_shell"
          "$python"
          "$aws"
          "$cmd_duration"
          "$jobs"
          "$status"
          "$character"
        ];
        os = {
          disabled = false;
          format = "[$symbol]($style)";
          symbols.NixOS = " ";
        };
        directory.truncation_length = 4;
        # Only the snowflake: the state (impure) is nearly always the same.
        nix_shell = {
          symbol = "󰜗 ";
          format = "via [$symbol]($style)";
        };
        # Only an active virtualenv, not every directory with .py files.
        python = {
          detect_extensions = [ ];
          detect_files = [ ];
        };
        cmd_duration.min_time = 3000;
        status = {
          disabled = false;
          format = "[✘ $status]($style) ";
        };
      };
    };
  };
}
