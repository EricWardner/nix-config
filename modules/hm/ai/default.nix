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

  # In the battery page's lists, and on its notifications (it sends them
  # through the terminal)
  config.modules.islands.apps = [
    {
      command = "^claude$";
      name = "Claude Code";
      icon = ./claude.svg;
    }
  ];
}
