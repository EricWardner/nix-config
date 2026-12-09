{ ... }:
{
  projectRootFile = "flake.nix";
  settings.global.excludes = [
    ".envrc"
  ];
  programs = {
    shellcheck.enable = true;
    shfmt = {
      enable = true;
      indent_size = 2;
    };
    stylua.enable = true;
    deadnix.enable = true;
    nixfmt.enable = true;
    # Run deadnix first, then run nixfmt by increasing the priority of nixfmt
    nixfmt.priority = 1;
    prettier.enable = true;
    taplo.enable = true;
    rustfmt = {
      enable = true;
      edition = "2024";
    };
  };
}
