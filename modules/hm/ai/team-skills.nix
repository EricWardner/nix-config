{
  inputs,
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.modules.ai.team-skills;
  skills = inputs.team-claude-skills.packages.${pkgs.stdenv.hostPlatform.system};
in
{
  options.modules.ai.team-skills = {
    enable = lib.mkEnableOption "Enable team Claude skills from the shared skills repository";
  };

  # Linked file by file into ~/.claude/skills, beside skills from elsewhere
  # (gitnexus's), and gone from there once dropped from the repository
  config = lib.mkIf cfg.enable {
    programs.claude-code.skills = "${skills.claude-skills-all}/share/claude-skills";
  };
}
