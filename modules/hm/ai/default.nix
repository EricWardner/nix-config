{
  imports = [
    ./gitnexus
    ./team-skills.nix
  ];

  # Claude Code keeps its own settings (the model, permissions) in
  # ~/.claude/settings.json, so what's declared here is merged into that
  # file on each switch rather than the file being a link into the store
  config.programs.claude-code = {
    enable = true;
    mutableSettings = true;
    context = ./CLAUDE.md;
  };
}
