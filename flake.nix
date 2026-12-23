{
  description = "My personal flake";
  inputs = {
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # Claude Code, Claude Desktop and GitNexus. Deliberately does NOT follow
    # our nixpkgs: they are built against numtide's pin so their binary
    # cache (cache.numtide.com, in modules/nixos) stays hit.
    llm-agents.url = "github:numtide/llm-agents.nix";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tiberius-nix = {
      url = "git+https://code.grail.tiberius.com/grail/TiberiusNix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    team-claude-skills = {
      url = "git+ssh://git@github.com/tiberius-grail/team-claude-skills";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      stylix,
      home-manager,
      disko,
      nixos-hardware,
      treefmt-nix,
      pre-commit-hooks,
      llm-agents,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [
          # numtide's own builds (what their cache holds), not rebuilt
          # against our nixpkgs
          (_: _: {
            inherit (llm-agents.packages.${system}) claude-code claude-desktop gitnexus;
          })
          inputs.tiberius-nix.overlays.default
          self.overlays.default
        ];
      };
      user = {
        username = "ewardner";
        # Where this repo is checked out: nh and nix-keep work from it
        flake = "/home/ewardner/nix-config";
        fullName = "Eric Wardner";
        work = {
          email = "ewardner@tiberius.com";
          signingKey = "~/.ssh/id_ed25519_sk.pub";
          githubOrg = "tiberius-grail";
        };
        personal = {
          email = "ewardner22@gmail.com";
          signingKey = "~/.ssh/id_ed25519_sk.pub";
          githubUsername = "EricWardner";
        };
      };
      treefmtEval = treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
    in
    {
      formatter.${system} = treefmtEval.config.build.wrapper;
      checks.${system} = {
        pre-commit-check = pkgs.callPackage ./pre-commit.nix {
          inherit pre-commit-hooks treefmtEval;
        };
        # The weather's logic in the islands shell, under Node
        islands-almanac =
          let
            islands = ./modules/hm/wms/islands;
          in
          pkgs.runCommand "islands-almanac-tests"
            {
              nativeBuildInputs = [ pkgs.nodejs ];
              src = pkgs.lib.fileset.toSource {
                root = islands;
                fileset = pkgs.lib.fileset.unions [
                  (islands + "/shell/Almanac.js")
                  (islands + "/tests")
                ];
              };
            }
            ''
              cd "$src"
              node --test tests/*.test.mjs
              touch "$out"
            '';
        # The islands shell's Wi-Fi share codes, decoded again
        islands-wifi-share =
          pkgs.runCommand "islands-wifi-share-tests"
            {
              nativeBuildInputs = [
                pkgs.qrtool
                pkgs.jq
              ];
              src = pkgs.lib.fileset.toSource {
                root = ./modules/hm/wms/islands;
                fileset = pkgs.lib.fileset.unions [
                  ./modules/hm/wms/islands/islands-wifi-share
                  ./modules/hm/wms/islands/tests/wifi-share.test.sh
                ];
              };
            }
            ''
              cd "$src"
              bash tests/wifi-share.test.sh
              touch "$out"
            '';
      };
      # Our own packages (pkgs/), in pkgs for every module
      overlays.default = import ./pkgs/overlay.nix;
      packages.${system} = {
        inherit (pkgs)
          bar-tools
          islands-agent
          capture-preview
          fluent-symbols
          ;
        # The installer image: `nix build .#iso` (hosts/iso)
        iso = self.nixosConfigurations.iso.config.system.build.isoImage;
      };
      devShells.${system} = {
        default = pkgs.mkShell {
          inherit (self.checks.${system}.pre-commit-check) shellHook;
          packages = self.checks.${system}.pre-commit-check.enabledPackages ++ [
            treefmtEval.config.build.wrapper
          ];
          env = {
            CLAUDE_INSTANCE = "nix-config";
            CONTEXT_DOCS_ROOT = "/home/ewardner/nix-config/.claude";
          };
        };
        # Rust toolchain for the packages in pkgs/, with what each needs to
        # build (capture-preview's GTK): `nix develop .#bar-tools`
        bar-tools = pkgs.mkShell {
          inputsFrom = with pkgs; [
            bar-tools
            islands-agent
            capture-preview
          ];
          packages = with pkgs; [
            cargo
            rustc
            clippy
            rustfmt
            rust-analyzer
          ];
        };
      };
      nixosConfigurations =
        let
          hosts = {
            framework-13003y = {
              hardwareModules = [
                nixos-hardware.nixosModules.framework-amd-ai-300-series
              ];
            };
          };
          mkSystem =
            hostname:
            { hardwareModules }:
            nixpkgs.lib.nixosSystem {
              inherit pkgs system;
              specialArgs = {
                inherit user inputs;
              };
              modules = hardwareModules ++ [
                ./hosts/${hostname}/configuration.nix
                stylix.nixosModules.stylix
                disko.nixosModules.disko
              ];
            };
        in
        (builtins.mapAttrs mkSystem hosts)
        // {
          # Minimal Installation ISO (special case)
          iso = nixpkgs.lib.nixosSystem {
            inherit pkgs system;
            specialArgs = {
              inherit user;
            };
            modules = [ ./hosts/iso/configuration.nix ];
          };
        };
      homeConfigurations =
        let
          mkHome =
            hostname:
            home-manager.lib.homeManagerConfiguration {
              inherit pkgs;
              extraSpecialArgs = {
                inherit inputs user;
              };
              modules = [
                {
                  home.username = user.username;
                  home.stateVersion = "25.05";
                  home.homeDirectory = "/home/${user.username}";
                }
                ./home/home.nix
                ./hosts/${hostname}/home-overrides.nix
                stylix.homeModules.stylix
              ];
            };
        in
        {
          "${user.username}@framework-13003y" = mkHome "framework-13003y";
        };
    };
}
