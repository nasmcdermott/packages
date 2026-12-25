#!/usr/bin/env bash
# Assemble and sign the nasmcdermott package site: RPM repo, APT repo, Flatpak repo.
#
#   publish.sh --stage DIR --pages DIR --gpg-key KEYID [--gpg-homedir DIR]
#
# stage layout (produced by fetch-nuvio.sh and the CI build jobs):
#   stage/rpm/*.rpm
#   stage/deb/*.deb
#   stage/flatpak/*.flatpak
#
# pages layout (deployed to GitHub Pages):
#   rpm/fedora/45/x86_64/   repodata + rpms
#   rpm/nasmcdermott.repo   dnf repo definition
#   rpm/KEY.gpg             armored public key
#   apt/                    pool/ + dists/stable/ (InRelease signed)
#   flatpak/repo/           OSTree repo (build-update-repo signed)
#   flatpak/nasmcdermott.flatpakrepo
#   SHA256SUMS
set -euo pipefail

die() { echo "publish.sh: $*" >&2; exit 1; }
note() { echo "==> $*"; }

STAGE=""
PAGES=""
KEY=""
GPG_HOMEDIR="${GPG_HOMEDIR:-}"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --stage) STAGE=$2; shift 2 ;;
        --pages) PAGES=$2; shift 2 ;;
        --gpg-key) KEY=$2; shift 2 ;;
        --gpg-homedir) GPG_HOMEDIR=$2; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[[ -n "$STAGE" && -n "$PAGES" && -n "$KEY" ]] || die "usage: publish.sh --stage DIR --pages DIR --gpg-key KEYID [--gpg-homedir DIR]"
[[ -d "$STAGE" ]] || die "stage dir not found: $STAGE"
mkdir -p "$PAGES"
STAGE=$(cd "$STAGE" && pwd)
PAGES=$(cd "$PAGES" && pwd)
if [[ -n "$GPG_HOMEDIR" ]]; then
    export GNUPGHOME="$GPG_HOMEDIR"
fi

CFG="$STAGE/repo.json"
[[ -f "$CFG" ]] || CFG=$(cd "$(dirname "$0")/.." && pwd)/repo.json

site_url=$(jq -r .site_url "$CFG")
rpm_dist=$(jq -r .rpm.dist "$CFG")
apt_suite=$(jq -r .apt.suite "$CFG")
apt_component=$(jq -r .apt.component "$CFG")
apt_origin=$(jq -r .apt.origin "$CFG")
apt_codename=$(jq -r .apt.codename "$CFG")
apt_arch=$(jq -r '.apt.architectures[0]' "$CFG")
fp_dir=$(jq -r .flatpak.dir "$CFG")
fp_repo_dir=$(jq -r .flatpak.repo_dir "$CFG")
fp_repo_file=$(jq -r .flatpak.repo_file "$CFG")
fp_key_file=$(jq -r .flatpak.key_file "$CFG")
fp_title=$(jq -r .flatpak.title "$CFG")

gpg() { if [[ -n "$GPG_HOMEDIR" ]]; then command gpg --homedir "$GPG_HOMEDIR" "$@"; else command gpg "$@"; fi }

for tool in jq gpg sha256sum; do command -v "$tool" >/dev/null || die "$tool is required"; done

