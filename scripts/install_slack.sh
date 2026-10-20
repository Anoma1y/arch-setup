#!/usr/bin/env bash
#
# Install Slack Desktop on Arch Linux from the official .deb package.
# No AUR/snap/flatpak: the .deb is repackaged into a native pacman package
# via a locally generated PKGBUILD, so pacman tracks every installed file.
#
# Directory layout:
#   ~/tmp/slack-build.XXXXXX  temporary build dir (.deb, src/, pkg/), removed on exit
#   ~/Programs                resulting package: slack-desktop-<ver>-1-x86_64.pkg.tar.zst
#
# Dependencies are NOT installed automatically: missing ones are reported
# and the script exits.
#
# Usage:
#   ./install-slack.sh [version]                # default: 4.52.178
#   SLACK_SHA256=<hash> ./install-slack.sh      # with checksum verification
#
# Uninstall:
#   sudo pacman -Rns slack-desktop

set -euo pipefail

readonly VERSION="${1:-4.52.178}"
readonly SHA256="${SLACK_SHA256:-SKIP}"
readonly TMP_ROOT="${HOME}/tmp"
readonly OUT_DIR="${HOME}/Programs"

# Runtime dependencies. Single source of truth: used by the check and the PKGBUILD.
readonly DEPENDS=(gtk3 nss alsa-lib libxss libxtst libsecret libnotify xdg-utils mesa libdrm)

die() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }
log() { printf '\033[1;32m==>\033[0m %s\n' "$*"; }

# --- Environment checks ------------------------------------------------------
[[ ${EUID} -ne 0 ]] || die "do not run as root: makepkg refuses to (sudo is requested when needed)."
command -v pacman >/dev/null 2>&1 || die "pacman not found. Is this Arch Linux?"
[[ $(uname -m) == "x86_64" ]] || die "Slack for Linux is only available for x86_64."
[[ ${VERSION} =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "invalid version: '${VERSION}'."

# --- Dependency check (report only, never install) ---------------------------
log "Checking dependencies"
missing=()
command -v fakeroot >/dev/null 2>&1 || missing+=(fakeroot)
# pacman -T prints only unsatisfied dependencies (exit code 127 if any).
while IFS= read -r dep; do
  [[ -n ${dep} ]] && missing+=("${dep}")
done < <(pacman -T "${DEPENDS[@]}" || true)

if (( ${#missing[@]} > 0 )); then
  printf '\033[1;31mMissing dependencies:\033[0m\n' >&2
  printf '  - %s\n' "${missing[@]}" >&2
  printf '\nInstall them with:\n  sudo pacman -S --needed %s\n' "${missing[*]}" >&2
  exit 1
fi

# --- Directories -------------------------------------------------------------
mkdir -p "${TMP_ROOT}" "${OUT_DIR}"
workdir="$(mktemp -d "${TMP_ROOT}/slack-build.XXXXXX")"
trap 'rm -rf -- "${workdir}"' EXIT

# --- Generate PKGBUILD -------------------------------------------------------
# PKGBUILD variables are escaped (\$); only VERSION, SHA256 and DEPENDS are substituted.
cat > "${workdir}/PKGBUILD" <<EOF
pkgname=slack-desktop
pkgver=${VERSION}
pkgrel=1
pkgdesc="Slack Desktop (repackaged from the official .deb)"
arch=('x86_64')
url="https://slack.com/downloads/linux"
license=('custom')
depends=(${DEPENDS[*]})
optdepends=('libappindicator-gtk3: tray icon support'
            'org.freedesktop.secrets: credential storage (gnome-keyring, kwallet, etc.)')
options=('!strip' '!debug')
source=("https://downloads.slack-edge.com/desktop-releases/linux/x64/\${pkgver}/slack-desktop-\${pkgver}-amd64.deb")
sha256sums=('${SHA256}')

package() {
  # makepkg has already unpacked the .deb (an ar archive) into \$srcdir.
  bsdtar -xf data.tar.* -C "\${pkgdir}"

  # Cron job and configs for Slack's apt repository are useless on Arch.
  rm -rf "\${pkgdir}/etc"

  # Put the license where Arch expects it.
  if [[ -f "\${pkgdir}/usr/lib/slack/LICENSE" ]]; then
    install -Dm644 "\${pkgdir}/usr/lib/slack/LICENSE" \\
      "\${pkgdir}/usr/share/licenses/\${pkgname}/LICENSE"
  fi
}
EOF

# --- Build and install -------------------------------------------------------
# Environment variables override makepkg.conf:
#   SRCDEST/BUILDDIR -> temp dir in ~/tmp, PKGDEST -> ~/Programs.
cd "${workdir}"
log "Building slack-desktop ${VERSION}"
PKGDEST="${OUT_DIR}" SRCDEST="${workdir}" BUILDDIR="${workdir}" \
  makepkg --install --force

log "Done. Package saved to ${OUT_DIR}. Run: slack"

