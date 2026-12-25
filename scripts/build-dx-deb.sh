#!/usr/bin/env bash
# Build plasma-bigscreen-dx from a source tag as a Debian package inside a
# Debian container and stage it for publish.sh.
#
#   build-dx-deb.sh --tag vX.Y.Z --stage DIR
#
# Uses debian:sid (not trixie): DX floors Qt >= 6.11 / Plasma >= 6.7.90 and
# sid currently carries Qt 6.11, Plasma 6.7.4 and the bigscreen QML module.
# PROJECT_DEP_VERSION is relaxed from 6.7.90 to the sid Plasma version and
# QtWebEngine is resolved unversioned (Debian versions QtWebEngine by its
# Chromium base, 6.140.x, which fails a plain ">= 6.11" component check).
set -euo pipefail

die() { echo "build-dx-deb.sh: $*" >&2; exit 1; }
note() { echo "==> $*"; }

TAG=""
STAGE=""
REPO_URL="https://github.com/nasmcdermott/plasma-bigscreen-dx.git"
CONTAINER_IMAGE="${DX_DEB_IMAGE:-debian:sid}"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --tag) TAG=$2; shift 2 ;;
        --stage) STAGE=$2; shift 2 ;;
        --repo-url) REPO_URL=$2; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[[ -n "$TAG" && -n "$STAGE" ]] || die "usage: build-dx-deb.sh --tag vX.Y.Z --stage DIR"

ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENGINE="${CONTAINER_ENGINE:-docker}"
command -v "$ENGINE" >/dev/null || die "$ENGINE is required"
command -v git >/dev/null || die "git is required"

