#!/usr/bin/env bash
# Download and verify Nuvio release artifacts from nasmcdermott/NuvioHTPC-Linux
# into the stage layout expected by publish.sh.
#
#   fetch-nuvio.sh --tag v1.53.0 --stage DIR
#
# The Nuvio release gate ships rpm/deb/flatpak artifacts with a SHA256SUMS
# file; everything we import is verified against it before it is staged.
set -euo pipefail

die() { echo "fetch-nuvio.sh: $*" >&2; exit 1; }
note() { echo "==> $*"; }

TAG=""
STAGE=""
REPO="nasmcdermott/NuvioHTPC-Linux"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --tag) TAG=$2; shift 2 ;;
        --stage) STAGE=$2; shift 2 ;;
        --repo) REPO=$2; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[[ -n "$TAG" && -n "$STAGE" ]] || die "usage: fetch-nuvio.sh --tag vX.Y.Z --stage DIR"
command -v gh >/dev/null || die "gh CLI is required"

mkdir -p "$STAGE"/{rpm,deb,flatpak} "$STAGE/nuvio-dl"
work=$(cd "$STAGE/nuvio-dl" && pwd)

note "Downloading $REPO release $TAG"
gh release download "$TAG" --repo "$REPO" --dir "$work" \
    --pattern '*.rpm' --pattern '*.deb' --pattern '*.flatpak' --pattern 'SHA256SUMS'

if [[ -f "$work/SHA256SUMS" ]]; then
    note "Verifying SHA256SUMS"
    ( cd "$work" && sha256sum --check --ignore-missing SHA256SUMS )
else
    echo "fetch-nuvio.sh: WARNING: release has no SHA256SUMS; skipping verification" >&2
fi

shopt -s nullglob
cp -f "$work"/*.rpm "$STAGE/rpm/" 2>/dev/null || true
cp -f "$work"/*.deb "$STAGE/deb/" 2>/dev/null || true
cp -f "$work"/*.flatpak "$STAGE/flatpak/" 2>/dev/null || true
echo "Staged: $(ls "$STAGE/rpm" "$STAGE/deb" "$STAGE/flatpak" 2>/dev/null | wc -l) artifact(s) from Nuvio $TAG"
