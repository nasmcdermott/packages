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
Version:        6.8.6
Release:        1%{?dist}
Summary:        Plasma Bigscreen "dx" — TV session fork with extended device support
License:        GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-or-later
URL:            https://github.com/nasmcdermott/plasma-bigscreen-dx
Source0:        %{url}/archive/refs/tags/v6.8.6/%{name}-6.8.6.tar.gz

BuildRequires:  gcc-c++
BuildRequires:  cmake
BuildRequires:  extra-cmake-modules
BuildRequires:  kf6-rpm-macros
BuildRequires:  qt6-qtbase-devel
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  plasma-workspace-devel
BuildRequires:  bigscreen-ui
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
BuildRequires:  libplasma-devel
BuildRequires:  plasma-activities-devel
BuildRequires:  plasma-activities-stats-devel
BuildRequires:  kf6-kdnssd-devel
BuildRequires:  kf6-kitemmodels-devel
BuildRequires:  qt6-qtmultimedia-devel
BuildRequires:  qt6-qtwebengine-devel
BuildRequires:  qt6-qtwayland-devel
BuildRequires:  qcoro-qt6-devel
BuildRequires:  plasma-wayland-protocols-devel
BuildRequires:  wayland-devel
BuildRequires:  SDL3-devel
BuildRequires:  kdeconnect-kde
BuildRequires:  kf6-prison
# libcec is optional (pkg_check_modules without REQUIRED); add libcec-devel
# when CEC support is wanted in the RPM.

Requires:       plasma-workspace
Requires:       bigscreen-ui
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
%license LICENSES/
%doc README.md
%{_bindir}/plasma-bigscreen-wayland
%{_bindir}/plasma-bigscreen-common-env
%{_bindir}/plasma-bigscreen-envmanager
%{_bindir}/plasma-bigscreen-inputhandler
%{_bindir}/plasma-bigscreen-settings
%{_bindir}/plasma-bigscreen-swap-session
%{_bindir}/plasma-bigscreen-uvcviewer
%{_bindir}/plasma-bigscreen-webapp
%{_bindir}/plasma-bigscreen-linkredirector
%{_libdir}/qt6/plugins/
%{_libdir}/qt6/qml/org/kde/bigscreen/
%{_libdir}/udev/rules.d/40-uinput.rules
%{_datadir}/plasma/
%{_datadir}/wayland-sessions/plasma-bigscreen-wayland.desktop
%{_datadir}/dbus-1/interfaces/org.kde.biglauncher.xml
%{_datadir}/applications/kcm_mediacenter_*.desktop
%{_datadir}/applications/org.kde.plasma.bigscreen.*.desktop
%{_datadir}/applications/plasma-bigscreen-swap-session.desktop
%{_metainfodir}/org.kde.plasma.bigscreen.metainfo.xml
%{_datadir}/sounds/plasma-bigscreen/
%{_datadir}/locale/*/LC_MESSAGES/kcm_mediacenter_*.mo
%{_datadir}/locale/*/LC_MESSAGES/plasma-bigscreen-*.mo
%{_datadir}/locale/*/LC_MESSAGES/plasma_applet_org.kde.bigscreen*.mo
%{_datadir}/locale/*/LC_MESSAGES/plasma_org.kde.bigscreen*.mo
%{_datadir}/locale/*/LC_MESSAGES/plasma_lookandfeel_org.kde.plasma.bigscreen*.mo
%{_datadir}/locale/*/LC_MESSAGES/plasma_shell_org.kde.plasma.bigscreen*.mo

%changelog
* Sun Dec 20 2026 nasmcdermott <packages@nasmcdermott.invalid> - 0.1-1
- Skeleton packaging; not yet built by CI.
