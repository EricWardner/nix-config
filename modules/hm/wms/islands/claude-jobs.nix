# The job island's view of Claude Code (shell/Jobs.qml). Part of the
# islands module.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Claude Code's prompt and agent hooks call it to put a prompt still
  # being worked on in the job island
  islandsClaudeJob = pkgs.writeShellApplication {
    name = "islands-claude-job";
    runtimeInputs = with pkgs; [
      jq
      coreutils
      util-linux
    ];
    text = builtins.readFile ./islands-claude-job;
  };
in
{
  config = lib.mkIf config.modules.islands.enable {
    home.packages = [ islandsClaudeJob ];
    # Those hooks, by event, merged into ~/.claude/settings.json (see
    # modules/hm/ai). Each replaces whatever that event had there.
    programs.claude-code.settings.hooks =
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
        };
  };
}
