# plasma-bigscreen-dx — EXPERIMENTAL packaging.
#
# This is a Plasma Bigscreen session fork: containments, kcms, kded module,
# lookandfeel, inputhandler, envmanager. It builds like a Plasma workspace
# component (cmake_kf6) but its runtime dependency set is essentially
# plasma-workspace. Status: spec skeleton only — no CI job builds this yet
# (see .github/workflows/release.yml, job gated behind enable_dx).
#
# Before enabling:
#   * inventory runtime Requires against plasma-workspace's own spec
#   * decide conflicts/provides vs Fedora's plasma-bigscreen package
#   * confirm the lookandfeel/kpackage dirs land in the right /usr/share
Name:           plasma-bigscreen-dx
Version:        6.8.4
Release:        1%{?dist}
Summary:        Plasma Bigscreen "dx" — TV session fork with extended device support
License:        GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-or-later
URL:            https://github.com/nasmcdermott/plasma-bigscreen-dx
Source0:        %{url}/archive/refs/tags/v%{version}/%{name}-%{version}.tar.gz

BuildRequires:  gcc-c++
BuildRequires:  cmake
BuildRequires:  extra-cmake-modules
BuildRequires:  kf6-rpm-macros
BuildRequires:  qt6-qtbase-devel
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  plasma-workspace-devel
BuildRequires:  kf6-bluez-qt-devel
BuildRequires:  kf6-kconfig-devel
BuildRequires:  kf6-kcolorscheme-devel
BuildRequires:  kf6-ki18n-devel
BuildRequires:  kf6-kirigami-devel
BuildRequires:  kf6-kcmutils-devel
BuildRequires:  kf6-kglobalaccel-devel
BuildRequires:  kf6-knotifications-devel
BuildRequires:  kf6-kio-devel
BuildRequires:  kf6-kwindowsystem-devel
BuildRequires:  kf6-ksvg-devel
BuildRequires:  kf6-kdbusaddons-devel
BuildRequires:  kf6-kiconthemes-devel
BuildRequires:  libkscreen-devel
# TODO(dx): further BuildRequires may surface after configure passes
# (SDL3 for inputhandler, libcec, plasma libs). Drive from next build.

Requires:       plasma-workspace
Requires:       plasma-bigscreen-libs
Conflicts:      plasma-bigscreen < 6.0

%description
A fork of KDE Plasma Bigscreen carrying TV-oriented patches: an extended
settings app, input handler with SDL3 gamepad and libcec remote support,
webapps kcm, link redirector, and a custom look-and-feel. Intended for the
maintainer's own Fedora-based TV image.

%prep
%autosetup -p1

%build
%cmake_kf6
%cmake_build

%install
%cmake_install

%files
# TODO(dx): finalize after first successful build; this is a placeholder
# tracking the standard Plasma install layout.
%license LICENSES/
%{_bindir}/
%{_libdir}/qt6/qml/
%{_datadir}/plasma/
%{_datadir}/kpackage/
%{_datadir}/kservices6/
%{_libdir}/kde6/
%{_datadir}/applications/
%{_metainfodir}/

%changelog
* Sun Dec 20 2026 nasmcdermott <packages@nasmcdermott.invalid> - 0.1-1
- Skeleton packaging; not yet built by CI.
