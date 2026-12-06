#!/usr/bin/env bash

set -euo pipefail

case "${1:-}" in
--help)
  echo 'Usage: eve-online [--install | --winecfg]'
  echo "Prefix: \$EVE_ONLINE_PREFIX, declarative prefix, or \$EVE_ONLINE_HOME/prefix (default ~/.local/share/eve-online/prefix)."
  exit 0
  ;;
--install | --winecfg | '') ;;
*)
  echo 'Unknown option. See --help.' >&2
  exit 2
  ;;
esac

if [[ ${EUID} -eq 0 ]]; then
  echo 'Run EVE Online as a regular desktop user.' >&2
  exit 1
fi

default_state=${EVE_ONLINE_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/eve-online}
prefix=${EVE_ONLINE_PREFIX:-${EVE_DEFAULT_PREFIX:-$default_state/prefix}}

if [[ $prefix == \~/* ]]; then
  prefix="$HOME/${prefix:2}"
fi

[[ $prefix = /* ]] || {
  echo 'Prefix must be absolute or start with ~/.' >&2
  exit 1
}

prefix=$(realpath -m "$prefix")

umask 077
mkdir -p "$prefix"

export WINEPREFIX
WINEPREFIX=$(realpath "$prefix")

export WINEARCH=win64
export WINEDEBUG=${WINEDEBUG:-${EVE_WINE_DEBUG:--all}}

# Keep markers and the lock with the canonical prefix, including for symlink aliases.
state="$WINEPREFIX/.eve-online"
mkdir -p "$state"
exec 9>"$state/lock"

flock -n 9 || {
  echo 'EVE Online is already running for this prefix.' >&2
  exit 1
}

# Import markers from the original default layout without relocating user data.
if [[ $WINEPREFIX == "$(realpath -m "$default_state/prefix")" ]]; then
  for marker in runtime-id installer-id; do
    if [[ ! -e $state/$marker && -f $default_state/$marker ]]; then
      cp "$default_state/$marker" "$state/$marker"
    fi
  done
fi

export WINEDLLOVERRIDES="mshtml=;${EVE_DLL_OVERRIDES:-};${WINEDLLOVERRIDES:-}"

runtime_id='@runtimeId@'

if [[ ! -f $state/runtime-id ]] || [[ $(cat "$state/runtime-id") != "$runtime_id" ]]; then
  WINEDLLOVERRIDES="mscoree,mshtml=;$WINEDLLOVERRIDES" '@wineboot@' -u
  '@wineserver@' -w

  # Install the pinned MSI explicitly; Wine's discovery can otherwise open a download dialog.
  mono_installers=("@monoDir@"/*.msi)
  [[ ${#mono_installers[@]} -eq 1 && -f ${mono_installers[0]} ]] || {
    echo 'The selected Wine package must embed exactly one Wine Mono MSI (use a Full variant).' >&2
    exit 1
  }

  '@wine@' msiexec /i "${mono_installers[0]}" /qn
  '@wineserver@' -w

  '@wine@' winecfg -v "${EVE_WINDOWS_VERSION:-win10}"
  '@wineserver@' -w

  # Explicit Windows directories avoid architecture-dependent winepath redirection.
  for dll in d3d9 d3d11 dxgi; do
    install -m 644 "@dxvk64@/bin/$dll.dll" "$WINEPREFIX/drive_c/windows/system32/$dll.dll"
    install -m 644 "@dxvk32@/bin/$dll.dll" "$WINEPREFIX/drive_c/windows/syswow64/$dll.dll"
  done

  printf '%s\n' "$runtime_id" >"$state/runtime-id.tmp"
  mv "$state/runtime-id.tmp" "$state/runtime-id"
fi

# Wine uses one prefix-wide DPI; sample the desktop only before starting apps.
dpi=${EVE_WINE_DPI:-}

if [[ $dpi == auto ]]; then
  qt_platform=xcb

  if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
    qt_platform=wayland
  fi

  dpi=$(QT_QPA_PLATFORM="$qt_platform" timeout 5 '@kscreen@' -j 2>/dev/null | jq -er '
    [.outputs[] | select(.enabled == true and (.scale | type == "number"))]
    | sort_by(if (.priority // 0) > 0 then .priority else 999999 end)
    | first.scale * 96 | round | select(. >= 96 and . <= 480)
  ' 2>/dev/null) || dpi=""

  if [[ -z $dpi ]]; then
    echo 'EVE Online: desktop DPI unavailable; preserving Wine DPI.' >&2
  fi
fi

if [[ -n $dpi ]]; then
  echo "EVE Online: configuring Wine DPI to $dpi."
  '@wine@' reg add 'HKCU\Control Panel\Desktop' /v LogPixels /t REG_DWORD /d "$dpi" /f
  '@wineserver@' -w
fi

export WINEDLLOVERRIDES="dxgi,d3d11,d3d9=n,b;$WINEDLLOVERRIDES"

if [[ ${1:-} == --winecfg ]]; then
  '@wine@' winecfg
  '@wineserver@' -w
  exit 0
fi

local_appdata=$('@wine@' cmd /c 'echo %LOCALAPPDATA%' | tr -d '\r\n')
appdata=$('@winepath@' -u "$local_appdata")
updater="$appdata/eve-online/Update.exe"
installer='@installer@'

if [[ ! -f $updater || ! -f $state/installer-id ]] || [[ $(cat "$state/installer-id") != "$installer" ]]; then
  echo 'Installing the pinned EVE launcher. Close any installer-launched window to finish setup.'
  '@wine@' "$installer" --silent
  '@wineserver@' -w
  [[ -f $updater ]] || {
    echo "Installer did not create $updater; leaving installation unmarked for retry." >&2
    exit 1
  }

  printf '%s\n' "$installer" >"$state/installer-id.tmp"
  mv "$state/installer-id.tmp" "$state/installer-id"
fi

[[ ${1:-} != --install ]] || exit 0

# Squirrel chooses the current app version after upstream self-updates.
'@wine@' "$updater" --processStart eve-online.exe
'@wineserver@' -w
