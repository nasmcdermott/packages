# nasmcdermott/packages

Signed Fedora (RPM), Debian (APT) and Flatpak repositories for
[nasmcdermott's](https://github.com/nasmcdermott) apps, hosted on GitHub
Pages. One place for users of the Bigscreen TV image to add and get
everything.

| App | RPM | deb | Flatpak | Source |
|---|---|---|---|---|
| Nuvio HTPC | aggregated | aggregated | aggregated | release artifacts of `NuvioHTPC-Linux` (already built + gate-verified there) |
| bigscreen-software-center | built here | built here | built here | `bigscreen-software-center` tag |
| plasma-bigscreen-dx | planned (skeleton spec) | built here | no (it *is* the desktop session) | `plasma-bigscreen-dx` tag |
| bigscreen-ui | via dx (bundled) | built here | no (session library) | KDE `bigscreen-ui` master (KIRIGAMI/QML library DX depends on; not in Debian) |

## Layout

```
specs/        RPM spec files
debian/       debian/ trees for the APT build
flatpak/      Flatpak manifests
metainfo/     AppStream metainfo installed by the packages
scripts/      fetch-nuvio.sh, publish.sh
.github/      release workflow (build → publish → Pages deploy)
repo.json     site-wide URLs/names (single source of truth)
```

## What users run

```bash
# Fedora 45
dnf5 config-manager addrepo --from-repofile=https://nasmcdermott.github.io/packages/rpm/nasmcdermott.repo

# Debian/Ubuntu
sudo curl -fsSL https://nasmcdermott.github.io/packages/apt/KEY.gpg \
  -o /usr/share/keyrings/nasmcdermott.gpg
echo "deb [signed-by=/usr/share/keyrings/nasmcdermott.gpg] https://nasmcdermott.github.io/packages/apt stable main" \
  | sudo tee /etc/apt/sources.list.d/nasmcdermott.list >/dev/null
sudo apt update
# Flatpak
flatpak remote-add --if-not-exists nasmcdermott https://nasmcdermott.github.io/packages/flatpak/nasmcdermott.flatpakrepo
```

Because the bigscreen software center reads PackageKit repos and Flatpak
remotes, everything published here surfaces in its Sources screen
automatically once added on the TV.

## One-time setup

1. Create the repo signing key locally (no passphrase in CI is fine if the
   private key itself is a secret — preferred):

   ```bash
   gpg --quick-generate-key "nasmcdermott packages <packages@nasmcdermott.invalid>" rsa3072 sign never
   gpg --list-secret-keys                      # note the KEYID
   gpg --armor --export-secret-keys KEYID      # paste into GitHub secret GPG_PRIVATE_KEY
   gpg --armor --export KEYID > packages.gpg   # keep a backup
   ```

2. GitHub repo settings → Secrets: add `GPG_PRIVATE_KEY` (armored private
   key). Pages: enabled, deployed by the workflow (`deploy-pages`).

3. Push to GitHub as `nasmcdermott/packages`, enable Pages.

## Release flow

- **Nuvio**: tag a release in `NuvioHTPC-Linux` as usual, then run this
  repo's *Release packages* workflow with `nuvio_tag: vX.Y.Z`. The fetch job
  downloads the rpm/deb/flatpak artifacts and verifies `SHA256SUMS` before
  anything is staged — nothing is rebuilt or re-signed here except the repo
  metadata.
- **software center**: every publish builds the current `bigscreen-software-center`
  `master` commit as a `.deb` in a `debian:trixie` container and adds it to
  the signed APT repo. RPMs are built from tags by Fedora Copr through the
  `apps` job.
- **plasma-bigscreen-dx**: every publish builds the latest `plasma-bigscreen-dx`
  tag (`v*`) as a `.deb` in a Debian `sid` container — DX needs Qt ≥ 6.11 and
  Plasma ≥ 6.7, which trixie cannot provide — plus KDE's `bigscreen-ui` QML
  library (not packaged by Debian), and adds both to the same signed APT repo.
  The deb conflicts with / replaces Debian's own `plasma-bigscreen` and
  `qml6-module-org-kde-bigscreen` packages (sid ships both).
  `scripts/build-dx-deb.sh` relaxes `PROJECT_DEP_VERSION` to sid's Plasma and
  resolves QtWebEngine unversioned (Debian versions it by Chromium base).
- The publish job assembles `site/` — RPM repodata, signed `InRelease`, the
  OSTree flatpak repo — signs everything with the repo key, and deploys to
  Pages.

## Status / TODO

- [ ] dx RPM spec is a skeleton; CI job exists behind `enable_dx` but the
      BuildRequires list is unfinished — drive it from the first mock build.
      (The DX **deb** is live: `debian/plasma-bigscreen-dx/` +
      `scripts/build-dx-deb.sh`, built from tags against Debian sid.)
- [ ] Flatpak manifest for the software center: pin snapd-qt commit, and the
      metainfo path in `post-install` needs verifying against the flatpak
      build layout.
- [ ] Nuvio's own flatpak site (`iamSlokker/NuvioDesktop-Linux`) keeps
      publishing independently; once this repo is live, retire that remote
      and tell users to switch to `nasmcdermott`.
- [ ] RPM: add `appstream-builder` metadata for native packages so the
      software center shows icons/descriptions for RPM installs too.
