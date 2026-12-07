# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (`nixos-help`).

{ pkgs, ... }:

{
  imports = [
    # Categorized system modules
    ./units-nix
  ];
}