#!/usr/bin/env bash
set -euo pipefail

package_src=$(cd "$(dirname "$0")/.." && pwd)
chromium_src=$(realpath "${1:?Path to the Chromium source checkout}")
destination=${2:?Package output directory}
version=159.0.8154.58
revision=dddaafb376caed960222ec039fe068737c3bb2db

test "$(git -C "$chromium_src" rev-parse HEAD)" = "$revision"
build="$chromium_src/out/vos-recovery"
test -x "$build/chrome"
"$build/chrome" --version | grep -F "$version"
mkdir -p "$destination"
staging=$(mktemp -d)
trap 'rm -rf -- "$staging"' EXIT

cp -a "$package_src/DEBIAN" "$package_src/etc" "$package_src/usr" "$staging/"
chmod 0755 "$staging" "$staging/DEBIAN/postinst" "$staging/DEBIAN/prerm" \
    "$staging/usr/bin/vos-browser"
test "$(sed -n 's/^Version: //p' "$staging/DEBIAN/control")" = "${version}+vos1"

browser="$staging/opt/vos-browser"
install -d "$browser/locales"

strip_tool="$chromium_src/third_party/llvm-build/Release+Asserts/bin/llvm-strip"
if [[ ! -x "$strip_tool" ]]; then
    strip_tool=$(command -v strip)
fi

install_elf() {
    local source=$1 target=$2 mode=$3
    install -m 0755 "$source" "$target"
    "$strip_tool" --strip-unneeded "$target"
    chmod "$mode" "$target"
}

install_elf "$build/chrome" "$browser/vos-browser" 0755
install_elf "$build/chrome_crashpad_handler" "$browser/chrome_crashpad_handler" 0755
install_elf "$build/chrome_sandbox" "$browser/chrome-sandbox" 4755
install_elf "$build/libEGL.so" "$browser/libEGL.so" 0644
install_elf "$build/libGLESv2.so" "$browser/libGLESv2.so" 0644
for name in libvulkan.so.1 libvk_swiftshader.so libqt5_shim.so libqt6_shim.so; do
    if [[ -f "$build/$name" ]]; then
        install_elf "$build/$name" "$browser/$name" 0644
    fi
done

install -m 0644 "$build/resources.pak" "$build/icudtl.dat" \
    "$build/chrome_100_percent.pak" "$build/chrome_200_percent.pak" "$browser/"
install -m 0644 "$package_src/recovery/initial_preferences" "$browser/initial_preferences"
install -m 0644 "$build/locales/vi.pak" "$build/locales/en-US.pak" "$browser/locales/"
for name in v8_context_snapshot.bin snapshot_blob.bin vk_swiftshader_icd.json; do
    if [[ -f "$build/$name" ]]; then
        install -m 0644 "$build/$name" "$browser/"
    fi
done
if [[ ! -f "$browser/v8_context_snapshot.bin" && ! -f "$browser/snapshot_blob.bin" ]]; then
    echo "ERROR: Chromium build has no V8 snapshot." >&2
    exit 1
fi
if [[ -d "$build/MEIPreload" ]]; then
    install -D -m 0644 "$build/MEIPreload/manifest.json" "$browser/MEIPreload/manifest.json"
    install -D -m 0644 "$build/MEIPreload/preloaded_data.pb" "$browser/MEIPreload/preloaded_data.pb"
fi
"$browser/vos-browser" --version | grep -F "$version"

icon_src="$package_src/recovery/branding-assets/chrome/app/theme"
for size in 16 24 32 48 64 128 256; do
    case "$size" in
        16|32) directory=default_100_percent/chromium/linux ;;
        *) directory=chromium/linux ;;
    esac
    install -D -m 0644 "$icon_src/$directory/product_logo_$size.png" \
        "$staging/usr/share/icons/hicolor/${size}x${size}/apps/vos-browser.png"
done

deb="$destination/vos-browser_${version}+vos1_amd64.deb"
dpkg-deb --root-owner-group -Zxz -z9 --threads-max=2 --build "$staging" "$deb"
printf 'VOS Browser package bytes: %s\n' "$(stat -c %s "$deb")"
printf 'VOS Browser runtime bytes: %s\n' "$(du -sb "$browser" | cut -f1)"
