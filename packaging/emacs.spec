# build.sh sets emacs_version and patch_count, and writes the files `series` and `requires`.
# The binary keeps its symbols, so that a debugger can read a crash.
%global debug_package %{nil}
%global __os_install_post %{nil}
# Link-time optimization starts a job for each processor, which needs too much memory.
%global _lto_cflags %{nil}
%global native_lisp %{_libdir}/emacs/%{version}/native-lisp

Name:           emacs-collide
Epoch:          1
Version:        %{emacs_version}
Release:        %{patch_count}.patched%{?dist}
Summary:        GNU Emacs with personal patches, for Wayland
License:        GPL-3.0-or-later AND GFDL-1.3-no-invariants-or-later AND BSD-3-Clause AND CC0-1.0 AND (LAL-1.3 OR CC-BY-SA-2.0)
URL:            https://github.com/collide2954/emacs
Source0:        emacs-%{version}.tar

Requires:       emacs-filesystem
Requires:       google-noto-sans-mono-vf-fonts
Requires:       libgccjit
Requires:       libpixbufloader-xpm.so()(64bit)
Requires:       libtree-sitter-bash
Requires:       libtree-sitter-c
Requires:       libtree-sitter-c-sharp
Requires:       libtree-sitter-cmake
Requires:       libtree-sitter-cpp
Requires:       libtree-sitter-css
Requires:       libtree-sitter-elixir
Requires:       libtree-sitter-go
Requires:       libtree-sitter-heex
Requires:       libtree-sitter-html
Requires:       libtree-sitter-java
Requires:       libtree-sitter-javascript
Requires:       libtree-sitter-jsdoc
Requires:       libtree-sitter-json
Requires:       libtree-sitter-lua
Requires:       libtree-sitter-markdown
Requires:       libtree-sitter-php
Requires:       libtree-sitter-phpdoc
Requires:       libtree-sitter-python
Requires:       libtree-sitter-ruby
Requires:       libtree-sitter-rust
Requires:       libtree-sitter-toml
Requires:       libtree-sitter-typescript
Requires:       libtree-sitter-yaml
%include %{_sourcedir}/requires
Provides:       emacs(bin) = %{epoch}:%{version}-%{release}
# The packages of Fedora install the same files, so only one Emacs can be on a computer.
Conflicts:      emacs
Conflicts:      emacs-common
Conflicts:      emacs-devel
Conflicts:      emacsclient

%description
GNU Emacs built from an untouched release and a series of personal patches. It uses GTK 3 on
Wayland, and its Lisp files are compiled to native code.

%patchlist
%include %{_sourcedir}/series

%prep
%autosetup -n emacs-%{version} -p1
# The start screen shows the number of patches, and this list behind it.
while read -r name; do
    git mailinfo /dev/null /dev/null <"%{_sourcedir}/$name" | sed -n 's/^Subject: //p'
done <%{_sourcedir}/series >etc/PATCHES
test "$(wc -l <etc/PATCHES)" -eq %{patch_count}

%build
./autogen.sh autoconf
%configure \
    --disable-gc-mark-trace \
    --with-cairo \
    --with-dbus \
    --with-gif \
    --with-gpm=no \
    --with-harfbuzz \
    --with-jpeg \
    --with-modules \
    --with-native-compilation=aot \
    --with-pgtk \
    --with-png \
    --with-rsvg \
    --with-sqlite3 \
    --with-systemduserunitdir=%{_userunitdir} \
    --with-tiff \
    --with-tree-sitter \
    --with-webp \
    --with-xpm
%make_build
# Compile the C code twice more. The first of these programs records which parts are busy during the
# work in train.el, and the second is optimized for that. The Lisp files stay as they are.
# The Makefile above src tells Emacs where the native Lisp files go, so do not call the one in src.
echo 'Tuning the C code'
tune() {
    find src -name '*.o' -delete
    %{__make} %{?_smp_mflags} src CFLAGS="$(sed -n 's/^CFLAGS = //p' src/Makefile) $*"
}
tune -fprofile-generate -fprofile-update=prefer-atomic
find src -name '*.gcda' -delete
HOME=$(mktemp -d) src/emacs -Q --batch -l %{_sourcedir}/train.el
tune -fprofile-use -fprofile-partial-training -Wno-missing-profile

%install
%make_install
rm -f %{buildroot}%{_infodir}/dir
# Without the execute bit, RPM does not list each native Lisp file as a library. Emacs ignores a
# native file that is older than its byte code.
find %{buildroot}%{native_lisp} -name '*.eln' -exec chmod 644 {} + -exec touch {} +

%check
# Start the installed Emacs. It stops at once when it does not find its native Lisp files.
HOME=$(mktemp -d) EMACSDATA=%{buildroot}%{_datadir}/emacs/%{version}/etc \
    EMACSLOADPATH=%{buildroot}%{_datadir}/emacs/%{version}/lisp \
    %{buildroot}%{_bindir}/emacs --dump-file="$(echo %{buildroot}%{_libexecdir}/emacs/%{version}/*/emacs-*.pdmp)" \
    -Q --batch --eval "(kill-emacs (if (native-comp-function-p (symbol-function 'forward-sexp)) 0 1))"
desktop-file-validate %{buildroot}%{_datadir}/applications/*.desktop
appstream-util validate-relax --nonet %{buildroot}%{_metainfodir}/emacs.metainfo.xml

%files
%license COPYING
%{_bindir}/*
%{_datadir}/applications/*.desktop
%{_datadir}/emacs/%{version}
%{_datadir}/emacs/site-lisp/subdirs.el
%{_datadir}/glib-2.0/schemas/org.gnu.emacs.defaults.gschema.xml
%{_datadir}/icons/hicolor/*/*/*
%{_includedir}/emacs-module.h
%{_infodir}/*
%{_libdir}/emacs
%{_libexecdir}/emacs
%{_mandir}/man1/*
%{_metainfodir}/emacs.metainfo.xml
%{_userunitdir}/emacs.service
