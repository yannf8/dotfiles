{ pkgs, ... }:
# A book in the menu bar while a study timer runs (study.yannf.dev).
#
# SwiftBar runs one small script every 15 seconds. The script asks dash's Shortcuts API
# (GET https://dash.yannf.dev/api/v1/shortcuts/study/timer) whether a timer is running, so it
# also sees timers started on the phone or from Shortcuts. Nothing running: the script prints
# nothing and the item disappears.
#
# It needs a personal token from dash → Settings → Shortcuts & widgets, saved once in the
# login keychain (never in this repo or the Nix store, which anyone on the Mac can read):
#   security add-generic-password -U -s dash-shortcuts-token -a "$USER" -w
# Until then the book shows with a short "how to set up" menu.
let
  jq = "${pkgs.jq}/bin/jq";

  studyTimer = pkgs.writeShellScript "study-timer" ''
    # <xbar.title>Study timer</xbar.title>
    # <xbar.desc>A book in the menu bar while a study timer runs.</xbar.desc>
    # <swiftbar.hideAbout>true</swiftbar.hideAbout>
    # <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
    # <swiftbar.hideLastUpdated>true</swiftbar.hideLastUpdated>
    # <swiftbar.hideDisablePlugin>true</swiftbar.hideDisablePlugin>
    # <swiftbar.hideSwiftBar>true</swiftbar.hideSwiftBar>
    # <swiftbar.refreshOnOpen>true</swiftbar.refreshOnOpen>

    api="''${STUDY_TIMER_API:-https://dash.yannf.dev/api/v1/shortcuts/study/timer}"
    study="https://study.yannf.dev/log"
    tokens="https://dash.yannf.dev/settings#shortcuts"
    save_cmd='security add-generic-password -U -s dash-shortcuts-token -a "$USER" -w'
    # The last good answer, so one failed request doesn't make the book blink off and on.
    cache="''${SWIFTBAR_PLUGIN_CACHE_PATH:-''${TMPDIR:-/tmp}}/last-output"

    # "Copy the command" in the setup menu runs this script again with "copy".
    if [ "''${1:-}" = copy ]; then
      printf '%s' "$save_cmd" | /usr/bin/pbcopy
      exit 0
    fi

    setup_menu() {
      echo "| sfimage=book.closed"
      echo "---"
      echo "$1"
      echo "1. Make a token: dash → Settings → Shortcuts & widgets | href=$tokens"
      echo "2. Copy the command that saves it, paste it in a terminal | bash=\"''${SWIFTBAR_PLUGIN_PATH:-$0}\" param1=copy terminal=false"
      echo "$save_cmd | font=Menlo size=11"
    }

    # By service name only: SwiftBar, started by launchd, may not have $USER set.
    token="''${DASH_SHORTCUTS_TOKEN:-$(/usr/bin/security find-generic-password -s dash-shortcuts-token -w 2>/dev/null)}"
    if [ -z "$token" ]; then
      setup_menu "The study timer isn't set up yet."
      exit 0
    fi

    # The header goes in on stdin (-H @-), so the token never shows in the process list.
    reply=$(printf 'Authorization: Bearer %s\n' "$token" |
      /usr/bin/curl -sS --max-time 10 -H @- -H 'Accept: application/json' -w '\n%{http_code}' "$api" 2>/dev/null)
    code=$(printf '%s' "$reply" | tail -n 1)
    json=$(printf '%s' "$reply" | sed '$d')

    case "$code" in
      200) ;;
      401)
        setup_menu "dash didn't accept the saved token. Make a new one and save it again."
        exit 0 ;;
      *)
        # Offline, asleep, rate-limited or dash is down: keep the last answer for up to two
        # minutes, then show nothing.
        if [ -f "$cache" ] && [ -n "$(find "$cache" -mmin -2 2>/dev/null)" ]; then cat "$cache"; fi
        exit 0 ;;
    esac

    if [ "$(printf '%s' "$json" | ${jq} -r '.running')" != "true" ]; then
      : > "$cache"
      exit 0
    fi

    # SwiftBar reads "|" as the start of its parameters, and the tooltip is in double quotes.
    message=$(printf '%s' "$json" | ${jq} -r '.message // "Study timer running" | gsub("\\|"; "/") | gsub("\""; "'"'"'")')
    if [ "$(printf '%s' "$json" | ${jq} -r '.timer.paused')" = "true" ]; then icon=book.closed; else icon=book.fill; fi

    {
      echo "| sfimage=$icon tooltip=\"$message\""
      echo "---"
      echo "$message"
      echo "Open Study | href=$study"
    } | tee "$cache"
  '';

  # The plugin folder: a plain folder in the Nix store, so SwiftBar never meets a symlink.
  # "15s" in the name is how often SwiftBar runs it.
  plugins = pkgs.runCommand "swiftbar-plugins" { } ''
    mkdir -p $out
    install -m 755 ${studyTimer} $out/study-timer.15s.sh
  '';
in
{
  # Started at login. The plugin folder is passed on the command line, so a new version of the
  # script changes this agent, and darwin-rebuild restarts SwiftBar with it.
  launchd.user.agents.swiftbar.serviceConfig = {
    ProgramArguments = [
      "${pkgs.swiftbar}/Applications/SwiftBar.app/Contents/MacOS/SwiftBar"
      "-PluginDirectory"
      "${plugins}"
    ];
    RunAtLoad = true;
    KeepAlive.SuccessfulExit = false; # restart it if it crashes, not if it's quit
    ProcessType = "Interactive";
  };

  system.defaults.CustomUserPreferences."com.ameba.SwiftBar" = {
    StealthMode = true;              # no SwiftBar icon while the book is hidden
    MakePluginExecutable = false;    # the Nix store is read-only; the script is executable already
    SUEnableAutomaticChecks = false; # Nix updates SwiftBar, not its own updater
    SUAutomaticallyUpdate = false;
    SUHasLaunchedBefore = true;      # skips the updater's "check automatically?" question
    CollectCrashReports = false;
  };
}