# ---------------------------------------------------------------- RPM
rpm_dir="$PAGES/rpm/$rpm_dist/x86_64"
if compgen -G "$STAGE/rpm/*.rpm" >/dev/null; then
    note "Publishing RPMs"
    for tool in createrepo_c rpmsign; do command -v "$tool" >/dev/null || die "$tool is required for the RPM repo"; done
    mkdir -p "$rpm_dir"
    cp -f "$STAGE"/rpm/*.rpm "$rpm_dir/"
    for package in "$rpm_dir"/*.rpm; do
        note "  sign $(basename "$package")"
        rpmsign --define "__gpg $(type -P gpg)" --define "_gpg_name $KEY" --addsign "$package"
    done
    createrepo_c --update --checksum sha256 "$rpm_dir"
    ( cd "$rpm_dir/repodata" && gpg --yes --detach-sign --armor repomd.xml )
    gpg --yes --armor --export "$KEY" > "$PAGES/rpm/KEY.gpg"
    cat > "$PAGES/rpm/nasmcdermott.repo" <<EOF
[nasmcdermott]
name=Nasmcdermott packages
baseurl=$site_url/rpm/$rpm_dist/\$basearch
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=$site_url/rpm/KEY.gpg
EOF
else
    note "No RPMs staged; skipping RPM repo"
fi

# ---------------------------------------------------------------- APT
if compgen -G "$STAGE/deb/*.deb" >/dev/null; then
    note "Publishing APT repo"
    for tool in apt-ftparchive; do command -v "$tool" >/dev/null || die "$tool is required for the APT repo"; done
    mkdir -p "$PAGES/apt/pool/main" "$PAGES/apt/dists/$apt_suite/main/binary-$apt_arch"
    cp -f "$STAGE"/deb/*.deb "$PAGES/apt/pool/main/"
    (
        cd "$PAGES/apt"
        apt-ftparchive packages pool > "dists/$apt_suite/main/binary-$apt_arch/Packages"
        gzip -9n -k -f "dists/$apt_suite/main/binary-$apt_arch/Packages"
        release_tmp=$(mktemp)
        {
            printf 'Origin: %s\nLabel: %s\nSuite: %s\nCodename: %s\nArchitectures: %s\nComponents: %s\nDate: %s\n' \
                "$apt_origin" "$apt_origin" "$apt_suite" "$apt_codename" "$apt_arch" "$apt_component" "$(date -R)"
            (
                cd "dists/$apt_suite"
                apt-ftparchive release \
                    -o "APT::FTPArchive::Release::Origin=$apt_origin" \
                    -o "APT::FTPArchive::Release::Suite=$apt_suite" \
                    -o "APT::FTPArchive::Release::Codename=$apt_codename" \
                    -o "APT::FTPArchive::Release::Architectures=$apt_arch" \
                    -o "APT::FTPArchive::Release::Components=$apt_component" \
                    .
            ) | grep -A1000 '^MD5Sum:'
        } > "$release_tmp"
        mv "$release_tmp" "dists/$apt_suite/Release"
        gpg --yes --batch --clearsign -o "dists/$apt_suite/InRelease" "dists/$apt_suite/Release"
        gpg --yes --batch --armor --detach-sign -o "dists/$apt_suite/Release.gpg" "dists/$apt_suite/Release"
        # Binary (dearmored) export — what signed-by=/usr/share/keyrings expects.
        gpg --yes --batch --export "$KEY" > "$PAGES/apt/KEY.gpg"
    )
else
    note "No debs staged; skipping APT repo"
fi

# ---------------------------------------------------------------- Flatpak
shopt -s nullglob
bundles=("$STAGE"/flatpak/*.flatpak)
if [[ ${#bundles[@]} -gt 0 || -d "$PAGES/$fp_repo_dir" ]]; then
    note "Publishing Flatpak repo"
    command -v flatpak >/dev/null || die "flatpak is required for the Flatpak repo"
    mkdir -p "$PAGES/$fp_repo_dir" "$PAGES/$fp_dir"
    # build-import-bundle needs an existing OSTree repo; create one on first run.
    [[ -f "$PAGES/$fp_repo_dir/config" ]] || ostree init --repo="$PAGES/$fp_repo_dir" --mode=archive-z2
    for bundle in "${bundles[@]}"; do
        note "  import $(basename "$bundle")"
        flatpak build-import-bundle "$PAGES/$fp_repo_dir" "$bundle"
    done
    flatpak build-update-repo --gpg-sign="$KEY" --prune --title="$fp_title" "$PAGES/$fp_repo_dir"
    gpg --yes --armor --export "$KEY" > "$PAGES/$fp_dir/$fp_key_file"
    {
        echo "[Flatpak Repo]"
        echo "Title=$fp_title"
        echo "Url=$site_url/$fp_repo_dir"
        echo "GPGKey=$(gpg --armor --export "$KEY" | base64 -w0)"
        echo "Homepage=https://github.com/$(jq -r .nuvio.github_repo "$CFG")"
    } > "$PAGES/$fp_dir/$fp_repo_file"
else
    note "No flatpak bundles staged and no existing repo; skipping Flatpak repo"
fi

# ---------------------------------------------------------------- Checksums
note "Writing SHA256SUMS"
(
    cd "$PAGES"
    find . -type f \( -name '*.rpm' -o -name '*.deb' -o -name '*.flatpak' \
        -o -name repomd.xml -o -name InRelease -o -name Release -o -name '*.flatpakrepo' \) -print0 \
        | sort -z | xargs -0 sha256sum > SHA256SUMS
)

note "Done. Site tree:"
du -sh "$PAGES"/rpm "$PAGES"/apt "$PAGES"/flatpak 2>/dev/null || true
