# tree-sitter pinned to v0.26.3.
#
# nvim-treesitter (main branch) installs and compiles parsers at runtime using
# the tree-sitter CLI, so the CLI version matters. This pins it ahead of
# nixpkgs until they update.
{ pkgs }:
let
  src = pkgs.fetchFromGitHub {
    owner = "tree-sitter";
    repo = "tree-sitter";
    tag = "v0.26.3";
    hash = "sha256-G1C5IhRIVcWUwEI45ELxCKfbZnsJoqan7foSzPP3mMg="; # Replace with actual hash after first build attempt
    fetchSubmodules = true;
  };

  version = "0.26.3";
in
pkgs.tree-sitter.overrideAttrs (oldAttrs: {
  inherit version;

  inherit src;

  cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
    inherit src;
    name = "tree-sitter-${version}-vendor";
    hash = "sha256-kHYLaiCHyKG+DL+T2s8yumNHFfndrB5aWs7ept0X4CM=";
  };

  buildInputs = [
    pkgs.libclang
  ]
  ++ (oldAttrs.buildInputs or [ ]);

  nativeBuildInputs = [
    pkgs.rustPlatform.bindgenHook
  ]
  ++ (oldAttrs.nativeBuildInputs or [ ]);

  patches = [ ];
})
