# Neovim wrapper module, evaluated with nix-wrapper-modules.
# https://nix-community.github.io/nix-wrapper-modules/wrapperModules/neovim.html
#
# Plugins and their CLI dependencies are organised into "categories": one
# top-level spec below per category, whose:
#
#   - `data`        lists the category's plugins (`lazy = false` installs to
#                   start/, `lazy = true` to opt/, where lze loads them)
#   - `runtimePkgs` lists the category's CLI dependencies (lsps, formatters,
#                   ...) which are placed on the PATH of the wrapper
#   - `enable`      gates the whole spec: `true` unless explicitly disabled
#
# The enable states are exported to lua as `settings.cats` (see ./nvim-lib.nix)
# and read there with `require("utils.nix").cat()`. The plugin configurations
# themselves live in the lua files (`lua/plugins/*.lua` + `lua/utils/lzeCats.lua`).
#
# NOTE: the remote plugin hosts (python3/node) could alternatively be provided
# via `hosts.python3.nvim-host.enable = true;` / `hosts.node.nvim-host.enable = true;`.
# For now their bits are simply placed on the PATH like the other CLI deps.
inputs:
{
  config,
  wlib,
  lib,
  pkgs,
  options,
  ...
}:
let
  # Plugins built from the flake inputs named `plugins-<name>`.
  neovimPlugins = config.nvim-lib.neovimPlugins;

  laravel-ls = pkgs.callPackage ./laravel-ls.nix { };
  tree-sitter = pkgs.callPackage ./tree-sitter.nix { };

  # codediff.nvim's native library, built from the plugin source and bundled
  # into the plugin package. The plugin normally downloads
  # `libvscode_diff_<version>.dylib` into its own directory at runtime, which
  # always fails on the read-only nix store with
  # "curl: (23) client returned ERROR on write".
  libvscode-diff = pkgs.stdenv.mkDerivation {
    pname = "libvscode-diff";
    version = lib.trim (builtins.readFile "${inputs."plugins-codediff.nvim"}/VERSION");
    src = inputs."plugins-codediff.nvim";
    nativeBuildInputs = [ pkgs.cmake ];
    # OpenMP is optional upstream (parallel char-level diff);
    # disable it for a dependency-free sequential build.
    cmakeFlags = [ "-DENABLE_OPENMP=OFF" ];
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      lib="$(find . \( -name 'libvscode_diff*.dylib' -o -name 'libvscode_diff*.so' \) -not -path '*/CMakeFiles/*' | head -1)"
      cp "$lib" $out/libvscode_diff.dylib
      runHook postInstall
    '';
  };

  codediff-nvim =
    (config.nvim-lib.mkPlugin "codediff.nvim" inputs."plugins-codediff.nvim").overrideAttrs
      (old: {
        postInstall = (old.postInstall or "") + ''
          cp ${libvscode-diff}/libvscode_diff.dylib "$out/libvscode_diff_$(cat "$out/VERSION").dylib"
        '';
      });

  # The colorscheme plugin for the configured `settings.colorscheme`.
  colorschemePlugin =
    let
      schemes = with pkgs.vimPlugins; {
        "default" = [ ];
        "gruvbox" = gruvbox-nvim;
        "tokyonight" = tokyonight-nvim;
        "onedark" = onedark-nvim;
        "catppuccin" = catppuccin-nvim;
      };
    in
    pkgs.lib.attrByPath [ config.settings.colorscheme ] schemes."default" schemes;
