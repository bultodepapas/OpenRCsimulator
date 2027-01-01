#!/bin/sh
# Install only on a game client. Never run this on a telemetry service host.
set -eu
umask 022
flag=OPENRC_TELEMETRY_DISABLE
marker=openrc-telemetry.disabled
append_once() {
    [ ! -L "$1" ] || { echo "Refusing symlink $1" >&2; exit 1; }
    if ! grep -Fqx "$2" "$1" 2>/dev/null; then
        printf '\n%s\n' "$2" >> "$1"
    fi
}
case "$(uname -s)" in
Linux)
    [ "$(id -u)" = 0 ] || { echo "Run as root on the game guest" >&2; exit 1; }
    [ ! -e /etc/openrc-telemetry/env ] || { echo "Receiver detected" >&2; exit 1; }
    # The marker itself has no contents or identifier.
    mkdir -p "/etc/$marker"
    append_once /etc/environment "$flag=1"
    append_once /etc/profile.d/openrc-telemetry.sh "export $flag=1"
    if [ "$#" = 1 ]; then
        # Dedicated game guests only. Resolve the exact intake name locally for old clients.
        case "$1" in
            ''|*[!a-z0-9.-]*|.*|*..*|*.) exit 2 ;;
        esac
        append_once /etc/hosts "127.0.0.1 $1 # OpenRC lab telemetry"
        append_once /etc/hosts "::1 $1 # OpenRC lab telemetry"
        getent ahosts "$1" | awk '$1!="127.0.0.1" && $1!="::1"{bad=1} END{exit (!NR || bad)}'
    fi
    test "$(sh -lc 'printf %s "$OPENRC_TELEMETRY_DISABLE"')" = 1
    ;;
Darwin)
    if [ "$(id -u)" = 0 ] || [ "$SHELL" != /bin/zsh ]; then
        echo "Run as the desktop zsh user" >&2
        exit 1
    fi
    label=org.openrc.disable-telemetry
    domain="gui/$(id -u)"
    mkdir -p "$HOME/.$marker" "$HOME/Library/LaunchAgents"
    append_once "$HOME/.zshenv" "export $flag=1"
    plist="$HOME/Library/LaunchAgents/$label.plist"
    if [ ! -e "$plist" ]; then
        cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>/bin/launchctl</string><string>setenv</string><string>$flag</string><string>1</string></array>
<key>RunAtLoad</key><true/>
</dict></plist>
PLIST
    fi
    plutil -lint "$plist"
    launchctl print "$domain/$label" >/dev/null 2>&1 || launchctl bootstrap "$domain" "$plist"
    launchctl setenv "$flag" 1
    test "$(launchctl getenv "$flag")" = 1
    test "$(env -u "$flag" /bin/zsh -c "printenv $flag")" = 1
    ;;
*) exit 2 ;;
esac
echo "Installed marker and persistent environment. Verify new desktop and worker processes separately."
