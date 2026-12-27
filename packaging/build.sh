#!/usr/bin/env bash
# Build the last commit as an RPM in packaging/out: ./packaging/build.sh [JOBS]
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
jobs=${1:-3}
memory=${EMACS_BUILD_MEMORY:-4g}
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die "usage: ./packaging/build.sh [JOBS]"
cd "$here/.."

git diff --quiet HEAD || die "commit your changes first, because the RPM has only what is committed"
tag=$(git describe --tags --abbrev=0 --match 'emacs-[0-9]*' --exclude '*-rc*')
version=${tag#emacs-}
patches=$(git rev-list --count "$tag..HEAD")
grep -qF "AC_INIT([GNU Emacs], [$version]" configure.ac || die "configure.ac does not have version $version"

echo "==> Preparing the build image"
image=$(podman build --quiet --memory="$memory" --memory-swap="$memory" - <"$here/Containerfile")

# The build needs several GB, and /tmp is held in RAM. KEEP_WORK=1 keeps the build tree.
work=$(mktemp -d -p /var/tmp emacs-build.XXXXXX)
if [ -n "${KEEP_WORK:-}" ]; then echo "==> Build tree: $work"; else trap 'rm -rf "$work"' EXIT; fi
mkdir "$work/in" "$work/top" "$work/rpm"
git archive --prefix="emacs-$version/" --output="$work/in/emacs-$version.tar" HEAD
cp "$here/emacs.spec" "$work/in/"

# The container has no network, no capabilities and no view of the home folder. Its memory has a limit, and if
# the computer runs short anyway, the kernel stops the build before other programs.
echo "==> Building $tag with $patches commits on top"
podman run --rm --init --network=none --cap-drop=all --security-opt=no-new-privileges \
  --memory="$memory" --memory-swap="$memory" --cpus="$jobs" --oom-score-adj=1000 \
  --volume "$work/in:/in:ro,Z" --volume "$work/top:/top:Z" --volume "$work/rpm:/rpm:Z" \
  --env SOURCE_DATE_EPOCH="$(git log -1 --format=%ct)" \
  "$image" nice rpmbuild -bb --define "emacs_version $version" --define "patch_count $patches" \
  --define "_smp_mflags -j$jobs" --define "_sourcedir /in" --define "_topdir /top" \
  --define "_rpmdir /rpm" --noclean /in/emacs.spec >"$work/build.log" 2>&1 ||
  { tail -n 40 "$work/build.log"; cp "$work/build.log" /var/tmp/emacs-build.log
    die "the build failed. The log is /var/tmp/emacs-build.log"; }

rpm=$(cd "$work/rpm/x86_64" && echo emacs-*.rpm)
[ -f "$work/rpm/x86_64/$rpm" ] || die "expected one RPM and got: $rpm"
mkdir -p "$here/out"
rm -f "$here/out"/emacs-*.rpm # the previous build
mv "$work/rpm/x86_64/$rpm" "$here/out/"
echo "==> Built packaging/out/$rpm"
