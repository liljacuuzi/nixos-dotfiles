{
  flake.modules.homeManager.suckless = { config, pkgs, ... }:
    {
      home.packages = with pkgs; [
        (st.overrideAttrs (old: {
          src = ../../config/st;                 # your local tree

          buildInputs = old.buildInputs ++ [ harfbuzz imlib2 ];
          preBuild = "make clean";

          # Optional but often useful: force a clean config.def.h from your tree
          # postPatch = (old.postPatch or "") + ''
          #   cp ${../../config/st}/config.h config.def.h
          # '';
        }))
      ];

      # Symlink ~/.config/{st,alacritty} to the repo trees for instant edits
      xdg.configFile = {
        st.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/st";
        alacritty.source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixos-dotfiles/config/alacritty";
      };
    };

  perSystem = { pkgs, ... }: {
    devShells.suckless = pkgs.mkShell {
      packages = with pkgs; [
        pkg-config
        libX11
        libXft
        libXinerama
        fontconfig
        freetype
        harfbuzz
        imlib2
        libXrender
        gcc
        gnumake
      ];
    };
  };
}