# bigscreen-software-center — built from source against Fedora 45.
# Consumed by publish.sh; built by the build-swc CI job (mock/fedora:45).
#
# NOTE: install targets referenced here are current as of the repo state on
# 2026-12; if upstream CMakeLists.txt install() targets change, update %files.
Name:           bigscreen-software-center
Version:        0.1.0
Release:        1%{?dist}
Summary:        TV / remote-first software center for KDE Plasma Bigscreen
License:        GPL-3.0-only
URL:            https://github.com/nasmcdermott/bigscreen-software-center
Source0:        %{url}/archive/refs/tags/v%{version}-alpha.1/%{name}-%{version}-alpha.1.tar.gz
# Metainfo lives in the packages repo so the software center repo stays clean.
Source1:        https://raw.githubusercontent.com/nasmcdermott/packages/master/metainfo/io.github.nasmcdermott.BigscreenSoftwareCenter.metainfo.xml

BuildRequires:  gcc-c++
BuildRequires:  cmake
BuildRequires:  extra-cmake-modules >= 6.14
BuildRequires:  kf6-rpm-macros
BuildRequires:  qt6-qtbase-devel
BuildRequires:  qt6-qtdeclarative-devel
BuildRequires:  kf6-knewstuff-devel
BuildRequires:  pkgconfig(flatpak)
BuildRequires:  pkgconfig(fwupd)
BuildRequires:  pkgconfig(rpm)
BuildRequires:  appstream-qt-devel
BuildRequires:  pkgconfig(packagekitqt6)
BuildRequires:  snapd-qt-devel
Requires:       packagekit
Requires:       flatpak
Recommends:     fwupd
# snapd is optional at runtime: the Snap Store page degrades gracefully.
Suggests:       snapd

%description
A TV / remote-first software center for Linux running KDE Plasma Bigscreen.
Backends match KDE desktop Discover's coverage: native packages through
PackageKit, Flatpak through libflatpak, Snap through snapd-qt, firmware
updates through fwupd, and community content through KNewStuff. Every screen
is operable with a remote's arrow keys / d-pad, Return, and Back alone.

%prep
%autosetup -n %{name}-%{version}-alpha.1 -p1

%build
# tst_* targets link libflatpak without its transitive zstd dep (upstream
# CMakeLists links tests unconditionally); supply it globally at link time.
%cmake_kf6 -DCMAKE_EXE_LINKER_FLAGS='-lzstd'
%cmake_build

%install
%cmake_install
# The v0.1.0-alpha.1 tag has no install rules for the main binary (alpha-era
# CMakeLists); install it and the metainfo explicitly. When a tag carries the
# upstream install rules, drop the first line.
install -Dpm 755 %{_vpath_builddir}/bin/softwarecenter %{buildroot}%{_bindir}/softwarecenter
install -Dpm 644 %{SOURCE1} \
    %{buildroot}%{_metainfodir}/io.github.nasmcdermott.BigscreenSoftwareCenter.metainfo.xml

%files
%license LICENSE
%doc README.md
%{_bindir}/softwarecenter
%{_libexecdir}/softwarecenter-priv
%{_datadir}/polkit-1/actions/org.kde.bigscreen.softwarecenter.policy
%{_datadir}/applications/org.kde.plasma.bigscreen.softwarecenter.desktop
%{_metainfodir}/io.github.nasmcdermott.BigscreenSoftwareCenter.metainfo.xml

%changelog
* Sun Dec 20 2026 nasmcdermott <packages@nasmcdermott.invalid> - 0.1.0-1
- Initial packaging.
