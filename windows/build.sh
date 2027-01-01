#!/usr/bin/env bash
# Build the release and the series for Windows, as one zip in windows/out. Run it in the UCRT64 shell of MSYS2:
#   ./windows/build.sh                     the zip with the patches in `patches`
#   ./windows/build.sh --next              the zip with those in `next` on top, if there are any
#   ./windows/build.sh [--next] --quick    the same without native Lisp, to test a patch
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
folders=(patches)
next=()
if [ "${1:-}" = --next ]; then
  next=(--next)
  [ ! -d "$here/../next" ] || folders+=(next)
  shift
fi
[ $# -le 1 ] && [ "${1:---quick}" = --quick ] || die "usage: ./windows/build.sh [--next] [--quick]"
native=aot
[ -z "${1:-}" ] || native=no
[ "${MSYSTEM:-}" = UCRT64 ] || die "this is not the UCRT64 shell of MSYS2"
cd "$here/.."

grep -v '^#' "$here/packages" | xargs pacman --sync --refresh --needed --noconfirm --noprogressbar

read -r tag _ <release
version=${tag#emacs-}
patches=$(cat "${folders[@]/%//series}" | wc -l)
name=emacs-$version-$patches.patched-windows-x86_64
work=${WORK:-$(mktemp -d)}
source=$work/source
root=$work/$name
libraries=$MINGW_PREFIX/bin

mkdir -p "$work"
touch "$work/linker-packages"
echo "==> Building $tag with $patches patches in $work"
./source.sh "${next[@]}" "$source"
# The start screen shows the number of patches, and this list behind it.
for folder in "${folders[@]}"; do
  while read -r patch; do
    git mailinfo /dev/null /dev/null <"$folder/$patch" | sed -n 's/^Subject: //p'
  done <"$folder/series"
done >"$source/etc/PATCHES"

cd "$source"
./autogen.sh autoconf
./configure --prefix="$root" --disable-gc-mark-trace --with-modules --with-native-compilation=$native \
  --with-tree-sitter --without-dbus --without-pop CFLAGS=-O2
make -j"$(nproc)"
make install
# The same program and the same Lisp files under a second name
rm -f "$root/bin/emacs-$version.exe"

echo "==> Adding the grammars"
mkdir "$work/grammars"
grep -v '^#' "$here/grammars" | while read -r url _ commit; do
  grammar=$work/grammars/${url##*/}
  git init --quiet "$grammar"
  git -C "$grammar" fetch --quiet --depth=1 "$url" "$commit"
  git -C "$grammar" checkout --quiet FETCH_HEAD
  # A repository can have more than one grammar, each with a parser.
  find "$grammar" -path '*/src/parser.c' | while read -r parser; do
    folder=$(dirname "$parser")
    language=$(sed -n 's/^.*const TSLanguage \*tree_sitter_\([a-z_]*\)(void).*$/\1/p' "$parser" | tail -n 1)
    [ -n "$language" ] || die "no language in $parser"
    sources=("$parser")
    [ ! -f "$folder/scanner.c" ] || sources+=("$folder/scanner.c")
    gcc -O2 -shared -static-libgcc -s -I"$folder" -o "$root/bin/libtree-sitter-${language//_/-}.dll" "${sources[@]}"
  done
done

echo "==> Adding the libraries"
# Copy a library and all that it needs from the folder FROM. The rest belongs to Windows.
add_libraries() {
  local from=$1 to=$2 library
  shift 2
  for library in "$@"; do
    [ -f "$from/$library" ] && [ ! -f "$to/$library" ] || continue
    cp "$from/$library" "$to/"
    mapfile -t needs < <(imports "$to/$library")
    add_libraries "$from" "$to" "${needs[@]}"
  done
}
imports() { objdump --private-headers "$1" | sed -n 's/^\s*DLL Name: //p'; }

# Emacs opens these when it first needs them.
mapfile -t optional < <("$root/bin/emacs.exe" -Q --batch --eval \
  '(princ (mapconcat (function identity) (apply (function append) (mapcar (function cdr) dynamic-library-alist)) "\n"))' |
  tr -d '\r')
mapfile -t needs < <(for program in "$root"/bin/*.exe; do imports "$program"; done | sort -u)
add_libraries "$libraries" "$root/bin" "${optional[@]}" "${needs[@]}"

echo "==> Adding the tools"
mkdir -p "$root/tools/bin"
grep -v '^#' "$here/tools" | while read -r tool; do
  cp "/usr/bin/$tool.exe" "$root/tools/bin/"
  mapfile -t needs < <(imports "/usr/bin/$tool.exe")
  add_libraries /usr/bin "$root/tools/bin" "${needs[@]}"
done

# Emacs compiles the Lisp files of the user to native code, with these files. They are those that the linker opens.
if [ "$native" = aot ]; then
  echo "==> Adding the assembler and the linker"
  compiler=$root/lib/gcc
  mkdir -p "$compiler"
  for program in as ld; do
    cp "$libraries/$program.exe" "$compiler/"
    mapfile -t needs < <(imports "$compiler/$program.exe")
    add_libraries "$libraries" "$compiler" "${needs[@]}"
  done
  for file in dllcrt2.o crtbegin.o crtend.o default-manifest.o lib{gcc,gcc_s,mingw32,mingwex,moldname,msvcrt,pthread}.a \
    lib{advapi32,kernel32,shell32,user32}.a; do
    from=$(gcc -print-file-name="$file")
    [ -f "$from" ] || die "no $file for the linker"
    cp "$from" "$compiler/"
    pacman --query --owns --quiet "$(cygpath --unix "$from")" >>"$work/linker-packages"
  done
fi

# Where each library and tool comes from. MSYS2 has their source code under the same names.
{
  echo "The libraries and tools in this folder come from these packages of MSYS2, https://packages.msys2.org:"
  for file in "$root"/bin/*.dll "$root"/tools/bin/* "$root"/lib/gcc/*.{exe,dll}; do
    for from in "$libraries" /usr/bin; do
      [ ! -f "$from/${file##*/}" ] || pacman --query --owns --quiet "$from/${file##*/}"
    done
  done | cat - "$work/linker-packages" | sort -u | xargs pacman --query
  echo
  echo "The grammars for tree-sitter:"
  grep -v '^#' "$here/grammars"
} >"$root/SOURCES.txt"
cp "$source/COPYING" "$root/"
cp "$root/bin/runemacs.exe" "$root/Emacs.exe"
sed "s/@VERSION@/$version/; s/@PATCHES@/$patches/; s/\$/\r/" "$here/README.txt" >"$root/README.txt"

echo "==> Packing the zip"
mkdir -p "$here/out"
rm -f "$here"/out/*.zip
cd "$work"
zip --quiet --recurse-paths "$here/out/$name.zip" "$name"
du -sh "$name" "$here/out/$name.zip"
