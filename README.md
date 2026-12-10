nvim-flake (nix-wrapper-modules Neovim)
=======================================

A flake that builds a configured Neovim package using the
[nix-wrapper-modules](https://github.com/nix-community/nix-wrapper-modules)
neovim wrapper module. It exports:

- `packages.<system>.nvim` — the configured Neovim package (with a `vim` alias)
- `packages.<system>.nvim-unwrapped` — the same Neovim, plugins and CLI
  dependencies, but loading the live `~/.config/nvim` instead of the store copy
  (binary: `unwrap-nvim`) — for iterating on the config without a rebuild
- `packages.<system>.default`
- `devShells.default`
- `homeModules.default` / `nixosModules.default` — install modules (see below)
- `overlays.default`

Configuration lives in two places:

- **Nix** — `nix/module.nix`: the wrapper module. Each "category" is a
  top-level `specs.<name>` entry with its plugins (`data`),
  its CLI dependencies (`runtimePkgs`), and its enable state (`enable = false;`
  on the ones that are disabled, `true` by default).
- **Lua** — `lua/`: plugin configuration and lazy loading (lze). Plugin specs
  gate on categories with `for_cat = "<name>"`, handled by
  `lua/utils/lzeCats.lua`, and read values via `require("utils.nix")`.

The wrapped package provisions this repository as the Neovim configuration
directory, so `init.lua`/`lua/` in the store run as-is.

Custom plugin inputs
--------------------
Plugin flake inputs named `plugins-<name>` are automatically built as plugins
(via `nvim-lib.mkPlugin`) and available as `config.nvim-lib.neovimPlugins.<name>`
in `nix/module.nix`:

```nix {flake.nix}
inputs."plugins-mcphub.nvim" = {
  url = "github:bahaaza/mcphub.nvim";
  flake = false;
};
```

Consuming this flake
--------------------

In your system or home-manager configuration:

```nix
# add to your top-level `inputs = { ... }`
nvim-flake.url = "github:meegan1/nvim-flake"; # or your fork / path
nvim-flake.inputs.nixpkgs.follows = "nixpkgs";
```

Then either import the install module and enable it with the `nvim.*` options
(the same namespace as the old nixCats module — this is intentional; note that
`wrappers.nvim.*`, as shown in the upstream docs, is *not* used by this flake):

```nix
# home-manager
imports = [ inputs.nvim-flake.homeModules.default ];
nvim.enable = true;
```

```nix
# nixos / nix-darwin
imports = [ inputs.nvim-flake.nixosModules.default ];
nvim.enable = true;
```

...or install the package directly:

```nix
home.packages = [ inputs.nvim-flake.packages.${pkgs.system}.nvim ];
```

Supported systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`.
(`x86_64-darwin` is still declared, but current nixpkgs-unstable no longer
provides packages for it.)
