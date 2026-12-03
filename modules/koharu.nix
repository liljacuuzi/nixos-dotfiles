{ pkgs, lib, ... }:

let
  pname = "koharu";
  version = "0.99.0";

  src = pkgs.fetchurl {
    url = "https://github.com/koharu-rs/koharu/releases/download/${version}/koharu_${version}_amd64.AppImage";
    hash = "sha256-taf3c+4otAfEgHgpWX9dq9WSaxvqOMfQ8XWvJDxyuhk=";
  };

  appimageContents = pkgs.appimageTools.extract {
    inherit pname version src;
  };

  koharu = pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs = pkgs: with pkgs; [
      gtk4
      graphene
      gdk-pixbuf
      cairo
      pango
      glib
      fontconfig
      nss
      nspr
      atk
      at-spi2-atk
      at-spi2-core
      dbus
      cups
      alsa-lib
      libxkbcommon
      libdrm
      mesa
      vulkan-loader
      systemdLibs
    ];

    extraInstallCommands = ''
      install -m 444 -D "${appimageContents}/usr/share/applications/koharu.desktop" \
        "$out/share/applications/koharu.desktop"
      cp -r "${appimageContents}/usr/share/icons" "$out/share/"
    '';

    meta = with lib; {
      description = "ML-powered local-first manga translation suite";
      homepage = "https://github.com/koharu-rs/koharu";
      changelog = "https://github.com/koharu-rs/koharu/releases/tag/${version}";
      license = licenses.asl20;
      mainProgram = pname;
      platforms = [ "x86_64-linux" ];
    };
  };
in
{
  home.packages = [ koharu ];
}
