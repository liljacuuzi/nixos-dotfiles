{ pkgs, ... }:
let
  matugen-nvim = pkgs.vimUtils.buildVimPlugin {
    pname = "matugen-nvim";
    version = "2026-11-02";
    src = pkgs.fetchFromGitHub {
      owner = "Senal-D-A-Gunaratna";
      repo = "matugen.nvim";
      rev = "8e42f63f9da5013f824a3bef106d4863b844377f";
      hash = "sha256-GcxtY4IFgr5W1/ICquM6gnNQVB6yOQOmicsknwms3/c=";
    };
  };

  better-indent-support-for-php-with-html = pkgs.vimUtils.buildVimPlugin {
    pname = "better-indent-support-for-php-with-html";
    version = "2013-05-18";
    src = pkgs.fetchFromGitHub {
      owner = "captbaritone";
      repo = "better-indent-support-for-php-with-html";
      rev = "e907f07b53dd6d6b7b2f6956cd18202ef3f26c24";
      hash = "sha256-aBSIDnypjP9g/l67N5QNrAy62hRJPkJCA5B46qAB3yc=";
    };
  };

  # Wrap Neovim with declarative Nix-managed plugins while leaving ~/.config/nvim
  # untouched (symlinked via mkOutOfStoreSymlink in home.nix for instant Lua edits).
  neovimWrapped = pkgs.wrapNeovim pkgs.neovim-unwrapped {
    configure = {
      packages.myPlugins.start = with pkgs.vimPlugins; [
        plenary-nvim
        nvim-web-devicons
        nvim-cmp
        cmp-nvim-lsp
        cmp-path
        cmp-buffer
        telescope-nvim
        harpoon2
        matugen-nvim
        tokyonight-nvim
        lualine-nvim
        nvim-highlight-colors
        vim-fugitive
        undotree
        vim-oscyank
        better-indent-support-for-php-with-html

        # HTML / web editing & formatting (non-overlapping)
        nvim-ts-autotag
        nvim-autopairs
        conform-nvim
        nvim-treesitter-parsers.html
        nvim-treesitter-parsers.css
        nvim-treesitter-parsers.markdown
      ];
    };
  };
in
{
  home.packages = with pkgs; [
    neovimWrapped

    # Tools required for Telescope
    ripgrep
    fd
    fzf

    # Language Servers & Formatters
    lua-language-server
    nil # nix language server
    nixpkgs-fmt # nix formatter
    vscode-langservers-extracted # html, css, json LSPs
    emmet-language-server
    prettierd # daemonized Prettier for HTML/CSS/JS/Markdown/YAML

    # Runtimes (JS/TS tooling & Jekyll --livereload preview)
    nodejs
    ruby
  ];
}