in
{
  imports = [
    wlib.wrapperModules.neovim
    # settings.cats, nvim-lib.pluginsFromPrefix, the specMods runtimePkgs /
    # wrappers / mainInfo fields and the runtimePkgs collection.
    ./nvim-lib.nix
  ];

  # Provide a second package (`unwrap-nvim`) that loads the live
  # `~/.config/nvim` instead of the nix-provisioned copy, so the config can
  # be iterated on without rebuilding, while plugins and CLI deps still come
  # from nix.
  options.impureConfig = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Load the live config directory (`vim.fn.stdpath('config')`) instead of
      the nix-provisioned copy of this repository. Plugins and CLI
      dependencies still come from nix; only the config source changes.
    '';
  };

  # Makes plugins autobuilt from our inputs available with
  # `config.nvim-lib.neovimPlugins.<name_without_prefix>`.
  options.nvim-lib.neovimPlugins = lib.mkOption {
    readOnly = true;
    type = lib.types.attrsOf wlib.types.stringable;
    default = config.nvim-lib.pluginsFromPrefix "plugins-" inputs;
  };

  # Modules use `nvim.enable = true;` instead of `wrappers.nvim.*`
  config.install.optionLocation = lib.mkDefault [ "nvim" ];

  config.package = inputs.neovim-nightly-overlay.packages.${pkgs.stdenv.hostPlatform.system}.neovim;

  # By default the nix-provisioned copy of this repository is the config
  # directory. With `impureConfig`, point it at the live `~/.config/nvim`
  # instead (see the `impureConfig` option above).
  config.settings.config_directory = lib.mkIf config.impureConfig (
    lib.generators.mkLuaInline "vim.fn.stdpath('config')"
  );

  config.settings.aliases = lib.mkDefault [ "vim" ];

  # Value categories. Read in lua with `require("utils.nix").setting(...)`.
  config.settings.colorscheme = "catppuccin";
  config.settings.options.noice.cmdline.view = "cmdline";

  config.specs = {
    # -----------------------------------------------------------------------
    # Startup (loaded immediately)
    # -----------------------------------------------------------------------
    general = {
      lazy = false;
      data = [
        pkgs.vimPlugins.plenary-nvim
        neovimPlugins.lze
      ];
      runtimePkgs = with pkgs; [
        perl5Packages.NeovimExt
        python315Packages.pynvim
        neovim-node-client
        ripgrep
        fzf
      ];
    };

    lsp = {
      lazy = false;
      data = [
        pkgs.vimPlugins.nvim-lspconfig
        {
          data = pkgs.vimPlugins.lazydev-nvim;
          lazy = true;
        }
      ];
      runtimePkgs = with pkgs; [
        lua-language-server
        typescript-language-server
        typescript
        yaml-language-server
        vscode-langservers-extracted
        nixd
        copilot-language-server
        astro-language-server
        tailwindcss-language-server
        shopify-cli
        intelephense
        laravel-ls
        tombi
      ];
    };

    treesitter = {
      lazy = false;
      data = [ pkgs.vimPlugins.nvim-treesitter ];
      runtimePkgs = [
        tree-sitter
      ];
    };

    themer = {
      lazy = false;
      data = [ colorschemePlugin ];
    };

    auto-session = {
      lazy = false;
      data = [ pkgs.vimPlugins.auto-session ];
    };

    dashboard = {
      lazy = false;
      data = [ pkgs.vimPlugins.alpha-nvim ];
    };

    oil = {
      lazy = false;
      data = [ pkgs.vimPlugins.oil-nvim ];
    };

    # -----------------------------------------------------------------------
    # Optional: these plugins are installed to opt/ and loaded by lze on
    # demand. Everything below is enabled unless it sets `enable = false`.
    # -----------------------------------------------------------------------
    git = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        vim-fugitive
        vim-rhubarb
        vim-git
        gitsigns-nvim
      ];
      runtimePkgs = [ pkgs.git ];
    };

    abolish = {
      lazy = true;
      data = [ pkgs.vimPlugins.vim-abolish ];
    };

    arrow = {
      lazy = true;
      data = [ pkgs.vimPlugins.arrow-nvim ];
    };

    autopairs = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        nvim-autopairs
        nvim-ts-autotag
      ];
    };

    blink = {
      lazy = true;
      data = [
        pkgs.vimPlugins.blink-cmp
        neovimPlugins.blink-cmp-git
        neovimPlugins."blink-emoji.nvim"
      ];
    };

    camelcase = {
      lazy = true;
      data = [ pkgs.vimPlugins.camelcasemotion ];
    };

    codecompanion = {
      lazy = true;
      data = [
        neovimPlugins."codecompanion.nvim"
        neovimPlugins."codecompanion-history.nvim"
        neovimPlugins."mcphub.nvim"
      ];
    };

    codediff = {
      lazy = true;
      data = [ codediff-nvim ];
    };

    colorizer = {
      lazy = true;
      data = [ pkgs.vimPlugins.nvim-colorizer-lua ];
    };

    conform = {
      lazy = true;
      data = [ pkgs.vimPlugins.conform-nvim ];
      runtimePkgs = with pkgs; [
        stylua
        prettier
        # formats nix files; also used by nixd's `formatting.command`
        nixfmt
      ];
    };

    comment = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        nvim-ts-context-commentstring
        comment-nvim
      ];
    };

    dadbod = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        vim-dadbod
        vim-dadbod-ui
        vim-dadbod-completion
      ];
    };

    dap = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        nvim-dap
        nvim-dap-ui
        nvim-dap-virtual-text
      ];
    };

    dropbar = {
      lazy = true;
      data = [ neovimPlugins."dropbar.nvim" ];
    };

    flash = {
      lazy = true;
      data = [ pkgs.vimPlugins.flash-nvim ];
    };

    github = {
      lazy = true;
      data = [ neovimPlugins."octo.nvim" ];
    };

    glance = {
      lazy = true;
      data = [ pkgs.vimPlugins.glance-nvim ];
    };

    grug-far = {
      lazy = true;
      data = [ pkgs.vimPlugins.grug-far-nvim ];
    };

    hydra = {
      lazy = true;
      data = [ pkgs.vimPlugins.hydra-nvim ];
    };

    incline = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        incline-nvim
        nvim-web-devicons
      ];
    };

    kulala = {
      lazy = true;
      data = [ pkgs.vimPlugins.kulala-nvim ];
    };

    latex = {
      lazy = true;
      data = [ pkgs.vimPlugins.vimtex ];
    };

    lualine = {
      lazy = true;
      data = [
        pkgs.vimPlugins.lualine-nvim
      ]
      ++ lib.optionals config.specs.copilot.enable [ pkgs.vimPlugins.copilot-lualine ];
    };

    markdown = {
      lazy = true;
      data = [ pkgs.vimPlugins.render-markdown-nvim ];
    };

    mdx = {
      lazy = true;
      data = [ neovimPlugins."mdx.nvim" ];
    };

    move = {
      lazy = true;
      data = [ pkgs.vimPlugins.mini-move ];
    };

    noice = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        noice-nvim
        nui-nvim
      ];
    };

    overseer = {
      lazy = true;
      data = [ pkgs.vimPlugins.overseer-nvim ];
    };

    qmk = {
      lazy = true;
      data = [ pkgs.vimPlugins.qmk-nvim ];
    };

    repeat = {
      lazy = true;
      data = [ pkgs.vimPlugins.vim-repeat ];
    };

    schemastore = {
      lazy = true;
      data = [ pkgs.vimPlugins.SchemaStore-nvim ];
    };

    screenkey = {
      lazy = true;
      data = [ neovimPlugins."screenkey.nvim" ];
    };

    snacks = {
      lazy = true;
      data = [ neovimPlugins."snacks.nvim" ];
    };

    splitjoin = {
      lazy = true;
      data = [ pkgs.vimPlugins.splitjoin-vim ];
    };

    surround = {
      lazy = true;
      data = [ pkgs.vimPlugins.nvim-surround ];
    };

    testing = {
      lazy = true;
      data = with neovimPlugins; [
        neotest
        neotest-vitest
        nvim-nio
      ];
    };

    textobjects = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        mini-ai
        vim-textobj-user
        vim-textobj-entire
        vim-textobj-line
      ];
    };

    todo-comments = {
      lazy = true;
      data = [ pkgs.vimPlugins.todo-comments-nvim ];
    };

    trouble = {
      lazy = true;
      data = [ pkgs.vimPlugins.trouble-nvim ];
    };

    typst = {
      lazy = true;
      data = [ pkgs.vimPlugins.typst-preview-nvim ];
    };

    ufo = {
      lazy = true;
      data = with pkgs.vimPlugins; [
        promise-async
        nvim-ufo
      ];
    };

    which-key = {
      lazy = true;
      data = [ pkgs.vimPlugins.which-key-nvim ];
    };

    window-management = {
      lazy = true;
      data = [ pkgs.vimPlugins.smart-splits-nvim ];
    };

    zk = {
      lazy = true;
      data = [ pkgs.vimPlugins.zk-nvim ];
      runtimePkgs = [ pkgs.zk ];
    };

    copilot = {
      enable = false;
      lazy = true;
      data = [ neovimPlugins."copilot.lua" ];
    };

    fzf-lua = {
      enable = false;
      lazy = true;
      data = [ neovimPlugins.fzf-lua ];
    };

    minuet = {
      enable = false;
      lazy = true;
      data = [ neovimPlugins."minuet-ai.nvim" ];
    };

    multicursor = {
      enable = false;
      lazy = true;
      data = [ pkgs.vimPlugins.multicursors-nvim ];
    };

    nx = {
      enable = false;
      lazy = true;
      data = [ neovimPlugins."nx.nvim" ];
    };

    project = {
      enable = false;
      lazy = true;
      data = [ pkgs.vimPlugins.project-nvim ];
    };

    vectorcode = {
      enable = false;
      lazy = true;
      # `lib.optionals` keeps these unevaluated while the spec is disabled:
      # the vectorcode CLI is platform-restricted in nixpkgs
      # (badPlatforms: aarch64-linux) and cannot be evaluated there.
      data = lib.optionals config.specs.vectorcode.enable [ pkgs.vimPlugins.vectorcode-nvim ];
      runtimePkgs = lib.optionals config.specs.vectorcode.enable [ pkgs.vectorcode ];
    };

    # -----------------------------------------------------------------------
    # Config/CLI-only categories: no plugin to install, but the category and
    # its runtime deps must exist so lua can gate on them.
    # -----------------------------------------------------------------------
    codesnap = {
      data = null;
      runtimePkgs = [ pkgs.codesnap ];
    };

    sops = {
      data = null;
      runtimePkgs = [ pkgs.sops ];
    };

    yaml-schema-crds = {
      data = null;
    };
  };
}
