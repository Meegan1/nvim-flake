{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";
    wrappers.url = "github:nix-community/nix-wrapper-modules";
    wrappers.inputs.nixpkgs.follows = "nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
    # Needed otherwise it conflicts with luajit in other plugins
    neovim-nightly-overlay.inputs.nixpkgs.follows = "nixpkgs";

    "plugins-dropbar.nvim" = {
      url = "github:Bekaboo/dropbar.nvim";
      flake = false;
    };
    "plugins-mcphub.nvim" = {
      url = "github:bahaaza/mcphub.nvim";
      flake = false;
    };
    "plugins-mdx.nvim" = {
      url = "github:davidmh/mdx.nvim";
      flake = false;
    };
    "plugins-nx.nvim" = {
      url = "github:Sewb21/nx.nvim";
      flake = false;
    };
    "plugins-screenkey.nvim" = {
      url = "github:NStefan002/screenkey.nvim";
      flake = false;
    };
    plugins-lze = {
      url = "github:BirdeeHub/lze";
      flake = false;
    };
    "plugins-snacks.nvim" = {
      url = "github:folke/snacks.nvim";
      flake = false;
    };
    plugins-nvim-nio = {
      url = "github:nvim-neotest/nvim-nio";
      flake = false;
    };
    plugins-neotest = {
      url = "github:nvim-neotest/neotest";
      flake = false;
    };
    plugins-neotest-vitest = {
      url = "github:marilari88/neotest-vitest";
      flake = false;
    };
    plugins-blink-cmp-git = {
      url = "github:Kaiser-Yang/blink-cmp-git";
      flake = false;
    };
    "plugins-blink-emoji.nvim" = {
      url = "github:moyiz/blink-emoji.nvim";
      flake = false;
    };
    "plugins-octo.nvim" = {
      url = "github:pwntester/octo.nvim";
      flake = false;
    };
    "plugins-copilot.lua" = {
      url = "github:zbirenbaum/copilot.lua";
      flake = false;
    };
    "plugins-codecompanion.nvim" = {
      url = "github:olimorris/codecompanion.nvim";
      flake = false;
    };
    "plugins-codecompanion-history.nvim" = {
      url = "github:ravitemer/codecompanion-history.nvim";
      flake = false;
    };
    "plugins-fzf-lua" = {
      url = "github:ibhagwan/fzf-lua";
      flake = false;
    };
    "plugins-minuet-ai.nvim" = {
      url = "github:milanglacier/minuet-ai.nvim";
      flake = false;
    };
    "plugins-codediff.nvim" = {
      url = "github:esmuellert/codediff.nvim";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      wrappers,
      flake-parts,
      ...
    }:
    let
      # Install-module wrapper: run the whole nvim stack on this flake's own
      # pinned nixpkgs instead of the consumer's. The wrapper's lua env merges
      # every plugin's lua deps with neovim's own interpreter, so mixing
      # nixpkgs instances puts two luajits in one env and the build fails on
      # bin/lua collisions.
      nvimInstallModule =
        { lib, pkgs, ... }:
        {
          imports = [ self.wrappers.nvim.install ];
          # The install machinery defaults pkgs to the consumer's (plain value
          # under mkIf, priority 100) — mkDefault would lose to it, so sit
          # just below plain: beats the default, yields to an explicit
          # consumer mkForce.
          nvim.pkgs = lib.mkOverride 90 (
            import nixpkgs {
              inherit (pkgs.stdenv.hostPlatform) system;
              config.allowUnfree = true;
            }
          );
        };
    in
    # https://flake.parts/module-arguments.html
    flake-parts.lib.mkFlake { inherit inputs; } (
      top@{
        config,
        withSystem,
        moduleWithSystem,
        ...
      }:
      {
        imports = [
          # Official flake-parts integration: registers `flake.wrappers.*`,
          # builds `packages.<system>.<name>` for each wrapper, and provides
          # `perSystem.wrappers.*` options.
          wrappers.flakeModules.wrappers
        ];
        systems = [
          # systems for which you want to build the `perSystem` attributes
          "x86_64-linux"
          "aarch64-linux"
          "x86_64-darwin"
          "aarch64-darwin"
        ];

        flake.wrappers.nvim =
          { pkgs, wlib, ... }:
          {
            imports = [
              wlib.wrapperModules.neovim
              (nixpkgs.lib.modules.importApply ./nix/module.nix inputs)
            ];
          };

        # A second package (`unwrap-nvim`): same plugins and CLI deps, but the
        # config is loaded from the live `~/.config/nvim` instead of the store
        # copy, so the config can be iterated on without a rebuild.
        flake.wrappers.nvim-unwrapped =
          {
            pkgs,
            wlib,
            lib,
            ...
          }:
          {
            imports = [
              wlib.wrapperModules.neovim
              (nixpkgs.lib.modules.importApply ./nix/module.nix inputs)
            ];
            impureConfig = true;
            binName = "unwrap-nvim";
            settings.aliases = lib.mkForce [ ];
            settings.dont_link = true;
          };

        # Home Manager and NixOS install modules.
        flake.nixosModules = {
          default = self.nixosModules.nvim;
          nvim = nvimInstallModule;
        };
        flake.homeModules = {
          default = self.homeModules.nvim;
          nvim = nvimInstallModule;
        };

        flake.overlays = {
          default = self.overlays.nvim;
          nvim = final: prev: { nvim = self.wrappers.nvim.wrap { pkgs = final; }; };
        };

        perSystem =
          {
            config,
            pkgs,
            system,
            ...
          }:
          {
            # The pkgs used to evaluate the wrappers into packages.
            wrappers.pkgs = import nixpkgs {
              inherit system;
              config.allowUnfree = true;
            };

            packages.default = config.packages.nvim;

            devShells.default = pkgs.mkShell {
              name = "nvim";
              packages = [ config.packages.nvim ];
              inputsFrom = [ ];
              shellHook = "";
            };
          };
      }
    );
}
