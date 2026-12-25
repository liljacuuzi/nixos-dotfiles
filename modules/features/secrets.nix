# Declarative secrets management via sops-nix backed by a single personal
# age master key stored offline at /var/lib/sops-nix/key.txt.
# Owning feature modules (shell, networking, ai, ...) declare their own
# `sops.secrets.*` entries via inverted registration.
{ inputs, ... }:
{
  flake.modules.nixos.secrets = { pkgs, ... }:
    let
      secrets-init = pkgs.writeShellApplication {
        name = "secrets-init";
        runtimeInputs = with pkgs; [
          sops
          age
          jq
          git
          coreutils
          gnugrep
          gnused
        ];
        text = builtins.readFile ../../scripts/secrets-init.sh;
      };
    in
    {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      sops = {
        defaultSopsFile = ../../secrets/common.yaml;
        age = {
          keyFile = "/var/lib/sops-nix/key.txt";
          sshKeyPaths = [ ];
          generateKey = false;
        };
      };

      environment.systemPackages = with pkgs; [
        sops
        age
        ssh-to-age
        secrets-init
      ];
    };

  flake.modules.homeManager.secrets = { config, ... }:
    {
      home.sessionVariables = {
        SOPS_AGE_KEY_FILE = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
      };

      programs.zsh.shellAliases = {
        secrets-edit-common = "sops ${config.my.user.dotfilesDir}/secrets/common.yaml";
        secrets-edit-host = "sops ${config.my.user.dotfilesDir}/secrets/${config.my.host.name}.yaml";
      };
    };
}
