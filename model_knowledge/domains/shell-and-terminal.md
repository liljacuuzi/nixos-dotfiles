# Shell (`zsh`), Terminals (`foot` + `st-flexipatch`), Neovim & CLI Tooling

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/{shell,suckless}.nix`, `config/{foot,st,nvim,bat}`
> **Scope:** Unified Material You terminal theming (`foot` on Wayland + `st-flexipatch` on X11 fallback), Zsh (`autosuggestion`, `syntaxHighlighting`, Powerline `PROMPT`/`RPROMPT`), `st-flexipatch` (Sixel, alpha, Xresources reload, OSC 9/777 desktop notifications + chime), and declarative Neovim (`pkgs.wrapNeovim`, per-entry symlinks) + Jekyll preview.

---

## Quick Reference & Gotchas

- **Terminals (`foot` on Wayland + `st-flexipatch` on X11) & ANSI Parity:** Keep `config/st/` as `st-flexipatch` (do not run `flexipatch-finalizer`, and never commit compiled `st`/`*.o` — ignored in `.gitignore`). Use `nix develop .#suckless` for manual builds; `st` has `ALPHA_PATCH=1` (`alpha = 0.75`), `XRESOURCES_RELOAD_PATCH=1`, `SIXEL_PATCH=1` (`imlib2`), `JetBrainsMono Nerd Font:pixelsize=26`, `chscale=1.0`, `borderpx=6`, and `WM_CLASS = "st", "St"`. Wayland `foot` (`config/foot/foot.ini`, `JetBrainsMono Nerd Font:size=12`, `alpha=0.75`) includes `~/.cache/matugen/foot-noctalia.ini` rendered by our custom `config/noctalia/templates/foot-noctalia.ini` (built-in `"foot"` template removed) for byte-for-byte ANSI/cursor parity with `st` (`colors.Xresources`) in both dark and light modes. `alacritty` has been retired.
- **Zsh Login Shell & Home Manager Conventions:** `smalldog` uses `pkgs.zsh` (`programs.zsh.enable = true` in `modules/features/shell.nix`; `programs.bash` is intentionally absent). Use `programs.zsh.initContent` (not deprecated `initExtra`), register prompt hooks via `add-zsh-hook` (never overwrite global `preexec`/`precmd`), quote flake refs containing `#` in aliases, and keep prompt/plugin colors on ANSI slots so `themeswitch` live-reloads open terminals. Note: `nix develop .#suckless` still spawns Bash unless invoked with `-c zsh`.
- **Terminal (`st`) & `agy` CLI Notifications:** `agy` CLI (`"notifications": true` in `~/.gemini/antigravity-cli/settings.json`) emits OSC 9 (`\a\x1b]9;<msg>\a`) plus ConEmu `9;4;...` progress sequences. `config/st/st.c` handles OSC 9 (ignoring `9;1..9` subcommands) and OSC 777 via `notify-send -a st`, matched by Dunst's `[terminal]` rule (`timeout = 6`, `script = /run/current-system/sw/bin/dunst-terminal-chime` playing `complete.oga` via `mpv --volume=160` since `pw-play` clamps at `1.0`). Remember that rebuilding `st` via `nrs` only applies to **newly spawned `st` windows**—already-open terminals keep running their old binary until reopened.
- **Declarative Neovim (`modules/features/shell.nix`) & Jekyll Preview:** All Neovim plugins live in `modules/features/shell.nix` via `pkgs.wrapNeovim pkgs.neovim-unwrapped` (use kebab-case `neovim-unwrapped`, not `neovimUnwrapped`; plugins load into `pack/myNeovimPackages/start/*`), while `config/nvim/` stays live-editable via per-entry `mkOutOfStoreSymlink` (`init.lua`, `plugin`, `lua`, `ftplugin` — keeping `~/.config/nvim/colors/` writable for Noctalia without polluting Git). Keep web/markdown/yaml filetypes in `config/nvim/plugin/lsp.lua`'s `excluded_filetypes` so `conform.nvim` (`prettierd`) doesn't double-format with LSP `BufWritePre`. For `~/liljacuuzi.github.io/`, use `:JekyllPreview` / `:JekyllStop` / `:JekyllStatus` / `:JekyllLogs` (`config/nvim/plugin/jekyll.lua`, backed by `pkgs.ruby` + `bundle exec jekyll serve --livereload`).

---

## User Prompts & Approved Requirements

