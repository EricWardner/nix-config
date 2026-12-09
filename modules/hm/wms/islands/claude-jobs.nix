# The job island's view of Claude Code (shell/Jobs.qml). Part of the
# islands module; leave out its import to keep ~/.claude/settings.json
# untouched.
{
  config,
  lib,
  pkgs,
  ...
}:
let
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
in
{
  config = lib.mkIf config.modules.islands.enable {
    home.packages = [ islandsClaudeJob ];
    home.activation.islandsClaudeHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${lib.getExe installClaudeHooks}
    '';
  };
}
