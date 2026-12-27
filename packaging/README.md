# Personal patches for GNU Emacs

The branch `patches` starts at the tag of an Emacs release, and each commit after the tag changes one thing. The
folder `packaging` builds the branch as an RPM package for Fedora Silverblue 45, with GTK 3 on Wayland.

List the patches:

```bash
git log --oneline emacs-31.1..patches
```

## Build and install

The build needs `podman`. It runs in a container without a network connection, apart from the first time, when it
also downloads the packages of the build image.

1. Build the last commit. The build uses three processor cores and at most 4 GB of memory:

   ```bash
   ./packaging/build.sh
   ```

   With more free memory, `EMACS_BUILD_MEMORY=8g ./packaging/build.sh 6` is faster.

2. Install the package in an empty container, and open a window of Emacs there:

   ```bash
   ./packaging/test.sh
   ```

3. Install it on the computer, then restart:

   ```bash
   rpm-ostree install ./packaging/out/emacs-*.rpm
   ```

To replace an installed build, run this command instead:

```bash
rpm-ostree install --uninstall emacs ./packaging/out/emacs-*.rpm
```

`rpm-ostree upgrade` does not update this package, because no RPM repository has it. If a build is broken, run
`rpm-ostree rollback` and restart.

## Add a patch

1. Change one thing, and commit it with one line that names the change.
2. Build, test, install and push:

   ```bash
   git push origin patches
   ```

To write the patches as files, run `git format-patch emacs-31.1..patches`.

## Move to a new release

These commands move the patches from 31.1 to 31.2.

1. Keep the old state under a tag:

   ```bash
   git tag patched-31.1 patches && git push origin patched-31.1
   ```

2. Get the tag of the new release from the remote `upstream`, which is `emacs-mirror/emacs`:

   ```bash
   git fetch upstream tag emacs-31.2 --no-tags
   ```

3. Move the patches. Git stops at each patch that no longer fits, so that you can correct it, and leaves out a
   patch that the release already has:

   ```bash
   git rebase --onto emacs-31.2 emacs-31.1 patches
   ```

4. Build and test. Then replace the branch on GitHub:

   ```bash
   git push --force-with-lease origin patches emacs-31.2
   ```