2. **Shell & Terminal Regular Matugen Migration (`1f5fce4`, [`7df1fd68`](conversation://7df1fd68-1f62-443b-81dd-acd93547e3f2), 2026-11-19):**
   - _Prompts:_
     - _"/plan make a git branch named `shell-matugen` switching all shell and shell-based programs (`st`, `btop`, `neovim`, `yazi`, etc.) from `matugen base16` to regular `matugen` using `InioX/matugen-themes` or public git repos. Keep in mind I use workspace 1 to watch YouTube while you work."_
     - _"use `Senal-D-A-Gunaratna/matugen.nvim`; use Material `surface`/`on_surface` tokens for backgrounds, foregrounds, and grayscale slots (`color0`, `color7`, `color8`, `color15`) paired with `blend = true` custom colors (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`) and `auto_lightness`; include `fzf`, `bat`, and `alacritty`."_

10. **Bash → Zsh Migration (`autosuggestion`, `syntaxHighlighting`, Custom `RPROMPT`) ([`f6254609`](conversation://f6254609-62ae-4f39-8a6e-0aad54c6700e), 2026-11-21):**
    - _Prompts:_
      - _"make sure the scripts and the modules that rely on these `.sh` scripts in `scripts/` won't be affected when you switch me from bash to zsh, alongside my bash shortcuts/aliases in `home.nix`."_
      - _"remove `programs.bash` and switch `home.nix` over to `autosuggestion` + `syntaxHighlighting` without `oh-my-zsh`; use a custom `RPROMPT` showing exit code, background jobs, ≥3s execution timer, Nix shell indicator, and git branch/dirty/staged state."_
      - _"style `PROMPT` and `RPROMPT` in an Agnoster/Powerline segmented arrow style (user/dir pills on the left `PROMPT`, and green clean / yellow dirty git pill, red `✘` error pill, ≥3s timer, jobs, and Nix shell on the right `RPROMPT`)."_
    - _User decisions:_ Drop `programs.bash` from `home.nix` completely, omit `oh-my-zsh`, keep Matugen shell coloring on `st`'s live-updating ANSI palette (no separate Zsh Matugen template), and render both `PROMPT` (right-pointing `` user/dir pills) and `RPROMPT` (left-pointing `` status/timer/git pills) in Powerline style.

26. **Antigravity CLI (`agy`) & `st` Terminal Desktop Notifications + Audible Chime ([`6d4567bd`](conversation://6d4567bd-9d67-4384-a7df-4d96f314758a), 2026-12-01):**
    - _Prompts:_
      - _"can you make sure that agy cli displays notifications when it is done with its generation or is asking me for permission. use `model_knowledge/model-setup.md` if needed"_
      - _"does it also send a sound notification that its occured."_ → _"it should play for all st/AGY notifications with a subtle chime like you described"_ → _"can you increase the sound of the notifcation, im not currently able to hear it if something else is playing ni the background"_ → _"make it even louder and do a crispier chime like complete.oga"_ → _"please go log it into model-setup.md following its strict rules"_
    - _User decisions:_ Display Material You Dunst notifications for `agy` CLI turn completion and permission/input prompts via native terminal OSC sequences in `st` (keeping `st-flexipatch` intact), and play a crisp, audible chime (`complete.oga` boosted to 160% over background audio) on every `st`/AGY notification.

30. **Declarative Neovim Plugins (`pkgs.wrapNeovim`), Non-Overlapping HTML/Web Tooling & Jekyll Live-Reload Commands ([`a0116d40`](conversation://a0116d40-5b11-4151-b481-d339ee9753ba), 2026-12-03):**
    - _Prompts:_
      - _"/plan can you figure out my nvim situation and how I would add plugins to nvim and what my package manger for plugins is. Use `@model_knowledge/model-setup.md` if necessary"_ → _"/plan what are the advantages to my setup and the disadvantages, and how do they compare to established package mangers. Waht would be the best solution my system based on my system is configured to be declaritive/reproducible."_ → _"for nvim_plugin_manager_comparsion.md, go with option 1 and implement that"_
      - _"/plan can you find the best live-preview plugin that autoreloads when i write a change. I want to use this plugin to update my website which im running in `~/liljacuuzi.github.io/`. Suggest me any other good plugins if i want to be updating html code but dont add any yet"_
      - _"for option 1 i want just neovim commands for jekyll, for option 2 i want all of tier 1 + autopairs + code formatting. Dont do one if they are overlapping in functionality, pick the better option of the two that are almost completely overlapping if there are any. Then tell me how to use the new plugins, update my plugins for nvim and then add it into the `@[model_knowledge/model-setup.md]` file using its strict documentation rules"_
    - _User decisions:_ Replace the imperative `config/nvim/lua/manage.lua` Git-cloner (`~/.local/share/nvim/plugins/`) with declarative Nix-managed plugins via `pkgs.wrapNeovim pkgs.neovim-unwrapped` in `modules/neovim.nix` while keeping `config/nvim/` live-editable via `mkOutOfStoreSymlink`; use native Neovim commands (`:JekyllPreview` / `:JekyllStop` / `:JekyllStatus` / `:JekyllLogs`) backed by `bundle exec jekyll serve --livereload` (`pkgs.ruby`) instead of a static-file preview plugin for the Jekyll + Minimal Mistakes site in `~/liljacuuzi.github.io/`; and add non-overlapping HTML/web tooling (`vscode-langservers-extracted`, `emmet-language-server`, `nvim-ts-autotag` + `html`/`css`/`markdown` Tree-sitter parsers, `nvim-autopairs`, and `conform.nvim` + `prettierd`).

---

## Architecture, Design Philosophy & Files Changed

### Part 2: Shell & Terminal Programs — Regular Material You Matugen (`1f5fce4`)

#### Design Philosophy

- **True Material You Surfaces + Semantically Accurate ANSI Hues:** Pure `base16` palettes often produce muddy or unreadable terminal colors (e.g., green diffs looking beige). Mapping `surface`/`on_surface`/`on_surface_variant`/`outline` to background, foreground, and grayscale slots makes `st` blend seamlessly with the desktop, while `[config.custom_colors]` with `blend = true` harmonizes OneDark-inspired chromatic hues (`#e06c75`, `#98c379`, `#e5c07b`, `#61afef`, `#c678dd`, `#56b6c2`) with the active wallpaper without sacrificing semantic legibility.
- **`matugen 4.2.0` `auto_lightness` Convention:** In dark mode, positive `auto_lightness` deepens/darkens colors (`auto_lightness: 15` for normal ANSI `1–6`, `auto_lightness: 5` for bright ANSI `9–14`).
- **Terminal Transparency & `st` OSC Compatibility:** `st` has `ALPHA_PATCH=1` (`alpha=0.90`) and `XRESOURCES_RELOAD_PATCH=1` (`SIGUSR1`), and its OSC handler only accepts codes `0, 1, 2, 4, 8, 10, 11, 12, 52, 104, 110, 111, 112`. Keeping `sequences` single-line and omitting unsupported OSC codes (`13, 17, 19, 708`) eliminates `erresc` stderr noise. `btop` keeps `theme[main_bg]=""` and Neovim keeps `make_transparent()` so `st` transparency shines through.
- **Neovim `lualine` Load Order:** `after/plugin/colors.lua` runs before `after/plugin/one-liners.lua`. Calling `lualine.setup({ options = { theme = "auto" } })` overwrote `matugen.nvim`'s `lualine_*` highlights; re-applying `vim.cmd.colorscheme("matugen")` silently after `lualine.setup(...)` restores `matugen.nvim` highlights without triggering a startup reload notification.

#### Files Changed

- **`config/matugen/config.toml`:** Removed the `base16` section; added `[config.custom_colors]` (`red`, `green`, `yellow`, `blue`, `magenta`, `cyan`, all `blend = true`); registered regular Material You templates for `xresources`, `sequences`, `neovim`, `neovim_term`, `btop`, `yazi`, `fzf`, `bat`, `alacritty`, and `qylock` (replacing `lock`).
- **`config/matugen/templates/sequences` & `config/matugen/templates/colors.Xresources`:** Adapted from `InioX/matugen-themes` `terminal-sequences` using Material You grayscale tokens + blended `custom_colors` (`auto_lightness: 15` / `5`), single-line ESC sequences compatible with `st`.
- **`config/matugen/templates/btop.theme`:** Adapted from `InioX/matugen-themes` using regular Material You tokens with `theme[main_bg]=""`.
- **`config/matugen/templates/yazi-theme.toml`:** Adapted from `InioX/matugen-themes` to Yazi `26.8.15` schema (`**/` MIME globs, `[app]`, `[indicator]`, `[confirm]`, `[spot]`, `[icon]`) with all hardcoded Catppuccin hexes replaced by Matugen tokens.
- **`config/matugen/templates/fzf-colors.sh`:** Exports `FZF_DEFAULT_OPTS` using Material You tokens.
- **`config/matugen/templates/matugen-bat.tmTheme` & `config/bat/config`:** Material You + blended `custom_colors` TextMate theme for `bat` (`--theme="Matugen"`).
- **`config/matugen/templates/alacritty-colors.toml` & `config/alacritty/alacritty.toml`:** Imports `~/.cache/matugen/alacritty-colors.toml` instead of static TokyoNight colors.
- **Neovim (`config/nvim/lua/plugin-list.lua`, `config/nvim/after/plugin/colors.lua`, `config/nvim/after/plugin/one-liners.lua`, `config/matugen/templates/nvim-colors.json`, `config/matugen/templates/colors-nvim-term.lua`):** Replaced custom Base16 colorscheme (deleted `config/nvim/colors/matugen.lua` and `config/matugen/templates/colors-nvim.lua`) with `Senal-D-A-Gunaratna/matugen.nvim`, preserving `make_transparent()`, adding `apply_terminal_colors()` for `:Flterm`, and keeping `lualine` highlights intact.
- **`home.nix`:** Updated shell init (`programs.zsh.initContent` in Part 10: dynamic ANSI prompt colors, sources `~/.cache/matugen/sequences` + `fzf-colors.sh`, exports `BAT_THEME="Matugen"`), and symlinked `bat/config` and `bat/themes/Matugen.tmTheme` → `~/.cache/matugen/bat.tmTheme`.
- **`scripts/theme-switch.sh`:** Added live `SIGUSR2` reload for `btop`/`.btop-wrapped`, `bat cache --build`, and `SIGUSR1` reload for `nvim`/`.nvim-wrapped`.

---

### Part 10: Bash → Zsh Migration (`autosuggestion`, `syntaxHighlighting`, Custom `RPROMPT`)

#### Design Philosophy & Decisions

- **System-Wide Zsh + Script Isolation:** `configuration.nix` sets `programs.zsh.enable = true;` and `users.users.smalldog.shell = pkgs.zsh;`, while NixOS keeps `bash` (`/bin/sh`, `/run/current-system/sw/bin/bash`) for scripts. All `scripts/*.sh` (`#!/usr/bin/env bash`), `scripts/notify.nix`, and `configuration.nix` `writeShellApplication`/`writeShellScriptBin` helpers run non-interactive Bash and never read `~/.bashrc`, so removing `programs.bash` from `home.nix` has zero side effects. `st` (`config/st/config.h`) automatically launches Zsh via `$SHELL` / `/etc/passwd`.
- **Matugen ANSI Palette Integration (No Extra Template):** `PROMPT`, `RPROMPT`, `LS_COLORS`, `zstyle ':completion:*' list-colors`, `zsh-autosuggestions` (`fg=8` → `outline`), and `zsh-syntax-highlighting` all use standard terminal ANSI color slots (`0–15`). Because `st` swaps its ANSI palette live via `sequences` + `SIGUSR1`, running `themeswitch` updates even already-open Zsh prompts and highlights immediately.
- **Clean Home Manager Zsh (`initContent`, Powerline `PROMPT` + `RPROMPT`, No Oh My Zsh):** Uses `programs.zsh.initContent` (not deprecated `initExtra`), quotes `"$HOME/nixos-dotfiles#nixos-laptop"` in `nrs`/`nrsu` so `#` cannot trigger Zsh globbing under `EXTENDED_GLOB`, and registers `_prompt_preexec`/`_prompt_precmd` via `add-zsh-hook` (avoiding collisions with plugin/`/etc/zshrc` hooks). `PROMPT` renders Powerline right-pointing arrow pills (`` / `U+E0B0`, green user → blue `%~` dir, red user when root), while `_prompt_precmd` captures `$?` on line 1, checks `${#jobstates}` (`zsh/parameter`), resets `cmd_secs` on empty Enters, and builds seamless left-pointing Powerline `RPROMPT` segments (`` / `U+E0B2`, dark `%F{black}` text on ANSI pill backgrounds) for exit code (`red`, `✘ <n>`), background jobs (`magenta`), ≥3s timer (`cyan`), `IN_NIX_SHELL` (`blue`), and git (`green` when clean, `yellow` with `+`/`*` when staged/dirty/untracked, `` / `U+E0A0`).

#### Files Changed

- **`configuration.nix`:** Added `programs.zsh.enable = true;` and `users.users.smalldog.shell = pkgs.zsh;`.
- **`home.nix`:** Removed `programs.bash`; configured `programs.zsh` (`enableCompletion`, `autosuggestion`, `syntaxHighlighting`, all `shellAliases`, Matugen `sequences`/`fzf-colors.sh`/`BAT_THEME`/`LS_COLORS`, Powerline `PROMPT`, and Powerline-segmented `RPROMPT`).

---

### Part 26: Antigravity CLI (`agy`) & `st` Terminal Desktop Notifications + Audible Chime

#### Design Philosophy & Decisions

- **Why `st` OSC 9 / OSC 777 Support (Instead of `agy` Hooks):** `~/.gemini/antigravity-cli/settings.json` already enables `"notifications": true`, which makes `agy` emit standard **OSC 9** desktop notification sequences (`\a\x1b]9;<message>\a`) specifically when a turn finishes or when the UI awaits user permission/input. (`hooks.json`'s `PreToolUse` cannot distinguish auto-approved tools from permission prompts.) Because `st` (`st-flexipatch`) had no `case 9:` (or `case 777:`) handler in `strhandle()`, those sequences were silently dropped. Adding native OSC 9 and OSC 777 support directly to `config/st/st.c` (without finalizing `st-flexipatch`) fixes `agy` notifications accurately and works universally for any CLI tool emitting OSC 9/777.
- **Safe Non-Blocking Dispatch & ConEmu Progress Filtering:**
  - `tnotify()` in `config/st/st.c` uses `fork()` + `execvp("notify-send", ...)` with `--` before the summary/body (zero shell injection risk, non-blocking, and automatically reaped by `st`'s existing `waitpid(-1, ..., WNOHANG)` in `sigchld()`).
  - `st.c` caches the active OSC 0/2 window title in `curtitle` (defaulting to `"Terminal"`) so OSC 9 cards display the app/window title as the bold header with the `utilities-terminal` icon (`-a st -i utilities-terminal`).
  - `case 9:` explicitly ignores ConEmu OSC 9 subcommands (such as `agy`'s `9;4;...` progress bar updates) while rejoining any semicolons inside real notification text.
- **Crisp Audible Chime Over Background Audio (`dunst-terminal-chime`):**
  - Dunst's `[terminal]` rule (`appname = st`, `timeout = 6`) invokes `/run/current-system/sw/bin/dunst-terminal-chime` (`units-nix/desktop.nix`), which plays `sound-theme-freedesktop`'s `complete.oga` via `mpv --no-config --no-video --really-quiet --volume=160` in the background.
  - Using `mpv` instead of `pw-play` is intentional: `pw-play` clamps `--volume` at `1.0`, making system sounds inaudible when YouTube/music is playing, whereas `mpv --volume=160` applies real >100% software gain while still respecting system mute/volume.

#### Files Changed

- **`config/st/st.c`:** Added `curtitle` caching on OSC 0/2, `tnotify()` (`fork()` + `execvp("notify-send", ...)`), `case 9:` (OSC 9 notifications with ConEmu `9;1..9` subcommand filtering), and `case 777:` (`OSC 777;notify;title;body`).
- **`units-nix/desktop.nix`:** Added `dunst-terminal-chime` (`pkgs.writeShellApplication` playing `complete.oga` via `mpv --volume=160`) to `environment.systemPackages`.
- **`config/matugen/templates/dunstrc` & `config/dunst/dunstrc`:** Added `[terminal]` rule (`appname = st`, `timeout = 6`, `script = /run/current-system/sw/bin/dunst-terminal-chime`).

---

### Part 30: Declarative Neovim Plugins (`pkgs.wrapNeovim`), HTML/Web Tooling & Jekyll Live-Reload Commands

#### Design Philosophy & Decisions

- **Declarative Plugins + Live-Editable Lua (`pkgs.wrapNeovim` + `mkOutOfStoreSymlink`):**
  - Replaced the unpinned imperative Git-cloning manager (`config/nvim/lua/manage.lua` + `lua/plugin-list.lua` cloning into `~/.local/share/nvim/plugins/`) with `pkgs.wrapNeovim pkgs.neovim-unwrapped` in `modules/neovim.nix`, removing the duplicate unwrapped `neovim` from `configuration.nix`.
  - Unlike NixOS `programs.neovim` (with `customRC`/`initLua`) or `nixvim`, `pkgs.wrapNeovim` without `customRC` only injects `/nix/store` plugins into Neovim's `packpath` (`pack/myNeovimPackages/start/*`) while leaving `~/.config/nvim` untouched (`mkOutOfStoreSymlink` in `home.nix`). Lua edits still apply immediately without `nrs`, while plugin additions/removals/rollbacks are 100% declarative and atomic via `flake.lock` + NixOS generations with zero orphan directories.
  - All Nixpkgs-packaged plugins come directly from `pkgs.vimPlugins`; only the 2 non-Nixpkgs plugins (`Senal-D-A-Gunaratna/matugen.nvim`, `captbaritone/better-indent-support-for-php-with-html`) are pinned via `pkgs.vimUtils.buildVimPlugin` + `pkgs.fetchFromGitHub`.
- **Jekyll Live-Reload Commands Over Static Preview Plugins (`config/nvim/plugin/jekyll.lua`):**
  - `~/liljacuuzi.github.io/` is a Jekyll + Minimal Mistakes (`mmistakes/minimal-mistakes@4.28.1`) site using YAML front matter and Liquid tags (`{% include ... %}`), which static Neovim previewers like `live-preview.nvim` cannot render.
  - Adding `pkgs.ruby` (matching `vendor/bundle/ruby/3.4.0`) to `modules/neovim.nix` and native user commands (`:JekyllPreview [port]`, `:JekyllStop`, `:JekyllStatus`, `:JekyllLogs`) in `config/nvim/plugin/jekyll.lua` runs `bundle exec jekyll serve --livereload` in a background Neovim job, opens Firefox when ready, auto-reloads on `:w`, and cleans up on `VimLeavePre`.
- **Zero-Overlap HTML/Web Tooling:**
  - `vscode-langservers-extracted` (`html`, `cssls`, `jsonls`) + `emmet-language-server` (chosen over `emmet-vim` to integrate directly with `nvim-cmp` via native `vim.lsp.config`).
  - `nvim-ts-autotag` + Nixpkgs Tree-sitter grammars (`html`, `css`, `markdown`) for HTML tag auto-close/rename, paired with `nvim-autopairs` (chosen over `mini.pairs` for official `nvim-cmp` `confirm_done` integration) for quotes/brackets.
  - `conform.nvim` + `prettierd` (chosen over plain `prettier` for daemonized speed) owns formatting on save and `<F3>` for web/markdown/yaml filetypes; those filetypes are excluded from `plugin/lsp.lua`'s `BufWritePre` hook (and `html` sets `provideFormatter = false`) to prevent double-formatting.

#### Files Changed

- **`modules/neovim.nix`:** Replaced plain `neovim` with `pkgs.wrapNeovim pkgs.neovim-unwrapped` (19 plugins + `html`/`css`/`markdown` Tree-sitter grammars, including `buildVimPlugin` pins for `matugen-nvim` and `better-indent-support-for-php-with-html`), and added `vscode-langservers-extracted`, `emmet-language-server`, `prettierd`, and `ruby`.
- **`configuration.nix`:** Removed duplicate unwrapped `neovim` from `environment.systemPackages` (keeping `vim` as root fallback and `EDITOR`/`VISUAL = "nvim"`).
- **`config/nvim/init.lua`:** Removed `require("manage").setup()`. Deleted `config/nvim/lua/manage.lua`, `config/nvim/lua/plugin-list.lua`, and `~/.local/share/nvim/plugins/`.
- **`config/nvim/plugin/lsp.lua`:** Added `html` and `emmet_language_server` configs and excluded web/markdown/yaml filetypes from `BufWritePre` LSP auto-formatting.
- **`config/nvim/after/plugin/web.lua`:** Configured `nvim-ts-autotag`, `nvim-autopairs` (wired into `nvim-cmp`), and `conform.nvim` (`prettierd` + `<F3>` fallback).
- **`config/nvim/plugin/jekyll.lua` & `config/nvim/plugin/jekyll_taint_shim.rb`:** Added `:JekyllPreview`, `:JekyllStop`, `:JekyllStatus`, and `:JekyllLogs` commands (launching `firefox` on ready and injecting a Ruby 3.2+ `Object#tainted?` + `Pathutil` kwargs shim via `RUBYOPT` for GitHub Pages' `jekyll 3.9.0` / `liquid 4.0.3` / `pathutil 0.16.2` on Ruby 3.4).