VERSION=${TAG#v}
[[ "$VERSION" != "$TAG" ]] || die "tag must look like vX.Y.Z, got: $TAG"

WORK=$(mktemp -d)
MOUNT_SUFFIX=""
[[ "$(basename "$ENGINE")" == *podman* ]] && MOUNT_SUFFIX=":Z"
cleanup() {
    if ! rm -rf "$WORK" 2>/dev/null; then
        "$ENGINE" run --rm -v "$WORK:/work${MOUNT_SUFFIX}" "$CONTAINER_IMAGE" \
            find /work -mindepth 1 -delete >/dev/null 2>&1 || true
        rm -rf "$WORK" 2>/dev/null || true
    fi
}
trap cleanup EXIT

SRC="$WORK/src"
git clone --quiet --filter=blob:none --no-checkout "$REPO_URL" "$SRC"
git -C "$SRC" checkout --quiet --detach "$TAG"

# KDE bigscreen-ui (org.kde.bigscreen.ui QML module) — not packaged by Debian.
BSUI="$WORK/bigscreen-ui"
git clone --quiet --depth 1 https://github.com/KDE/bigscreen-ui.git "$BSUI"
mkdir -p "$BSUI/debian"
cp -a "$ROOT/debian/bigscreen-ui/." "$BSUI/debian/"
BSUI_VERSION=$(sed -n '1s/^[^(]*(\([^)]*\)).*/\1/p' "$BSUI/debian/changelog")

mkdir -p "$SRC/debian"
cp -a "$ROOT/debian/plasma-bigscreen-dx/." "$SRC/debian/"

# Relax the upstream Plasma dependency floor to what Debian sid provides.
sed -i 's/set(PROJECT_DEP_VERSION "6\.7\.90")/set(PROJECT_DEP_VERSION "6.7.4")/' \
    "$SRC/CMakeLists.txt"
grep -q 'set(PROJECT_DEP_VERSION "6.7.4")' "$SRC/CMakeLists.txt" \
    || die "PROJECT_DEP_VERSION relax failed; upstream changed CMakeLists.txt"

# Resolve QtWebEngine unversioned: Debian's QtWebEngine (6.140.x) is versioned
# by Chromium base and fails find_package(Qt6 >= 6.11 COMPONENTS WebEngine*).
perl -0pi -e 's/    Multimedia\n    WebEngineCore\n    WebEngineQuick\n    WaylandClient\n\)/    Multimedia\n    WaylandClient\n)\nfind_package(Qt6 CONFIG REQUIRED COMPONENTS WebEngineCore WebEngineQuick)/' \
    "$SRC/CMakeLists.txt"
grep -q 'find_package(Qt6 CONFIG REQUIRED COMPONENTS WebEngineCore WebEngineQuick)' \
    "$SRC/CMakeLists.txt" || die "QtWebEngine relax failed; upstream changed CMakeLists.txt"

VERSION_DEB="${VERSION}-1"
sed -i "1s/([^)]*)/(${VERSION_DEB})/" "$SRC/debian/changelog"

note "Building plasma-bigscreen-dx $VERSION_DEB from tag $TAG (with bigscreen-ui $BSUI_VERSION)"
# Cap container memory so a spike kills a compiler process inside the
# container (build fails, logs survive) instead of the OOM killer reaping the
# runner agent and taking the whole CI VM down.
set +e
"$ENGINE" run --rm \
    --memory=15g --memory-swap=23g --cpus=3 \
    -v "$WORK:/work${MOUNT_SUFFIX}" \
    -w /work "$CONTAINER_IMAGE" bash -c '
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends \
    build-essential cmake extra-cmake-modules pkgconf \
    qt6-base-dev qt6-declarative-dev qt6-multimedia-dev \
    qt6-webengine-dev qt6-wayland-dev \
    libkf6config-dev libkf6coreaddons-dev libkf6dbusaddons-dev \
    libkf6dnssd-dev libkf6globalaccel-dev libkf6i18n-dev \
    libkf6iconthemes-dev libkf6jobwidgets-dev libkf6kcmutils-dev \
    libkirigami-dev libkf6kio-dev libkf6notifications-dev \
    libkf6package-dev libkf6service-dev libkf6solid-dev libkf6svg-dev \
    libkf6colorscheme-dev libkf6windowsystem-dev libkscreen-dev libplasma-dev \
    libplasmaactivities-dev libplasmaactivitiesstats-dev \
    plasma-workspace-dev qcoro-qt6-dev plasma-wayland-protocols \
    libwayland-dev wayland-protocols libsdl3-dev libcec-dev \
    qml6-module-org-kde-kirigami qml6-module-org-kde-coreaddons \
    qml6-module-org-kde-kdeconnect qml6-module-org-kde-prison \
    debhelper dpkg-dev fakeroot >/dev/null

# bigscreen-ui first: plasma-bigscreen-dx depends on it.
cd /work/bigscreen-ui
# -j2 + no doc/kirigami-heavy parallelism: GitHub hosted runners have 16 GB
# RAM and the OOM killer (rc=137) hits -j$(nproc) DX builds. dh_dwz/dh_strip
# on the ~1000-file payload also spike memory; skip dwz.
export DEB_BUILD_OPTIONS="nocheck nodwz nostrip"
dpkg-buildpackage -us -uc -b -j2 >/work/build-bsui.log 2>&1 &
BSUI_PID=$!
while kill -0 $BSUI_PID 2>/dev/null; do date '+heartbeat %H:%M:%S'; sleep 60; done
wait $BSUI_PID
rc_bsui=$?
echo "BSUI_RC=$rc_bsui"
[ "$rc_bsui" -eq 0 ] || { tail -40 /work/build-bsui.log; exit "$rc_bsui"; }

cd /work/src
dpkg -i /work/bigscreen-ui_*.deb >/dev/null
dpkg-buildpackage -us -uc -b -j2 >/work/build.log 2>&1 &
DX_PID=$!
while kill -0 $DX_PID 2>/dev/null; do date '+heartbeat %H:%M:%S'; sleep 60; done
wait $DX_PID
rc=$?
echo "DX_RC=$rc"
exit "$rc"
'
rc=$?
set -e
if [[ $rc -ne 0 ]]; then
    mkdir -p "$STAGE/logs"
    cp -f "$WORK"/build*.log "$STAGE/logs/" 2>/dev/null || true
    tail -100 "$WORK/build.log" 2>/dev/null || true
    die "dpkg-buildpackage failed (rc=$rc)"
fi

DEB="$WORK/plasma-bigscreen-dx_${VERSION_DEB}_amd64.deb"
[[ -f "$DEB" ]] || die "expected package not found: $DEB"
mkdir -p "$STAGE/deb"
cp -f "$DEB" "$STAGE/deb/"
BSUI_DEB="$WORK/bigscreen-ui_${BSUI_VERSION}_amd64.deb"
[[ -f "$BSUI_DEB" ]] || die "expected bigscreen-ui package not found: $BSUI_DEB"
cp -f "$BSUI_DEB" "$STAGE/deb/"
note "Staged $(basename "$DEB") and $(basename "$BSUI_DEB")"
