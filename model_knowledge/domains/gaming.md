# Gaming (Steam Millennium, Flatpak, Lutris, Gamescope)

> **Master Router & Filing Rules:** [../model-setup.md](../model-setup.md)
> **Owns:** `modules/features/gaming.nix`
> **Scope:** Declarative Steam ricing via `pkgs.steamWithMillennium` + `Material-Theme` with live Matugen CSS reload, GameMode, Gamescope, Flatpak (`org.vinegarhq.Sober`), Lutris, and Wine.

---

## Quick Reference & Gotchas

- **Steam Millennium (`v3.6.3`) & `Material-Theme`:** Enabled via `programs.steam.package = pkgs.steamWithMillennium;` in `modules/features/gaming.nix` (no extra flake needed). Millennium `>=3.0.0` loads themes from `~/.local/share/Steam/millennium/themes/` (not legacy `steamui/skins/`). Keep `rm -f $out/css/main/colors/matugen.css` in `modules/features/gaming.nix`'s `material-theme-steam` derivation + `recursive = true` on `xdg.dataFile` so Matugen can write `matugen.css` as a normal file without hitting read-only `/nix/store` symlinks, and leave `~/.config/millennium/config.json` unmanaged so Steam UI theme/plugin toggles persist.

---

## User Prompts & Approved Requirements

22. **Declarative Steam Ricing with Millennium & Matugen (`Material-Theme`) ([`11ecd72d`](conversation://11ecd72d-0ec2-48da-b36d-c3f1cdcbf0ff), 2026-11-30):**
    - _Prompts:_
      - _"/plan is there any consistent or popular way to rice steam? i just want a couple of options"_ → _"go ahead with milennium + matugen"_ → _"make sure to use `model_knowledge/model-setup.md` while doing this, otherwise continue"_ → _"[Approved] implementation_plan.md"_ → _"go ahead and document it"_
    - _User decisions:_ Use Nixpkgs's built-in `pkgs.steamWithMillennium` (Millennium `v3.6.3`, no extra flake inputs), declaratively package `kuska1/Material-Theme` (`v1.5.22`) via Home Manager with `matugen.css` left writable for Matugen's live 1.5s hot-reload, and leave `~/.config/millennium/config.json` unmanaged so theme toggles (`Dark`/`OLED`, fonts, toolbar, plugins) remain editable directly inside Steam's UI.

---

## Architecture, Design Philosophy & Files Changed

### Part 22: Declarative Steam Ricing with Millennium & Matugen (`Material-Theme`)

#### Design Philosophy & Decisions

- **First-Party `pkgs.steamWithMillennium` Over External Flakes:** Locked `nixpkgs` already ships `pkgs.millennium` (`v3.6.3`) and `pkgs.steamWithMillennium`, which wraps Steam's FHS sandbox to symlink `libmillennium_bootstrap_x64.so` into `~/.local/share/Steam/steamrt64/libXtst.so.6` and expose `libmillennium_x64.so`. Setting `programs.steam.package = pkgs.steamWithMillennium;` in `units-nix/gaming.nix` avoids adding external flake inputs.
- **Declarative `kuska1/Material-Theme` with Writable `matugen.css`:** `home.nix` builds `material-theme-steam` (`kuska1/Material-Theme` `v1.5.22`, pinned `rev = "0773d675851369f1bae2277749787079f2b9cea8"`), strips the bundled static `css/main/colors/matugen.css`, and installs it via `xdg.dataFile."Steam/millennium/themes/Material-Theme"` with `recursive = true`. This creates real directories under `~/.local/share/Steam/millennium/themes/Material-Theme/` (Millennium `>=3.0.0`'s theme path, replacing legacy `steamui/skins/`) with `/nix/store` symlinks for static assets while leaving `css/main/colors/matugen.css` as a normal writable file owned by `smalldog` (avoiding read-only `/nix/store` conflicts and any loopback-server symlink-escape issues).
- **Zero-Restart Live `themeswitch` Hot-Reload:** `config/matugen/templates/steam-millennium.css` emits all Material 3 `--md-sys-color-*` tokens in `rgb(r, g, b)` format directly to `~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css`. When **Style → Color → Matugen** is selected in Steam's Millennium settings, `Material-Theme`'s `js/main/colors/matugen.js` polls `https://millennium.host/v1/themes/Material-Theme/css/main/colors/matugen.css` every 1.5s (`cache: 'no-store'`), updating Steam live with zero restart.
- **Unmanaged Runtime Millennium Config:** `~/.config/millennium/config.json` is intentionally left writable by Millennium (not managed by Home Manager) so appearance toggles (`Dark`/`OLED`, fonts, bottom bar, privacy) and optional plugins (e.g. ProtonDB, SteamGridDB) can be changed directly in Steam without rebuilds.

#### Files Changed

- **`units-nix/gaming.nix`:** Set `programs.steam.package = pkgs.steamWithMillennium;`.
- **`home.nix`:** Added `material-theme-steam` derivation (`kuska1/Material-Theme` `v1.5.22`, stripping `css/main/colors/matugen.css`) and `xdg.dataFile."Steam/millennium/themes/Material-Theme"` (`recursive = true`).
- **`config/matugen/templates/steam-millennium.css`:** Matugen 4.2.0 template emitting `--md-sys-color-*` `rgb(...)` tokens for `Material-Theme`.
- **`config/matugen/config.toml`:** Added `[templates.steam_millennium]` outputting to `~/.local/share/Steam/millennium/themes/Material-Theme/css/main/colors/matugen.css`.
- **`scripts/theme-switch.sh`:** Added `==> Updating Steam (Millennium)...` status step (no restart needed).
