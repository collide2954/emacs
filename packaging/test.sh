#!/usr/bin/env bash
# Install the RPM from packaging/out in an empty Fedora container, and open a window of Emacs there.
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

here=$(cd "$(dirname "$0")" && pwd)
rpm=$(cd "$here/out" 2>/dev/null && echo emacs-collide-*.rpm)
[ -f "$here/out/$rpm" ] || die "no RPM in packaging/out. Run: ./packaging/build.sh"

context=$(mktemp -d -p /var/tmp)
trap 'rm -rf "$context"' EXIT
cp --reflink=auto "$here/out/$rpm" "$context/emacs.rpm"
cat >"$context/check.sh" <<'CHECK'
set -eu
XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_RUNTIME_DIR WAYLAND_DISPLAY=emacs-test
weston --backend=headless --fake-seat --socket=$WAYLAND_DISPLAY >/tmp/weston.log 2>&1 &
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] && break; sleep 0.2; done
timeout 60 emacs -Q --eval '(run-with-timer 1 nil (lambda ()
  (require (quote dired))
  (display-startup-screen)
  (goto-char (point-min))
  (re-search-forward "^GNU Emacs .* with [0-9]+ patches$")
  (let ((start (match-string 0)))
    (with-temp-file "/tmp/result"
      (insert (format "%s, window system %s, %sx%s, native Lisp %s, visible %s\n"
        start (framep (selected-frame)) (frame-pixel-width) (frame-pixel-height)
        (native-comp-function-p (symbol-function (quote dired))) (frame-visible-p (selected-frame))))))
  (kill-emacs (if (eq (framep (selected-frame)) (quote pgtk)) 0 1))))' || { cat /tmp/weston.log; exit 1; }
cat /tmp/result
CHECK

echo "==> Installing $rpm in an empty container"
image=$(
  {
    grep '^FROM ' "$here/Containerfile"
    echo 'RUN dnf --repo=fedora --setopt=install_weak_deps=False install -y weston >/dev/null'
    echo 'COPY emacs.rpm check.sh /'
    echo 'RUN dnf --repo=fedora --setopt=install_weak_deps=False install -y /emacs.rpm >/dev/null'
  } | podman build --quiet --memory=2g --memory-swap=2g --file - "$context"
)

# GTK reads its icons in a sandbox, and a container with the usual limits does not allow a second one.
echo "==> Opening a window"
podman run --rm --init --network=none --memory=2g --memory-swap=2g --oom-score-adj=1000 \
  --security-opt=seccomp=unconfined --security-opt=unmask=ALL \
  --security-opt=label=disable "$image" bash /check.sh
