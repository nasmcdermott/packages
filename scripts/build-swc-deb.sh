#!/usr/bin/env bash
# Build bigscreen-software-center from a source commit as a Debian package
# inside a Debian 13 (trixie) container and stage it for publish.sh.
#
#   build-swc-deb.sh --commit SHA --stage DIR
set -euo pipefail

die() { echo "build-swc-deb.sh: $*" >&2; exit 1; }
note() { echo "==> $*"; }

COMMIT=""
STAGE=""
REPO_URL="https://github.com/nasmcdermott/bigscreen-software-center.git"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --commit) COMMIT=$2; shift 2 ;;
        --stage) STAGE=$2; shift 2 ;;
        --repo-url) REPO_URL=$2; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[[ -n "$COMMIT" && -n "$STAGE" ]] || die "usage: build-swc-deb.sh --commit SHA --stage DIR"

ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENGINE="${CONTAINER_ENGINE:-docker}"
command -v "$ENGINE" >/dev/null || die "$ENGINE is required"
command -v git >/dev/null || die "git is required"

WORK=$(mktemp -d)
MOUNT_SUFFIX=""
[[ "$(basename "$ENGINE")" == *podman* ]] && MOUNT_SUFFIX=":Z"
cleanup() {
    if ! rm -rf "$WORK" 2>/dev/null; then
        "$ENGINE" run --rm -v "$WORK:/work${MOUNT_SUFFIX}" debian:trixie \
            find /work -mindepth 1 -delete >/dev/null 2>&1 || true
        rm -rf "$WORK" 2>/dev/null || true
    fi
}
trap cleanup EXIT

SRC="$WORK/src"
git clone --quiet --filter=blob:none --no-checkout "$REPO_URL" "$SRC"
git -C "$SRC" checkout --quiet --detach "$COMMIT"
SHORT=$(git -C "$SRC" rev-parse --short=12 HEAD)

mkdir -p "$SRC/debian"
cp -a "$ROOT/debian/bigscreen-software-center/." "$SRC/debian/"
cp -a "$ROOT/metainfo" "$SRC/metainfo"

BASE_VERSION=$(sed -n '1s/^[^(]*(\([^)]*\)).*/\1/p' "$SRC/debian/changelog")
BASE_VERSION=${BASE_VERSION%-*}
VERSION="${BASE_VERSION}+git.${SHORT}-1"
sed -i "1s/([^)]*)/(${VERSION})/" "$SRC/debian/changelog"

note "Building bigscreen-software-center $VERSION from $SHORT"
set +e
"$ENGINE" run --rm \
    -v "$WORK:/work${MOUNT_SUFFIX}" \
    -w /work/src debian:trixie bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    build-essential cmake extra-cmake-modules pkgconf \
    qt6-base-dev qt6-declarative-dev libkf6newstuff-dev libflatpak-dev \
    libfwupd-dev libsnapd-qt-dev libappstreamqt-dev libpackagekitqt6-dev \
    debhelper dpkg-dev fakeroot >/dev/null
rc=0
dpkg-buildpackage -us -uc -b -j"$(nproc)" >/work/build.log 2>&1 || rc=$?
exit "$rc"
'
rc=$?
set -e
if [[ $rc -ne 0 ]]; then
    tail -100 "$WORK/build.log" 2>/dev/null || true
    die "dpkg-buildpackage failed (rc=$rc)"
fi

DEB="$WORK/bigscreen-software-center_${VERSION}_amd64.deb"
[[ -f "$DEB" ]] || die "expected package not found: $DEB"
mkdir -p "$STAGE/deb"
cp -f "$DEB" "$STAGE/deb/"
note "Staged $(basename "$DEB")"
