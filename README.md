# Personal patches for GNU Emacs

This branch has a series of patches and no source of Emacs. A script applies the series to an untouched release, and
`packaging` builds the result as an RPM package for Fedora Silverblue 45, with GTK 3 on Wayland.

| File | Content |
|:--|:--|
| `release` | The tag of the release and its commit |
| `patches/*.patch` | One change in each file, with its author |
| `patches/series` | The order of the patches |
| `next` | Patches that are not in the package yet, with their own `series`. The option `--next` adds them |
| `release.sh` | Checks the tag of the release and the list of patches |
| `source.sh` | Writes the release into a new folder and applies the series |
| `packaging` | The build and the test of the RPM package |
| `packaging/train.el` | Typical work that the build records, to tune the C code for it |
| `windows` | The build and the test of the zip for Windows |
| `.github/workflows/windows.yml` | Runs both on the computers of GitHub |

**Never change the source directly.** Each change is a patch file in the series, also a fix from upstream.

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
   rpm-ostree install ./packaging/out/emacs-collide-*.rpm
   ```

   The package has the name `emacs-collide`, because it is not the Emacs of Fedora. It conflicts with the package `emacs`,
   so only one of them can be installed.

The package gets the patches in `patches`, and only those. The next section describes how to add the newer ones.

To replace an installed build, run this command instead:

```bash
rpm-ostree install --uninstall emacs-collide ./packaging/out/emacs-collide-*.rpm
```

`rpm-ostree upgrade` does not update a package that you built yourself. If a build is broken, run `rpm-ostree rollback` and
restart.

## Try the next patches

The folder `next` holds patches that wait for the package after the present one. They are newer and less tested. Each
script leaves them out, unless its first argument is `--next`. Then it applies all of `patches`, and those in `next` on
top:

| Command | Result |
|:--|:--|
| `./packaging/build.sh --next` | The RPM with both series |
| `./windows/build.sh --next` | The zip for Windows with both series |
| `./source.sh --next FOLDER` | The source with both series, without a build |

`./packaging/test.sh` and the commands to install the package stay the same. To return to the package without these
patches, build it again without `--next`, and replace the installed one. The start screen of Emacs shows the number of
patches, and a click on it opens the list.

While no folder `next` exists, the option changes nothing.

## Build for Windows

Each push that changes a patch or the folder `windows` starts the workflow `Windows` on GitHub. It builds Emacs with
`--next`, because the patches for Windows are still in that folder. It also runs the tests, measures the speed and keeps one
zip for 30 days. The zip needs no installation: unpack it into any folder, and start `Emacs.exe`. With a folder `data` beside
`bin`, Emacs keeps the settings there.

Emacs itself fails some of its tests on Windows. To find out which, start the workflow by hand with the input `plain`. It
then only runs the tests, without the patches, except for the one that lets Emacs find the library of tree-sitter.

The computers of GitHub differ in speed, so the times of two runs cannot be compared. To find out if a patch makes drawing or the start
faster, start the workflow with the input `compare` and the numbers of two or more runs that have a zip. It then measures
these zips in turns on one computer.

To try a patch before it goes into the series, start the workflow with the input `trial`, from `gzip -9 <PATCH | base64 -w0`.
It builds and tests Emacs with this patch on top of all others.

With the inputs `lisp` and `zip`, the workflow only runs the given Emacs Lisp, with the zip of the run in `zip`. It keeps
the files that the code writes to the folder in the environment variable `OUT`.

| File in `windows` | Content |
|:--|:--|
| `build.sh` | Builds the zip in the UCRT64 shell of MSYS2 |
| `packages` | The packages of MSYS2 that the build needs |
| `grammars` | The grammars for tree-sitter, each with its commit |
| `tools` | The programs in the zip for commands that call them, such as `grep` |
| `test.sh`, `known-failures` | The run of the tests, and those that GNU Emacs itself fails on Windows. After any other failure, the file with that test runs once more, alone |
| `check.ps1`, `check.el` | The check of the unpacked zip |
| `speed.el`, `speed-window.el` | The measurement of what is slow on Windows, and its part that draws |
| `compare.ps1` | The measurement of several zips on one computer |
| `get-zip.ps1` | The download of a zip for `compare.ps1` and for the input `lisp` |
| `README.txt` | The readme in the zip |

## Add a patch

1. Write the patched source into a new folder, as a Git repository for this work only:

   ```bash
   ./source.sh /var/tmp/emacs-edit --edit
   ```

2. Change one thing there, test it, and commit it with one line that names the change. If the manual in `doc` describes
   the old behavior, correct it in the same commit.
3. Write the commit as the next file of the series. This example is patch 250:

   ```bash
   git -C /var/tmp/emacs-edit format-patch series --start-number 250 --text --zero-commit --no-signature --no-stat \
     --output-directory "$PWD/patches"
   ls patches/*.patch | sed 's#.*/##' >patches/series
   ```

4. Delete the folder, commit the patch file here, then build and test.

A fix from upstream goes the same way, with `git format-patch -1 COMMIT` in a clone of Emacs.

## Get a removed part back

Each of the patches 0203 to 0213 removes one part, such as the games or Gnus. To keep a part, delete its patch and its
line in the series, then run `./source.sh`. The games, PostScript printing, Gnus and the files for other systems come
back at once. For the other parts, `source.sh` stops at one later patch, mostly because of the list of manuals in
`doc/misc/Makefile.in`. Correct that patch.

## Take in the next patches

When the present package is finished, move the files, so that a build without `--next` gets them too:

```bash
git mv next/*.patch patches/
ls patches/*.patch | sed 's#.*/##' >patches/series
```

`next/requires` can list the Fedora packages that the new patches need, one in each line, and `--next` adds them to the
RPM. Add a `Requires:` line for each to
`packaging/emacs.spec`, then delete the folder with `git rm next/series next/requires`.

## Move to a new release

1. Put the tag and the commit of the new release in `release`, and push the tag to this repository.
2. Run `./source.sh`. It stops at the first patch that does not fit.
3. Correct that patch, or remove it and its line in `patches/series` if the release already has the change.
4. Repeat this until the full series fits. Then build and test.

A patch that removes a part contains the full text of the files that it deletes. It stops fitting when the release
changes one of them. To write it again:

1. Shorten `patches/series` to the lines above that patch, and run `./source.sh /var/tmp/emacs-edit --edit`.
2. Delete the files and apply the rest of the patch. The script names what does not fit, for you to correct:

   ```bash
   ./renew.sh patches/0213-*.patch /var/tmp/emacs-edit
   ```

3. Commit the change there, write it as a patch file as above, and restore the rest of `patches/series`.

The old series stays in the history of this branch.
