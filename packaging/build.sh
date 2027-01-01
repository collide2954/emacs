#!/usr/bin/env bash
# Build the release and the series of the last commit as an RPM in packaging/out:
#   ./packaging/build.sh [JOBS]           with the patches in `patches`
#   ./packaging/build.sh --next [JOBS]    with those in `next` on top, if there are any
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
folders=(patches)
if [ "${1:-}" = --next ]; then
  [ ! -d "$here/../next" ] || folders+=(next)
  shift
fi
jobs=${1:-3}
memory=${EMACS_BUILD_MEMORY:-4g}
[[ $jobs =~ ^[1-9][0-9]*$ ]] && [ $# -le 1 ] || die "usage: ./packaging/build.sh [--next] [JOBS]"
cd "$here/.."

git diff --quiet HEAD || die "commit your changes first, because the RPM has only what is committed"
./release.sh
read -r tag commit <release
version=${tag#emacs-}
patches=$(cat "${folders[@]/%//series}" | wc -l)

# Follow the log of the build: its stage, the elapsed time and the share of the Lisp files that are compiled.
progress() {
  local log=$1 lisp=$2 start=$SECONDS shown='' stage text ready total=0 round=0
  while sleep 2; do
    case $(grep -aoE '^(Executing\(%[a-z]+|Processing files|Tuning the C code)' "$log" | tail -n 1) in
      *%prep) stage='Applying the patches' ;;
      *%build) stage='Configuring and compiling the C code' ;;
      Tuning*) stage='Tuning the C code for typical work' ;;
      *%install) stage='Installing the files' ;;
      *%check | Processing* | *%license) stage='Packing the RPM' ;;
      *) stage='Starting' ;;
    esac
    text=$stage
    ready=$(grep -ac 'batch-byte+native-compile' "$log" || true)
    if [[ $stage == Configuring* ]] && ((ready > 0)); then
      stage='Compiling the Lisp files'
      # Some Lisp files appear only during the build, so count them again every 30 seconds.
      if ((round++ % 15 == 0)); then
        total=$(grep -rLE --include='*.el' 'no-byte-compile: *t' "$lisp"/emacs-*-build/emacs-*/lisp | wc -l) || true
      fi
      ((ready < total)) || ready=$total
      text="$stage: $ready of $total"
      ((total == 0)) || text+=" ($((100 * ready / total))%)"
    fi
    if [ -t 1 ]; then
      printf '\r\033[K    %s, %d min %02d s' "$text" $(((SECONDS - start) / 60)) $(((SECONDS - start) % 60))
    elif [ "$stage" != "$shown" ]; then
      echo "    $stage"
      shown=$stage
    fi
  done
}

echo "==> Preparing the build image. This takes a few minutes the first time"
image=$(podman build --quiet --memory="$memory" --memory-swap="$memory" - <"$here/Containerfile")

# The build needs several GB, and /tmp is held in RAM. KEEP_WORK=1 keeps the build tree.
work=$(mktemp -d -p /var/tmp emacs-build.XXXXXX)
follower=
cleanup() {
  [ -z "$follower" ] || kill "$follower" 2>/dev/null || true
  [ -n "${KEEP_WORK:-}" ] || rm -rf "$work"
}
trap cleanup EXIT
# Ctrl+C is no failure, so it shows no log.
trap 'echo; echo "==> Stopped"; exit 130' INT
[ -z "${KEEP_WORK:-}" ] || echo "==> Build tree: $work"
mkdir "$work/in" "$work/top" "$work/rpm"
# RPM gets the untouched release and the patch files, and applies them in the order of the series.
git archive --prefix="emacs-$version/" --output="$work/in/emacs-$version.tar" "$commit"
cat "${folders[@]/%//series}" >"$work/in/series"
# A folder can name the Fedora packages that its patches need, for the lines `Requires:` of emacs.spec.
: >"$work/in/requires"
for folder in "${folders[@]}"; do
  cp "$folder"/*.patch "$work/in/"
  [ ! -f "$folder/requires" ] || sed 's/^/Requires: /' "$folder/requires" >>"$work/in/requires"
done
cp "$here/emacs.spec" "$here/train.el" "$work/in/"

# The container has no network, no capabilities and no view of the home folder. Its memory has a limit, and if
# the computer runs short anyway, the kernel stops the build before other programs.
echo "==> Building $tag with $patches patches"
: >"$work/build.log"
progress "$work/build.log" "$work/top/BUILD" &
follower=$!
failed=
podman run --rm --init --network=none --cap-drop=all --security-opt=no-new-privileges \
  --memory="$memory" --memory-swap="$memory" --cpus="$jobs" --oom-score-adj=1000 \
  --volume "$work/in:/in:ro,Z" --volume "$work/top:/top:Z" --volume "$work/rpm:/rpm:Z" \
  --env SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)" \
  "$image" nice rpmbuild -bb --define "emacs_version $version" --define "patch_count $patches" \
  --define "_smp_mflags -j$jobs" --define "_sourcedir /in" --define "_topdir /top" \
  --define "_rpmdir /rpm" --noclean /in/emacs.spec >"$work/build.log" 2>&1 || failed=1
kill "$follower" 2>/dev/null || true
wait "$follower" 2>/dev/null || true
follower=
[ ! -t 1 ] || echo
[ -z "$failed" ] ||
  { tail -n 40 "$work/build.log"; cp "$work/build.log" /var/tmp/emacs-build.log
    die "the build failed. The log is /var/tmp/emacs-build.log"; }

rpm=$(cd "$work/rpm/x86_64" && echo emacs-collide-*.rpm)
[ -f "$work/rpm/x86_64/$rpm" ] || die "expected one RPM and got: $rpm"
mkdir -p "$here/out"
rm -f "$here/out"/emacs-*.rpm # the previous build
mv "$work/rpm/x86_64/$rpm" "$here/out/"
echo "==> Built packaging/out/$rpm"
