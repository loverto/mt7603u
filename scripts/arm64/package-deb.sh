#!/usr/bin/env bash
# Build a native, ABI-specific Debian package without altering the driver or
# installing it on the CI runner. Proprietary firmware is not redistributed.
set -Eeuo pipefail
trap 'echo "DEB packaging failed at line $LINENO: $BASH_COMMAND" >&2' ERR
root="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$root"
release=5.4.18-53-generic
revision="${KERNEL_HEADERS_PACKAGE_VERSION:?Exact Kylin header package revision required}"
[[ "$revision" =~ ^5\.4\.18-53(\.[0-9]+[A-Za-z0-9.+~]*)?$ ]]
test "$(uname -m)" = aarch64
test "$(dpkg --print-architecture)" = arm64
test "$(modinfo -F vermagic ./mt7603u.ko | cut -d ' ' -f1)" = "$release"
readelf -h mt7603u.ko | grep -E 'Machine:.*AArch64'
module_version="$(modinfo -F version ./mt7603u.ko)"
[[ "$module_version" =~ ^[0-9][A-Za-z0-9.+~]*$ ]]
commit="${SOURCE_COMMIT:-$(git rev-parse HEAD)}"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]]
package=mt7603u-kylin-$release
version="$module_version+$(date -u +%Y%m%d%H%M%S)+kylin${revision//-/.}+git${commit:0:7}-1"
dpkg --validate-version "$version"
name="${package}_${version}_arm64.deb"
archive="dist/mt7603u-arm64-kylin-v10-$release.tar.gz"
test -s "$archive"
(cd dist; sha256sum -c "$(basename "$archive").sha256")
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
stage="$work/package"
doc="/usr/share/doc/$package"
dest="/lib/modules/$release/updates/mt7603u.ko"
install -d -m 0755 "$stage/DEBIAN" "$stage$doc" "$work/source"
tar -xzf "$archive" -C "$work/source"
source="$work/source/mt7603u-arm64-kylin-v10-$release"
(cd "$source"; sha256sum -c SHA256SUMS)
cmp mt7603u.ko "$source/mt7603u.ko"
install -D -m 0644 "$source/mt7603u.ko" "$stage$dest"
for f in README.md BUILD_INFO KERNEL_RELEASE VERMAGIC FIRMWARE_SHA256; do
  install -m 0644 "$source/$f" "$stage$doc/$f"
done
printf '%s\n' "$revision" > "$stage$doc/KERNEL_PACKAGE_VERSION"
# Include corresponding source reference and the upstream declared license.
cat > "$stage$doc/copyright" <<EOF
Driver: MT7603U Linux WiFi driver, upstream qtopie/mt7603u.
Upstream declares GPLv2 in its README; see /usr/share/common-licenses/GPL-2.
Corresponding source: https://github.com/loverto/mt7603u/tree/$commit
Vendor firmware is not distributed in this package.
EOF
if [[ -f /usr/share/common-licenses/GPL-2 ]]; then
  install -m 0644 /usr/share/common-licenses/GPL-2 "$stage$doc/GPL-2"
fi
cat > "$stage/DEBIAN/control" <<EOF
Package: $package
Version: $version
Architecture: arm64
Maintainer: loverto <3992018+loverto@users.noreply.github.com>
Section: kernel
Priority: optional
Depends: kmod, linux-image-$release (= $revision) | linux-image-unsigned-$release (= $revision)
Homepage: https://github.com/loverto/mt7603u
Description: MT7603U USB WiFi kernel module for Kylin ARM64 $release
 Prebuilt driver candidate for the exact Kylin kernel revision $revision.
 Provides the mt7603u module, build provenance and firmware checksum.
 Authorized vendor firmware must be obtained separately.
 No automatic module loading, signing or security-policy changes.
EOF
# Generate maintainer scripts with the validated build target embedded.
# Shell code below is deliberately quoted: never interpolate arbitrary inputs
# into executable maintainer scripts.
for script in preinst postinst prerm postrm; do
  {
    printf '#!/bin/sh\nset -eu\n'
    printf "release='%s'\nrevision='%s'\npackage='%s'\ndest='%s'\ndoc='%s'\n" \
      "$release" "$revision" "$package" "$dest" "$doc"
    cat "scripts/arm64/deb/$script"
  } > "$stage/DEBIAN/$script"
  chmod 0755 "$stage/DEBIAN/$script"
  sh -n "$stage/DEBIAN/$script"
done
# Include standard dpkg payload hashes as well as the release SHA256.
(cd "$stage"; find lib usr -type f -print0 | sort -z | xargs -0 md5sum > DEBIAN/md5sums)
chmod 0644 "$stage/DEBIAN/control" "$stage/DEBIAN/md5sums"
mkdir -p dist
dpkg-deb --root-owner-group --build "$stage" "dist/$name"
# Verify the actual package contents rather than just trusting dpkg-deb's exit.
dpkg-deb --info "dist/$name"
test "$(dpkg-deb -f "dist/$name" Package)" = "$package"
test "$(dpkg-deb -f "dist/$name" Version)" = "$version"
test "$(dpkg-deb -f "dist/$name" Architecture)" = arm64
test "$(dpkg-deb -f "dist/$name" Depends)" = "kmod, linux-image-$release (= $revision) | linux-image-unsigned-$release (= $revision)"
mkdir "$work/verified"
dpkg-deb -R "dist/$name" "$work/verified"
cmp mt7603u.ko "$work/verified$dest"
test "$(cat "$work/verified$doc/KERNEL_PACKAGE_VERSION")" = "$revision"
(cd "$work/verified"; md5sum -c DEBIAN/md5sums)
for script in preinst postinst prerm postrm; do
  test -x "$work/verified/DEBIAN/$script"
  sh -n "$work/verified/DEBIAN/$script"
done
# The CI host is not running the target Kylin kernel. It must be refused.
# This is a negative guard test, not a claim of a real Kylin installation test.
if [[ "$(uname -r)" != "$release" ]]; then
  if "$work/verified/DEBIAN/preinst" install > "$work/rejection.log" 2>&1; then
    echo 'DEB preinst incorrectly accepted a mismatched running kernel' >&2
    exit 1
  fi
  grep -F 'Running kernel mismatch' "$work/rejection.log"
fi
(cd dist; sha256sum "$name" > "$name.sha256"; sha256sum -c "$name.sha256")
echo "Verified Kylin ARM64 DEB: dist/$name"
