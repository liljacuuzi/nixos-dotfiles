{ inputs, ... }:
{
  flake.modules.nixos.session = { config, lib, pkgs, ... }:

let
  user = config.my.user.name;
  dotfiles = config.my.user.dotfilesDir;
  primaryOut = config.my.display.primary;

  noctaliaGreeterRaw = inputs.noctalia-greeter.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Wrap noctalia-greeter so X11 xsessions (oxwm, awesome) boot through NixOS's
  # xsession-wrapper (xrdb, systemd user env import, sessionCommands: xhost + xrandr,
  # nixos-fake-graphical-session.target) with XLibre DPI/key-repeat flags passed
  # explicitly after `--` (startx ignores /etc/X11/xinit/xserverrc whenever server
  # args like `-seat` are supplied). Keep noctalia-greeter-apply-appearance as a
  # root-owned regular file in /nix/store AND rewrite the Polkit .policy exec.path
  # to match $out so passwordless Polkit sync matches cleanly.
  noctaliaGreeterWrapped = pkgs.symlinkJoin {
    name = "noctalia-greeter-wrapped";
    paths = [ noctaliaGreeterRaw ];
    postBuild = ''
      rm -f $out/bin/noctalia-greeter-xsession
      cat > $out/bin/noctalia-greeter-xsession <<'EOF'
#!${pkgs.runtimeShell}
set -eu

if [ "$#" -lt 1 ]; then
  echo "usage: noctalia-greeter-xsession <session-command> [args...]" >&2
  exit 1
fi

if ! command -v startx >/dev/null 2>&1; then
  echo "error: startx not found; install xinit to use xsessions entries" >&2
  exit 1
fi

client="$1"
shift
resolved_client="$(command -v -- "''${client}" 2>/dev/null || true)"
if [ -n "''${resolved_client}" ]; then
  client="''${resolved_client}"
fi

seat="''${XDG_SEAT:-seat0}"
wrapper="${config.services.displayManager.sessionData.wrapper}"
xserver_flags="-dpi ${toString config.services.xserver.dpi} -ardelay ${toString config.services.xserver.autoRepeatDelay} -arinterval ${toString config.services.xserver.autoRepeatInterval} -nolisten tcp -verbose 3"

if [ -n "''${XDG_VTNR:-}" ]; then
  # shellcheck disable=SC2086
  exec startx "''${wrapper}" "''${client}" "$@" -- $xserver_flags -seat "''${seat}" -keeptty "vt''${XDG_VTNR}"
fi
# shellcheck disable=SC2086
exec startx "''${wrapper}" "''${client}" "$@" -- $xserver_flags -seat "''${seat}" -keeptty
EOF
      chmod 0755 $out/bin/noctalia-greeter-xsession

      if [ -L $out/bin/noctalia-greeter-apply-appearance ]; then
        cp --remove-destination "$(readlink -f "$out/bin/noctalia-greeter-apply-appearance")" $out/bin/noctalia-greeter-apply-appearance
        chmod 0755 $out/bin/noctalia-greeter-apply-appearance
      fi

      policy="$out/share/polkit-1/actions/org.noctalia.greeter.apply-appearance.policy"
      if [ -L "$policy" ]; then
        cp --remove-destination "$(readlink -f "$policy")" "$policy"
        chmod 0644 "$policy"
        substituteInPlace "$policy" \
          --replace-fail "${noctaliaGreeterRaw}/bin/noctalia-greeter-apply-appearance" \
                         "$out/bin/noctalia-greeter-apply-appearance"
      fi
    '';
  };

  # Fallback wallpaper for SilentSDDM (matches themeswitch default)
  defaultSddmWallpaper = "${dotfiles}/walls/tokyo-text.png";

  # Dynamic Matugen SilentSDDM theme (Material You)
  silentSDDMTheme = pkgs.stdenv.mkDerivation {
    pname = "silent";
    version = "unstable";
    src = inputs.silentSDDM;
    installPhase = ''
      mkdir -p $out/share/sddm/themes/silent
      cp -r * $out/share/sddm/themes/silent/

      # Point active config to /var/cache/matugen-sddm/silent.conf
      ln -sfn /var/cache/matugen-sddm/silent.conf $out/share/sddm/themes/silent/configs/matugen.conf
      sed -i 's|^ConfigFile=.*|ConfigFile=configs/matugen.conf|' $out/share/sddm/themes/silent/metadata.desktop

      # Point active background to /var/cache/matugen-sddm/wallpaper.png
      ln -sfn /var/cache/matugen-sddm/wallpaper.png $out/share/sddm/themes/silent/backgrounds/matugen.png
    '';
  };

  # ---- Dynamic Matugen qylock (material-you-dark) screenlock ---------------
  # Lean package derived from inputs.qylock containing only quickshell-lockscreen
  # and our Matugen-enabled material-you-dark theme (reading ~/.cache/matugen/qylock-colors.json).
  qylockMatugen = pkgs.stdenvNoCC.mkDerivation {
    pname = "qylock-matugen";
    version = "unstable";
    src = inputs.qylock;
    nativeBuildInputs = [ pkgs.makeWrapper ];
    dontBuild = true;
    installPhase = ''
      runHook preInstall

      mkdir -p $out/share/qylock/themes/material-you-dark
      cp -r quickshell-lockscreen/. $out/share/qylock/
      cp -r themes/material-you-dark/. $out/share/qylock/themes/material-you-dark/

      # Install our Matugen-enabled material-you-dark Main.qml
      cp ${../../config/qylock/Main.qml} $out/share/qylock/themes/material-you-dark/Main.qml

      # Patch SddmShim.qml:
      #  1. Add missing suspend() for the Sleep quick-settings tile
      #  2. Include NixOS xsession/wayland-session paths so Session shows OXWM
      #  3. Authenticate against dedicated NixOS PAM service "qylock"
      #  4. Gate powerOff/reboot behind PAM authentication via loginWithAction()
      substituteInPlace $out/share/qylock/shim/SddmShim.qml \
        --replace-fail \
          'for f in /usr/share/wayland-sessions/*.desktop /usr/share/xsessions/*.desktop; do' \
          'for f in /run/current-system/sw/share/xsessions/*.desktop /run/current-system/sw/share/wayland-sessions/*.desktop /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop; do' \
        --replace-fail \
          '        function login(user, password, sessionIndex) {
            pam.user = user;
            pam.pendingPassword = password;
            pam.start();
        }' \
          '        function login(user, password, sessionIndex) {
            loginWithAction(user, password, sessionIndex, "");
        }

        function loginWithAction(user, password, sessionIndex, action) {
            pam.user = user;
            pam.pendingPassword = password;
            pam.pendingAction = action || "";
            pam.start();
        }' \
        --replace-fail \
          'function powerOff() { Quickshell.execDetached(["bash", "-c", "if [ -d /run/systemd/system ]; then systemctl poweroff; else loginctl poweroff; fi"]); }' \
          'function powerOff() { Quickshell.execDetached(["bash", "-c", "if [ -d /run/systemd/system ]; then systemctl poweroff; else loginctl poweroff; fi"]); }
        function suspend() { Quickshell.execDetached(["bash", "-c", "if [ -d /run/systemd/system ]; then systemctl suspend; else loginctl suspend; fi"]); }' \
        --replace-fail \
          '    PamContext {
        id: pam
        property string pendingPassword: ""' \
          '    PamContext {
        id: pam
        config: "qylock"
        property string pendingPassword: ""
        property string pendingAction: ""' \
        --replace-fail \
          '        onCompleted: (result) => {
            if (result === PamResult.Success) {
                shim.sddm.loginSucceeded();
                Quickshell.execDetached(["loginctl", "unlock-session"]);
                // Notify success handlers
            } else {
                shim.sddm.loginFailed();
            }
        }' \
          '        onCompleted: (result) => {
            var action = pam.pendingAction;
            pam.pendingAction = "";
            if (result === PamResult.Success) {
                if (action === "powerOff") {
                    shim.sddm.powerOff();
                } else if (action === "reboot") {
                    shim.sddm.reboot();
                } else {
                    shim.sddm.loginSucceeded();
                    Quickshell.execDetached(["loginctl", "unlock-session"]);
                }
            } else {
                shim.sddm.loginFailed();
            }
        }'

      # Patch lock_shell.qml for X11 (oxwm):
      #  - Use X11BypassWindowManagerHint (override-redirect) when not in QS_TESTING mode
      #    so oxwm cannot tile, cover with its bar, or close the lockscreen
      #  - Position explicitly per monitor geometry and request focus immediately
      substituteInPlace $out/share/qylock/lock_shell.qml \
        --replace-fail \
          '                    width: isTesting ? 1280 : screen.width
                    height: isTesting ? 720 : screen.height
                    visible: shellRoot.sessionLocked
                    visibility: isTesting ? Window.Windowed : Window.FullScreen
                    
                    onClosing: (close) => {
                        close.accepted = shellRoot.authenticated || shellRoot.isTesting;
                    }
                    
                    flags: Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.MaximizeUsingFullscreenGeometryHint' \
          '                    x: isTesting ? 0 : modelData.x
                    y: isTesting ? 0 : modelData.y
                    width: isTesting ? 1280 : modelData.width
                    height: isTesting ? 720 : modelData.height
                    visible: shellRoot.sessionLocked
                    visibility: isTesting ? Window.Windowed : Window.FullScreen

                    onVisibleChanged: if (visible) requestActivate()
                    Component.onCompleted: if (visible) requestActivate()

                    onClosing: (close) => {
                        close.accepted = shellRoot.authenticated || shellRoot.isTesting;
                    }

                    flags: isTesting
                        ? (Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint)
                        : (Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint | Qt.X11BypassWindowManagerHint | Qt.MaximizeUsingFullscreenGeometryHint)'

      # Patch lock.sh to resolve theme from QYLOCK_THEMES_ROOT without touching ~/.config/qylock
      substituteInPlace $out/share/qylock/lock.sh \
        --replace-fail \
          'CONFIG_FILE="$HOME/.config/qylock/theme"
if [ -n "$1" ]; then
    export QS_THEME="$1"
elif [ -f "$CONFIG_FILE" ]; then
    export QS_THEME=$(cat "$CONFIG_FILE")
else
    export QS_THEME="nier-automata"
fi' \
          'if [ -n "$1" ]; then export QS_THEME="$1"; fi' \
        --replace-fail \
          'if [ -d "$DIR/../themes" ] && [ ! -d "$DIR/themes_link" ]; then
    export QS_THEME_PATH="$DIR/../themes/$QS_THEME"
else
    export QS_THEME_PATH="$DIR/themes_link/$QS_THEME"
fi' \
          'export QS_THEME_PATH="$QYLOCK_THEMES_ROOT/$QS_THEME"' \
        --replace-fail \
          'killall -9 hyprlock swaylock wlogout 2>/dev/null || true' \
          'true'

      mkdir -p $out/bin
      qmlPath="${pkgs.qt6.qt5compat}/lib/qt-6/qml:${pkgs.qt6.qtdeclarative}/lib/qt-6/qml:${pkgs.qt6.qtmultimedia}/lib/qt-6/qml:${pkgs.qt6.qtsvg}/lib/qt-6/qml"

      makeWrapper $out/share/qylock/lock.sh $out/bin/qylock-lock \
        --set-default QS_THEME "material-you-dark" \
        --set QYLOCK_THEMES_ROOT "$out/share/qylock/themes" \
        --set QML_XHR_ALLOW_FILE_READ "1" \
        --set-default QT_QPA_PLATFORM "xcb" \
        --suffix QML2_IMPORT_PATH : "$qmlPath" \
        --suffix QML_IMPORT_PATH : "$qmlPath" \
        --prefix PATH : ${pkgs.lib.makeBinPath [
          pkgs.quickshell
          pkgs.systemd
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.gawk
          pkgs.bash
        ]}

      runHook postInstall
    '';
  };

  lockEnv = ''
    # Rebuild a sane environment from /etc/passwd -- never trust the
    # inherited HOME (the /homeless-shelter bug).
    if [ -z "''${HOME:-}" ] || [ "$HOME" = "/homeless-shelter" ] || [ ! -d "$HOME" ]; then
      HOME="$(getent passwd "$(id -u)" | cut -d: -f6)"
      export HOME
    fi
    export USER="$(id -un)"
    export DISPLAY="''${DISPLAY:-:0}"
    # xscreensaver >= 6 hacks shell out to helpers living IN the hacks
    # directory (xscreensaver-getimage-*, xscreensaver-text, ...).
    export PATH="${pkgs.xscreensaver}/libexec/xscreensaver:${lib.makeBinPath [ pkgs.coreutils ]}:''${PATH:-}"
  '';

  # Native X11 helpers for OLED burn-in protection while locked with qylock:
  #  1) oxwm-oled-saver-win: creates a fullscreen black override-redirect X11
  #     window on top of qylock, exports XSCREENSAVER_WINDOW=<xid>, and runs
  #     saver_xscreensaver inside it (honoring ~/.xscreensaver).
  #  2) oxwm-wait-input: monitors live X11 pointer coordinates (XQueryPointer)
  #     and keymap state (XQueryKeymap) every 80ms; returns 0 immediately on
  #     any mouse movement or keypress, or 1 if timeout_ms elapses with no input.
  oxwm-lock-helpers = pkgs.runCommandCC "oxwm-lock-helpers" {
    buildInputs = [ pkgs.libx11 ];
  } ''
    mkdir -p $out/bin
    cat << 'EOF' > oled_saver_win.c
    #include <X11/Xlib.h>
    #include <signal.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <sys/wait.h>
    #include <unistd.h>

    static volatile pid_t child_pid = -1;
    static void handle_sig(int sig) {
        (void)sig;
        if (child_pid > 0) {
            kill(-child_pid, SIGTERM);
            kill(child_pid, SIGTERM);
        }
    }

    int main(int argc, char **argv) {
        if (argc < 2) return 1;

        signal(SIGTERM, handle_sig);
        signal(SIGINT, handle_sig);

        Display *dpy = XOpenDisplay(NULL);
        if (!dpy) return 1;

        int scr = DefaultScreen(dpy);
        Window root = RootWindow(dpy, scr);
        int w = DisplayWidth(dpy, scr);
        int h = DisplayHeight(dpy, scr);

        XSetWindowAttributes swa;
        swa.override_redirect = True;
        swa.background_pixel = BlackPixel(dpy, scr);

        Window win = XCreateWindow(
            dpy, root, 0, 0, (unsigned int)w, (unsigned int)h, 0,
            CopyFromParent, InputOutput, CopyFromParent,
            CWOverrideRedirect | CWBackPixel, &swa
        );

        XMapRaised(dpy, win);
        XFlush(dpy);

        char xid_buf[32];
        snprintf(xid_buf, sizeof(xid_buf), "%lu", (unsigned long)win);
        setenv("XSCREENSAVER_WINDOW", xid_buf, 1);

        pid_t pid = fork();
        if (pid == 0) {
            setpgid(0, 0);
            execvp(argv[1], &argv[1]);
            _exit(127);
        }
        if (pid < 0) {
            XDestroyWindow(dpy, win);
            XCloseDisplay(dpy);
            return 1;
        }

        child_pid = pid;
        int status = 0;
        while (waitpid(pid, &status, 0) < 0) {
            /* retry if interrupted by signal */
        }

        XDestroyWindow(dpy, win);
        XFlush(dpy);
        XCloseDisplay(dpy);
        return 0;
    }
    EOF
    $CC -O2 oled_saver_win.c -o $out/bin/oxwm-oled-saver-win -lX11

    cat << 'EOF' > wait_input.c
    #include <X11/Xlib.h>
    #include <string.h>
    #include <stdlib.h>
    #include <time.h>
    #include <unistd.h>

    static long now_ms(void) {
        struct timespec ts;
        clock_gettime(CLOCK_MONOTONIC, &ts);
        return (long)ts.tv_sec * 1000L + (long)(ts.tv_nsec / 1000000L);
    }

    int main(int argc, char **argv) {
        long timeout_ms = (argc > 1) ? atol(argv[1]) : 60000;
        Display *dpy = XOpenDisplay(NULL);
        if (!dpy) {
            usleep((useconds_t)(timeout_ms > 60000 ? 60000 : timeout_ms) * 1000);
            return 1;
        }
        Window root = DefaultRootWindow(dpy);

        Window r_ret, c_ret;
        int rx0 = 0, ry0 = 0, wx, wy;
        unsigned int mask0 = 0;
        char last_keys[32], keys[32];

        XQueryPointer(dpy, root, &r_ret, &c_ret, &rx0, &ry0, &wx, &wy, &mask0);
        XQueryKeymap(dpy, last_keys);

        long start_ms = now_ms();
        const unsigned int btn_mask = Button1Mask | Button2Mask | Button3Mask | Button4Mask | Button5Mask;

        while ((now_ms() - start_ms) < timeout_ms) {
            usleep(80 * 1000);

            int rx = 0, ry = 0;
            unsigned int mask = 0;
            XQueryPointer(dpy, root, &r_ret, &c_ret, &rx, &ry, &wx, &wy, &mask);
            XQueryKeymap(dpy, keys);

            /* Trigger on pointer movement (>= 2px) or new mouse button press */
            if (abs(rx - rx0) >= 2 || abs(ry - ry0) >= 2 || (((mask & ~mask0) & btn_mask) != 0)) {
                XCloseDisplay(dpy);
                return 0;
            }

            /* Trigger only on a new key PRESS (0 -> 1 transition), ignoring key releases */
            for (int i = 0; i < 32; i++) {
                if (((unsigned char)keys[i] & ~(unsigned char)last_keys[i]) != 0) {
                    XCloseDisplay(dpy);
                    return 0;
                }
                last_keys[i] = keys[i];
            }
            mask0 = mask;
        }
        XCloseDisplay(dpy);
        return 1; /* Full timeout_ms elapsed on CLOCK_MONOTONIC with zero movement/keypress */
    }
    EOF
    $CC -O2 wait_input.c -o $out/bin/oxwm-wait-input -lX11
  '';

  # Exit early when RustDesk is running at all (either rustdesk.service or any rustdesk process).
  rustdeskRunning = ''
    if ${pkgs.systemd}/bin/systemctl is-active --quiet rustdesk.service 2>/dev/null \
       || ${pkgs.procps}/bin/pgrep -x 'rustdesk|\.rustdesk-wrapp' >/dev/null 2>&1; then
      exit 0
    fi
  '';

  oxwm-lock-warn = pkgs.writeShellScriptBin "oxwm-lock-warn" ''
    # Called by xidlehook when lock is imminent. Shows the countdown
    # notification and remembers its ID so it can be dismissed later.
    set -eu
    if [ "''${1:-}" = "--auto" ]; then
      shift
      ${rustdeskRunning}
    fi
    ID_FILE="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/oxwm-lock-notif-id"
    secs="''${1:-30}"
    id="$(notify-send -p -u critical -t "$((secs * 1000))" \
      -h string:x-dunst-stack-tag:oxwm-lock \
      'Screen Lock' "Locking in $secs seconds")"
    printf '%s' "$id" > "$ID_FILE"
  '';

  oxwm-lock-dismiss = pkgs.writeShellScriptBin "oxwm-lock-dismiss" ''
    # Dismisses the pending countdown notification (daemon-agnostic).
    ID_FILE="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/oxwm-lock-notif-id"
    [ -f "$ID_FILE" ] || exit 0
    id="$(cat "$ID_FILE")"
    rm -f "$ID_FILE"
    [ -n "$id" ] || exit 0
    if command -v gdbus >/dev/null 2>&1; then
      gdbus call --session \
        --dest org.freedesktop.Notifications \
        --object-path /org/freedesktop/Notifications \
        --method org.freedesktop.Notifications.CloseNotification "$id" >/dev/null 2>&1 || true
    else
      dunstctl close >/dev/null 2>&1 || true
    fi
  '';

  oxwm-lock = pkgs.writeShellScriptBin "oxwm-lock" ''
    # Main locker: used by Super+Shift+L, xidlehook (idle), and xss-lock (suspend).
    # Displays Matugen-themed qylock (material-you-dark) and runs xscreensaver
    # after 60s of inactivity while locked to protect the OLED panel from burn-in.

    if [ "''${1:-}" = "--auto" ]; then
      shift
      ${rustdeskRunning}
    fi

    ${lockEnv}

    # Prevent duplicate lock instances
    if ${pkgs.procps}/bin/pgrep -u "$USER" -f 'quickshell.*lock_shell\.qml' >/dev/null 2>&1; then
      exit 0
    fi

    /run/current-system/sw/bin/oxwm-lock-dismiss || true

    export XSECURELOCK_XSCREENSAVER_PATH="${pkgs.xscreensaver}/libexec/xscreensaver"
    IDLE_LIMIT="''${QYLOCK_SAVER_IDLE_TIMEOUT:-60}"
    WAIT_INPUT="${oxwm-lock-helpers}/bin/oxwm-wait-input"
    SAVER_WIN="${oxwm-lock-helpers}/bin/oxwm-oled-saver-win"
    SAVER_BIN="${pkgs.xsecurelock}/libexec/xsecurelock/saver_xscreensaver"

    WATCHER_PID=""
    QYLOCK_PID=""
    cleanup() {
      if [ -n "$QYLOCK_PID" ] && kill -0 "$QYLOCK_PID" 2>/dev/null; then
        kill -TERM "$QYLOCK_PID" 2>/dev/null || true
        wait "$QYLOCK_PID" 2>/dev/null || true
      fi
      if [ -n "$WATCHER_PID" ] && kill -0 "$WATCHER_PID" 2>/dev/null; then
        kill -TERM -- "-$WATCHER_PID" 2>/dev/null || kill -TERM "$WATCHER_PID" 2>/dev/null || true
        wait "$WATCHER_PID" 2>/dev/null || true
      fi
    }
    trap cleanup EXIT TERM INT

    # Background OLED burn-in watcher: launches xscreensaver after 60s of idle
    # and dismisses it back to qylock on any mouse movement or keypress.
    ${pkgs.util-linux}/bin/setsid ${pkgs.bash}/bin/bash -c '
      IDLE_LIMIT="$1"
      WAIT_INPUT="$2"
      SAVER_WIN="$3"
      SAVER_BIN="$4"
      SAVER_PID=""
      WAIT_PID=""

      stop_wait() {
        if [ -n "$WAIT_PID" ] && kill -0 "$WAIT_PID" 2>/dev/null; then
          kill -TERM "$WAIT_PID" 2>/dev/null || true
          wait "$WAIT_PID" 2>/dev/null || true
        fi
        WAIT_PID=""
      }
      stop_saver() {
        if [ -n "$SAVER_PID" ] && kill -0 "$SAVER_PID" 2>/dev/null; then
          kill -TERM -- "-$SAVER_PID" 2>/dev/null || kill -TERM "$SAVER_PID" 2>/dev/null || true
          wait "$SAVER_PID" 2>/dev/null || true
        fi
        SAVER_PID=""
      }
      trap "stop_wait; stop_saver; exit 0" TERM INT EXIT

      sleep 0.5
      while :; do
        # Wait for IDLE_LIMIT seconds of continuous inactivity
        "$WAIT_INPUT" "$((IDLE_LIMIT * 1000))" &
        WAIT_PID=$!
        if wait "$WAIT_PID"; then
          WAIT_PID=""
          # Input occurred before timeout; keep waiting
          continue
        fi
        WAIT_PID=""

        # Inactivity reached: launch xscreensaver fullscreen over qylock
        ${pkgs.util-linux}/bin/setsid "$SAVER_WIN" "$SAVER_BIN" &
        SAVER_PID=$!

        # Block until any mouse movement or keypress
        "$WAIT_INPUT" 86400000 &
        WAIT_PID=$!
        wait "$WAIT_PID" || true
        WAIT_PID=""

        # Dismiss xscreensaver to reveal qylock underneath
        stop_saver
        sleep 0.25
      done
    ' _ "$IDLE_LIMIT" "$WAIT_INPUT" "$SAVER_WIN" "$SAVER_BIN" &
    WATCHER_PID=$!

    ${qylockMatugen}/bin/qylock-lock &
    QYLOCK_PID=$!
    wait "$QYLOCK_PID" || true
  '';
in

{
  imports = [
    inputs.noctalia-greeter.nixosModules.default
  ];

  # Login manager: Noctalia Greeter (greetd) with SilentSDDM kept wired as a one-line fallback.
  # To fall back to SilentSDDM, flip sddm.enable = true and noctalia-greeter.enable = false.
  services.xserver.displayManager.lightdm.enable = false;

  # Export /etc/X11/xorg.conf + /etc/X11/xinit/xserverrc (XLibre + DPI/key-repeat flags)
  # and install xinit/startx for noctalia-greeter-xsession (oxwm / awesome).
  services.xserver.displayManager.startx = {
    enable = true;
    generateScript = false;
  };

  services.displayManager.noctalia-greeter = {
    enable = true;
    package = noctaliaGreeterWrapped;
    passwordless-sync-users = [ user ];
    settings = {
      session.default = "umbriel";
      user.default = user;
      appearance = {
        scheme = "Synced";
        theme_mode = "dark";
        font_family = "Inter";
        hide_logo = false;
        power_buttons_position = "bottom-right";
        wallpaper = {
          fill_mode = "crop";
          blur = 0.75;
          tint = 0.35;
        };
        # Noctalia Sync writes per-output [appearance.wallpapers."<primary>"] without
        # blur/tint, which does not inherit [appearance.wallpaper]; set them here so
        # they merge with the synced path.
        wallpapers.${primaryOut} = {
          fill_mode = "crop";
          blur = 0.75;
          tint = 0.35;
        };
      };
      clock = {
        enabled = true;
        position = "above-panel";
        time_format = "{:%H:%M}";
      };
      output = {
        use_synced_settings = true;
        scale = config.my.display.scale;
      };
      # idle.timeout is owned by profile-oled.
    };
  };

  # Pin the greeter's wlroots compositor to the Intel iGPU in PRIME offload mode
  # (omitted automatically in specialisation.docked where offload.enable = false,
  # and on AMD hosts without an NVIDIA dGPU).
  services.greetd.settings.default_session.command =
    "${lib.getExe' pkgs.coreutils "env"} "
    + lib.optionalString (config.hardware.nvidia.prime.offload.enable or false) "WLR_DRM_DEVICES=/dev/dri/intel-igpu "
    + "XCURSOR_THEME=Bibata-Modern-Classic XCURSOR_SIZE=24 "
    + "XDG_DATA_DIRS=${config.services.displayManager.sessionData.desktops}/share "
    + "${noctaliaGreeterWrapped}/bin/noctalia-greeter-session";

  services.displayManager.sddm = {
    enable = false;
    package = pkgs.kdePackages.sddm;
    theme = "silent";
    extraPackages = with pkgs; [
      silentSDDMTheme
      kdePackages.qtsvg
      kdePackages.qtmultimedia
      kdePackages.qtvirtualkeyboard
      kdePackages.qt5compat
    ];
    settings = {
      General = {
        GreeterEnvironment = "QML2_IMPORT_PATH=${silentSDDMTheme}/share/sddm/themes/silent/components/,QT_IM_MODULE=qtvirtualkeyboard";
        InputMethod = "qtvirtualkeyboard";
      };
    };
  };

  # Shared cache for Matugen SilentSDDM template and wallpaper (accessible by SDDM and writable by the primary user)
  systemd.tmpfiles.rules = [
    "d /var/cache/matugen-sddm 0755 ${user} users -"
  ];

  # Seed initial fallback wallpaper and configuration if /var/cache/matugen-sddm is empty
  system.activationScripts.sddm-matugen-init.text = ''
    mkdir -p /var/cache/matugen-sddm
    if [ ! -f /var/cache/matugen-sddm/wallpaper.png ]; then
      cp -f ${defaultSddmWallpaper} /var/cache/matugen-sddm/wallpaper.png 2>/dev/null || true
    fi
    if [ -f /home/${user}/.cache/matugen/silent.conf ]; then
      cp -f /home/${user}/.cache/matugen/silent.conf /var/cache/matugen-sddm/silent.conf 2>/dev/null || true
    elif [ ! -f /var/cache/matugen-sddm/silent.conf ]; then
      cp -f ${silentSDDMTheme}/share/sddm/themes/silent/configs/default.conf /var/cache/matugen-sddm/silent.conf 2>/dev/null || true
      sed -i 's|background = .*|background = "matugen.png"|g' /var/cache/matugen-sddm/silent.conf 2>/dev/null || true
    fi
    chmod 755 /var/cache/matugen-sddm
    chmod 644 /var/cache/matugen-sddm/* 2>/dev/null || true
    chown -R ${user}:users /var/cache/matugen-sddm 2>/dev/null || true
  '';

  # PAM service for qylock (Quickshell PamContext)
  security.pam.services.qylock = {};

  # Handle system suspend/hibernate locking via loginctl
  programs.xss-lock = {
    enable = true;
    lockerCommand = "/run/current-system/sw/bin/oxwm-lock --auto";
  };

  # Prevent xss-lock from hitting StartLimitBurst during the 2s X11 sessionCommands delay
  systemd.user.services.xss-lock = {
    unitConfig = {
      StartLimitIntervalSec = 0;
      ConditionEnvironment = "!WAYLAND_DISPLAY";
    };
    serviceConfig.RestartSec = 2;
  };

  environment.systemPackages = with pkgs; [
    silentSDDMTheme
    # Required for screen locking (qylock + xscreensaver OLED protection)
    qylockMatugen
    xidlehook
    xscreensaver
    imagemagick
    glib
    oxwm-lock-warn
    oxwm-lock-dismiss
    oxwm-lock
    oxwm-lock-helpers
  ];
};
}
