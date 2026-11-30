# MT7603U ARM64 build candidates

This fork adds a native ARM64 build path for the C + Rust MT7603U driver.
The existing x86_64 build is unchanged. Device IDs: 0e8d:760c and 0e8d:7603.
Upstream declares GPLv2 for the driver in its README; the source commit is recorded
in BUILD_INFO. This is a compile-tested candidate, NOT a hardware-tested or
Kylin-certified driver. Do not install it on restricted systems without approval.

## Installation on an authorized test machine

1. Verify the archive checksum and extract it.
2. Run `bash check.sh` to check the exact kernel release, architecture and hashes.
3. Obtain the reference firmware from an authorized source. The upstream project
   uses `harness/fixtures/mt7603u_e2.bin`; its expected SHA-256 is in
   FIRMWARE_SHA256. The vendor firmware is not redistributed in this package
   because separate distribution terms have not been established.
4. Run `sudo bash install.sh /absolute/path/to/mt7603u_e2.bin`.
5. If approved, load via `sudo modprobe mt7603u`; check `iw dev` and system logs.
6. Remove with `sudo bash uninstall.sh`; shared firmware is retained.

## Native Kylin DEB installation (preferred)

The exact Kylin build also publishes an arm64 DEB and its SHA-256 checksum.
On an authorized Kylin test machine, first confirm the running kernel release
and installed kernel image package revision match BUILD_INFO. Verify the
downloaded package checksum, then use:

    sudo dpkg -i mt7603u-kylin-5.4.18-53-generic_*_arm64.deb

The package declares kmod and exact kernel-image revision dependencies. Its
preinst checks ARM64, the running kernel, the installed image revision,
and refuses to overwrite an unmanaged or currently loaded driver.
It installs the module under /lib/modules/5.4.18-53-generic/updates/,
records build metadata under /usr/share/doc/mt7603u-kylin-5.4.18-53-generic/,
and refreshes module dependencies with depmod. It does not load the module,
install proprietary firmware or modify any security policy. Obtain the
authorized reference firmware separately and check FIRMWARE_SHA256 before
using it. If firmware is missing or differs, the installer reports a warning.
Remove through the package manager after arranging safe authorized unloading:

    sudo dpkg -r mt7603u-kylin-5.4.18-53-generic

Firmware is retained. Do not mix the manual TAR.GZ installer and DEB for the
same module. CI verifies DEB metadata, extracted module bytes, payload hashes,
maintainer script syntax and rejection of the wrong running kernel.
Actual install/load and hardware testing on Kylin remain separate.

## CI environment

The workflow uses native ARM64 GitHub-hosted Ubuntu runners, with openEuler
22.03 LTS SP4 and Ubuntu 24.04 containers for their respective kernel development
trees. The openEuler build is pinned to the original SP4 kernel-devel RPM
5.10.0-216.0.0.115.oe2203sp4.aarch64, using only signed release repositories
OS and everything, not the moving update repository. This is a historical
ABI build target, not a recommendation to deploy that OS or kernel.
The runner's own kernel release is not the target. Both builds are independent.
When one build fails, successfully checked artifacts may still be published as
an explicitly partial prerelease; the workflow remains failed until both pass.

## Kylin-specific builds

Generic openEuler 22.03 LTS SP4 (5.10) and Ubuntu 24.04 (6.8) modules are not universal ARM64 modules. Even
identical release strings do not guarantee matching ABI, config, symbol CRCs
or signature policy. For a Kylin-specific build use its exact prepared ARM64
kernel headers/build tree, including Module.symvers, and the matching compiler.
For the 5.4.18-53-generic target, the separate Kylin ARM64 workflow obtains
paired header packages from the vendor's signed APT index, using the vendor's
HTTPS keyring package as the bootstrap trust anchor. The package resolver reads
package indexes directly, so directory listings are not required. It checks the
signed Release, the SHA256 and size of each Packages index, and the SHA256,
size, architecture and exact matched revision of each header .deb. The auto
mode searches the official 10.1/10.0 and historical update suites. An explicitly
requested package revision restricts all candidates. To independently pin the
vendor keyring package, set KYLIN_KEYRING_SHA256. Alternatively a maintainer
can provide the trusted **public** vendor keyring via KYLIN_PUBLIC_KEYRING_BASE64
(repository variable, never a private key), or KYLIN_PUBLIC_KEYRING_FILE when
running the resolver locally. Use an approved vendor installation medium or
an authorized Kylin installation for this public keyring. Neither unsigned
packages nor Ubuntu headers are accepted for the Kylin build. If the official
archive remains unavailable, exact acquisition fails and must not publish a
Kylin candidate. The signed 10.1-2303-updates index has provided both
5.4.18-53.42 header packages in CI and is preferred in automatic discovery.
Vendor .deb files are extracted into separate staging directories; only the
two verified /usr/src header trees are installed into the disposable compiler
container. Never extract those packages directly into the container root.
The parallel Ubuntu 5.4 API regression artifact is not a Kylin driver.

For an authorized ARM64 build host with the exact vendor headers installed,
install Rust 1.90.0 with aarch64-unknown-none-softfloat and the matching compiler:

    KDIR=/path/to/exact/kernel/build bash scripts/arm64/build-kylin.sh

The diagnostic output includes the header release and compiler information;
BUILD_INFO records the symbol-version and configuration hashes. Match the
installed kernel package revision as well as uname -r. Vendor header packages
and internal diagnostic logs are never uploaded by this workflow.

No automatic MOK enrollment, signature bypass, USB-policy modification or
network configuration changes are performed. Physical hardware operation,
suspend/resume and stability require separate validation.
