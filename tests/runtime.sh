#!/usr/bin/env bash

set -euo pipefail

source_script=${1:-scripts/eve-online.sh}
test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
export EVE_ONLINE_HOME="$test_dir/state with spaces"
export TEST_LOG="$test_dir/log"
mkdir -p "$test_dir/bin" "$test_dir/dxvk32/bin" "$test_dir/dxvk64/bin"
touch "$test_dir/bin/mono.msi"
for dll in d3d9 d3d11 dxgi; do
  echo 32 >"$test_dir/dxvk32/bin/$dll.dll"
  echo 64 >"$test_dir/dxvk64/bin/$dll.dll"
done

cat >"$test_dir/bin/mock" <<'MOCK'
#!/usr/bin/env bash

set -euo pipefail
printf '%s\n' "$(basename "$0") $*" >>"$TEST_LOG"
case $(basename "$0") in
  wine)
    case $1 in
      cmd) printf 'C:\\users\\test\\AppData\\Local\r\n' ;;
      *Setup.exe)
        [[ ${FAIL_INSTALL:-0} == 0 ]] || exit 1
        mkdir -p "$WINEPREFIX/local/eve-online"
        touch "$WINEPREFIX/local/eve-online/Update.exe"
        ;;
    esac ;;
  kscreen) printf '%s\n' "${TEST_OUTPUTS:-}" ;;
  winepath) echo "$WINEPREFIX/local" ;;
  wineboot) mkdir -p "$WINEPREFIX/drive_c/windows/"{system32,syswow64} ;;
esac
MOCK
sed -i "1c\\#!$(command -v bash)" "$test_dir/bin/mock"
chmod +x "$test_dir/bin/mock"
for cmd in wine winepath wineboot wineserver kscreen; do ln -s mock "$test_dir/bin/$cmd"; done
render() {
  sed -e "s|@kscreen@|$test_dir/bin/kscreen|g" \
    -e "s|@wine@|$test_dir/bin/wine|g" \
    -e "s|@winepath@|$test_dir/bin/winepath|g" \
    -e "s|@wineboot@|$test_dir/bin/wineboot|g" \
    -e "s|@wineserver@|$test_dir/bin/wineserver|g" \
    -e "s|@dxvk32@|$test_dir/dxvk32|g" \
    -e "s|@dxvk64@|$test_dir/dxvk64|g" \
    -e "s|@monoDir@|$test_dir/bin|g" \
    -e 's|@runtimeId@|runtime-1|g' \
    -e "s|@installer@|/$1-Setup.exe|g" "$source_script" >"$test_dir/run"
}

render one
bash "$test_dir/run" --help >/dev/null
[[ ! -e $EVE_ONLINE_HOME ]]
FAIL_INSTALL=1 bash "$test_dir/run" --install && exit 1
[[ ! -e $EVE_ONLINE_HOME/prefix/.eve-online/installer-id ]]
bash "$test_dir/run" --install
touch "$EVE_ONLINE_HOME/prefix/preserve"
bash "$test_dir/run"
[[ $(grep -c 'wine /one-Setup.exe' "$TEST_LOG") == 2 ]]
render two
bash "$test_dir/run" --install
[[ $(cat "$EVE_ONLINE_HOME/prefix/.eve-online/installer-id") == /two-Setup.exe ]]
[[ -f $EVE_ONLINE_HOME/prefix/preserve ]]
[[ $(grep -c '^wineboot -u' "$TEST_LOG") == 1 ]]
[[ $(cat "$EVE_ONLINE_HOME/prefix/drive_c/windows/system32/d3d11.dll") == 64 ]]
[[ $(cat "$EVE_ONLINE_HOME/prefix/drive_c/windows/syswow64/d3d11.dll") == 32 ]]

# A second process cannot initialize or launch while the first owns the lock.
(
  flock 8
  bash "$test_dir/run" && exit 1
  exit 0
) 8>"$EVE_ONLINE_HOME/prefix/.eve-online/lock"
bash "$test_dir/run" --unknown && exit 1

# A custom prefix owns its markers and lock; changing the default state cannot duplicate it.
custom_prefix="$test_dir/custom prefix"
EVE_DEFAULT_PREFIX="$custom_prefix" EVE_WINDOWS_VERSION=win11 bash "$test_dir/run" --install
[[ -f $custom_prefix/.eve-online/installer-id ]]
grep -q '^wine winecfg -v win11$' "$TEST_LOG"

ln -s "$custom_prefix" "$test_dir/alias"
(
  flock 8
  EVE_DEFAULT_PREFIX="$test_dir/alias" bash "$test_dir/run" && exit 1
  exit 0
) 8>"$custom_prefix/.eve-online/lock"

EVE_DEFAULT_PREFIX=relative bash "$test_dir/run" --install && exit 1
home_prefix_relative=$(realpath -m --relative-to="$HOME" "$test_dir/home-prefix")

EVE_DEFAULT_PREFIX=\~/"$home_prefix_relative" bash "$test_dir/run" --install
[[ -f $test_dir/home-prefix/.eve-online/installer-id ]]

# Legacy markers are imported when preserving the original default prefix.
mv "$EVE_ONLINE_HOME/prefix/.eve-online/installer-id" "$EVE_ONLINE_HOME/installer-id"
bash "$test_dir/run" --install
[[ -f $EVE_ONLINE_HOME/prefix/.eve-online/installer-id ]]

boot_count=$(grep -c '^wineboot -u' "$TEST_LOG")

# Auto DPI follows primary output, not the first or largest output.
export TEST_OUTPUTS='{"outputs":[{"enabled":true,"priority":2,"scale":1},{"enabled":false,"priority":1,"scale":3},{"enabled":true,"priority":1,"scale":1.65}]}'
EVE_WINE_DPI=auto bash "$test_dir/run" --install
grep -Fq 'reg add HKCU\Control Panel\Desktop /v LogPixels /t REG_DWORD /d 158 /f' "$TEST_LOG"

EVE_WINE_DPI=192 bash "$test_dir/run" --install
grep -Fq '/d 192 /f' "$TEST_LOG"

# Missing or malformed display information preserves existing DPI and still launches.
reg_count=$(grep -c 'reg add' "$TEST_LOG")
TEST_OUTPUTS=invalid EVE_WINE_DPI=auto bash "$test_dir/run" --install
TEST_OUTPUTS='{"outputs":[]}' EVE_WINE_DPI=auto bash "$test_dir/run" --install
EVE_WINE_DPI='' bash "$test_dir/run" --install
[[ $(grep -c 'reg add' "$TEST_LOG") == "$reg_count" ]]
[[ -f $EVE_ONLINE_HOME/prefix/preserve ]]

[[ $(grep -c '^wineboot -u' "$TEST_LOG") == "$boot_count" ]]

printf 'Runtime lifecycle tests passed.\n'
