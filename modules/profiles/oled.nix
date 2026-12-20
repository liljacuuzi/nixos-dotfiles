# OLED panel profile: pure-black dark theming on both sides plus a short
# greeter idle timeout so the panel blanks quickly when the login screen is
# abandoned.
{
  flake.modules.nixos.profile-oled = { ... }:
    {
      my.theming.pureBlackDark = true;

      services.displayManager.noctalia-greeter.settings.idle.timeout = 60;
    };

  flake.modules.homeManager.profile-oled = { ... }:
    {
      programs.noctalia.settings.idle.behavior = {
        lock = {
          action = "lock";
          enabled = true;
          timeout = 240.0;
        };
        screen-off = {
          action = "screen_off";
          enabled = true;
          timeout = 300.0;
        };
      };
    };
}
