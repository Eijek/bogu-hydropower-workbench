#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
name="波谷"
output="${HWM_APP_OUTPUT:-$root/应用}"
python="${HWM_PYTHON:-$(cd "$root/backend" && .venv/bin/python -c 'import sys; print(sys.base_prefix)')}"
packages="${HWM_SITE_PACKAGES:-$root/backend/.venv/lib/python3.12/site-packages}"

[[ -x "$python/bin/python3.12" && -d "$packages/fastapi" ]] || {
    echo "需要 Apple 芯片的 Python 3.12 独立运行时以及已安装依赖的后端虚拟环境。" >&2
    exit 1
}

mkdir -p "$output"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/maintenance-build.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
app="$scratch/$name.app"
contents="$app/Contents"
resources="$contents/Resources"
mkdir -p "$contents/MacOS" "$resources/Python/bin" "$resources/Service"
cp "$root/macos/Resources/Info.plist" "$contents/Info.plist"
cp "$root/macos/Resources/AppIcon.icns" "$resources/AppIcon.icns"
cp "$root/macos/Resources/water-ball.html" "$resources/water-ball.html"
cp "$root/macos/Resources/bearing.png" "$resources/bearing.png"
mkdir -p "$resources/models"
cp "$root/macos/Resources/models/"*.stl "$resources/models/"
mkdir -p "$resources/evidence"
cp "$root/macos/Resources/evidence/"*.jpg "$resources/evidence/"

plugins_dir="$(xcode-select -p)/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins"
plugin_args=()
for dylib in "$plugins_dir"/lib*.dylib; do
  [ -f "$dylib" ] && plugin_args+=(-load-plugin-library "$dylib")
done
xcrun swiftc -swift-version 5 -parse-as-library -target arm64-apple-macosx26.0 -O -disable-sandbox \
    "${plugin_args[@]}" \
    -module-cache-path "$scratch/module-cache" "$root"/macos/Sources/*.swift \
    -o "$contents/MacOS/MaintenanceWorkbench"

cp -L "$python/bin/python3.12" "$resources/Python/bin/python3.12"
ditto --noextattr --norsrc "$python/lib" "$resources/Python/lib"
if [[ -d "$python/share/licenses" ]]; then
    ditto --noextattr --norsrc "$python/share/licenses" "$resources/Python/share/licenses"
fi
for item in "$packages"/*; do
    case "${item##*/}" in
        __pycache__|_virtualenv.*) continue ;;
    esac
    ditto --noextattr --norsrc "$item" "$resources/Python/lib/python3.12/site-packages/${item##*/}"
done
for name_in_service in hwm migrations alembic.ini; do
    ditto --noextattr --norsrc "$root/backend/$name_in_service" "$resources/Service/$name_in_service"
done
cp "$root/macos/Resources/bootstrap.py" "$resources/Service/bootstrap.py"
find "$resources" -type d -name __pycache__ -prune -exec rm -rf {} +
xattr -cr "$app"
find "$resources/Python/lib" -type f \( -name '*.dylib' -o -name '*.so' \) \
    -exec codesign --force --sign - {} \;
codesign --force --sign - "$resources/Python/bin/python3.12"
if ! codesign --force --sign - "$app"; then
    xattr -lr "$app" | grep -E "FinderInfo|ResourceFork" >&2 || true
    exit 1
fi
codesign --verify --deep --strict "$app"
ditto -c -k --sequesterRsrc --keepParent "$app" "$scratch/$name-macOS-arm64.zip"

if [[ -e "$output/$name.app" ]]; then mv "$output/$name.app" "$scratch/replaced.app"; fi
mv "$app" "$output/$name.app"
mv -f "$scratch/$name-macOS-arm64.zip" "$output/$name-macOS-arm64.zip"
printf '%s\n' "$output/$name.app" "$output/$name-macOS-arm64.zip"
