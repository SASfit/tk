# Tk 8.4 for SASfit

This repository contains **Tk 8.4.20**, the last official release of the
Tk 8.4 series (June 2013), with the changes required to build it with current
compilers. It is used by [SASfit](https://sasfit.org)
([source](https://github.com/SASfit/SASfit)), which still depends on Tcl/Tk
8.4 and BLT. The original upstream README is in [README](README).

It is the companion of [SASfit/tcl](https://github.com/SASfit/tcl) and follows
the same goal and rules: build with current compilers (GCC 15, Clang) on
Linux, macOS and Windows **without changing the behaviour** of Tk. Every change
is a separate, small commit with an explanation of why it is needed and how it
was verified.

## Origin of the sources

The initial commit is the official release tarball `tk8.4.20-src.tar.gz`. It
is identical to the Tk sources imported into the SASfit repository in 2019
(`saskit/src/tk-8.4.20`, SASfit commit `8a3ed20`). The release tarball differs
from the upstream tag `core-8-4-20` only by what Tk's `make dist` does: copies
of `license.terms` in the subdirectories, `doc/man.macros` from Tcl, CRLF line
endings in some `win/` files, and without repository-only files (`.fossil-settings`,
`.project`, `.settings`, `doc/tk4.0.ps`, `library/prolog.ps`, `xlib/rgb.txt`).

The changes made in the SASfit repository since then were replayed as
separate commits with their original authors and dates (`git format-patch
--relative=saskit/src/tk-8.4.20` and `git am`). SASfit commit `f41e6f2`, which
only converted the line endings of 10 files in `win/` from CRLF to LF, was
left out.

## Changes compared to the official Tk 8.4.20

See `git log` for details. In summary:

| Area | Change |
|---|---|
| `xlib/X11/X.h`, `win/*.c`, `generic/tkBind.c`, `macosx/tkMacOSXMouseEvent.c` | `ControlMask` renamed to `ControlMaskX11` (collides with a mingw-w64 header), plus the matching define for X11 builds (Linux) |
| `unix/installManPage` | copy instead of hard link (builds on network shares) |
| `unix/configure`, `win/configure` | `int main()` in the compiler check |
| `generic/tk.h`, `generic/tk.decls`, `generic/tkDecls.h`, `generic/tkInt.h`, `generic/*.c` | const correctness for GCC 14 |
| `generic/tkEntry.c` | variables named `bool` renamed (keyword in C23, GCC 15) |
| `win/tkWinWm.c` | explicit function pointer cast (GCC 15) |
| `build.sh`, `fetch_tcl.sh`, `test.sh`, `clean.sh`, `.github/` | build, test and packaging scripts, CI |

## Building

Tk is built against the **prebuilt Tcl release package** of
[SASfit/tcl](https://github.com/SASfit/tcl) for the same platform and build
mode, which `fetch_tcl.sh` downloads into `tcl-dep/`. Since
`v8.4.21-sasfit.6` the packages contain, in `tcl/src/`, the parts of the Tcl
source tree that Tk needs, with the source tree's folder layout: the private
headers (Tk includes `tclInt.h`), the script library (used by Tk's tests),
and `doc/man.macros`, `win/cat.c` (used by Tk's Makefiles). The package's
`tclConfig.sh` points to it (`TCL_SRC_DIR`), and contains the install path of
the machine that built it; `fetch_tcl.sh` replaces it by the local path (the
original is kept as `tclConfig.sh.orig`).

```sh
git clone https://github.com/SASfit/tk.git
cd tk
sh fetch_tcl.sh release      # Tcl release: TCL_REF, default in fetch_tcl.sh
sh build.sh release          # TCL_DIR defaults to tcl-dep/tcl/lib
xvfb-run -a sh test.sh       # tests need an X server (Linux, macOS)
```

The Tcl release is set in `fetch_tcl.sh` (`TCL_REF`, currently
`v8.4.21-sasfit.6`; older releases have no `tcl/src/`). A Tcl build
directory (where SASfit/tcl's `build.sh` was run) can be used instead with
`TCL_DIR=<dir with tclConfig.sh>`.

Since the Tcl library is linked in statically, `wish` looks for Tcl's script
library at the path compiled into the Tcl package, which is the one of the
machine that built it. To run `wish` from the build, set `TCL_LIBRARY`, e.g.
`TCL_LIBRARY=$PWD/tcl-dep/tcl/lib/tcl8.4` (`make test` sets it itself).

`build.sh` configures a static build, installs to `./tk` and packs
`tk-<tag>_<platform>_<arch>_<mode>.tar.xz`. Environment variables: `CC`
(default `clang`), `CFLAGS` (appended), `TCL_DIR`, `X11_DIR` (prefix of the
X11 headers and libraries, default on macOS `/opt/X11` from XQuartz),
`TK_EXTRA_WARNINGS` (warning flags applied at make time only), `TAG_NAME`.

`build.sh` fails if configure selected the `strtod` replacement
(`-Dstrtod=fixstrtod`): this happens when configure's test programs do not
compile with the compiler (see below), and would otherwise end in a link
error against a correctly configured Tcl.

`test.sh` runs the full test suite and fails on any failed test (Tk 8.4's
`make test` always exits with 0). `TK_TEST_SKIP` skips tests by name,
`TK_TEST_RETRY_FAILED=1` runs failed tests once more.

### Platforms

- **Linux**: X11 (`libx11-dev`), tests with Xvfb.
- **macOS**: X11 from XQuartz, as for SASfit's saskit. Tk 8.4's native macOS
  port (Aqua) is based on Carbon and cannot be built for 64 bit; a Cocoa based
  Aqua port exists only from Tk 8.5/8.6 on. Tests with XQuartz's Xvfb.
- **Windows**: MSYS2 with Clang (x64: CLANG64, ARM64: CLANGARM64).

## CI

`.github/workflows/main.yml` fetches the Tcl release package (see above) and
builds Tk on Linux (x86_64, arm64), Windows (x64, ARM64) and macOS (arm64, x86_64),
in release and debug mode, runs a quick test and the full test suite, and
attaches the packages to releases (tags `v*.*.*`).

The full upstream test suite is **required on all platforms** (8262 to 8696
tests per platform, of which 926 to 1388 are skipped by the test suite's own
constraints, e.g. tests for other platforms). Test environment:

- Linux and macOS: Xvfb (1280x1024, 24 bit) **without a window manager**, as
  in upstream Tk's CI. On Linux the classic X11 core fonts are installed
  (`xfonts-base`, `xfonts-75dpi`, `xfonts-100dpi`, `xfonts-scalable`), since
  Tk 8.4 uses only core X fonts (no Xft). On macOS, XQuartz's Xvfb gets only
  XQuartz's own X11 fonts, without the macOS system fonts (see Known issues).
- Windows: the runner's desktop session.

Tests that cannot pass in this environment are skipped by name
(`TK_TEST_SKIP`); the lists and the reason for each test are at the top of
`.github/workflows/main.yml`. In short:

| Platform | Skipped | Reason |
|---|---|---|
| Linux, macOS | 21 `wm`, `unixWm`, `pack`, `place`, `winfo` tests | need a window manager (iconify, stacking order) |
| Linux, macOS | `unixWm-45.2`, `unixWm-45.4` | current libX11 writes only the flagged fields of `WM_NORMAL_HINTS` |
| Linux, macOS | `main-3.1` | expects the interactive prompt, stdin is not a terminal in CI |
| Linux, macOS | `unixfont-8.4`, `-8.6`, `-9.1`, `-9.2` | today's ISO 10646 fonts have glyphs for control characters |
| Linux, macOS | `focus-5.1` | focus between two applications without window manager; not investigated |
| Linux | `send-8.16` | X error of a `send` to a non-existent window not handled in time on Ubuntu 22.04; cause not found yet |
| Windows | `textWind-13.2`, `textWind-13.9`, `winWm-5.1` | hard-coded font metrics, menu bar wrapping (rewritten in upstream 8.6) |
| Windows ARM64 | `raise-*`, `winfo-4.5`, `winfo-13.4`, `winWm-7.4` | a system window ("Microsoft account") covers the runner's screen |

Failed tests are run once more (`TK_TEST_RETRY_FAILED=1`), because a few tests
fail randomly on the shared runners (helper processes, selection and
double-click timing); a test that fails twice fails the job, and unstable
tests are listed in the log.

## Known issues

- **configure misdetection with Clang >= 16 and GCC >= 14**: the test
  programs in `unix/configure` and `win/configure` (autoconf 2.13) use
  implicit declarations (`exit()` without `<stdlib.h>`), which current
  compilers reject. configure then concludes, without an error, that the C
  library is broken (`AC_HEADER_STDC`, `strtod` test) and selects
  replacements. Until the test programs are fixed as in SASfit/tcl, CI builds
  Tk on macOS and Windows with
  `-Wno-error=implicit-function-declaration -Wno-error=implicit-int`; with
  these flags, Clang 18's configure results are identical to GCC 13's.
  Linux CI uses Clang 15, which still accepts the old test programs.
- **K&R function definitions**: about 1500 `-Wdeprecated-non-prototype`
  warnings with Clang; GCC 15 (C23 by default) and Clang in C23 mode cannot
  compile them. The GCC 14/15 and Clang C23 CI jobs of SASfit/tcl are not
  enabled here yet.
- **X error exits the application with scalable TrueType fonts (XQuartz)**:
  for a font without size, e.g. `font actual {-family Geneva}`, Tk 8.4 asks
  the X server for the best scalable font with pixel size 0
  (`-apple-geneva-medium-r-normal--0-*-*-*-*-*-iso8859-1`). XQuartz serves
  the macOS system fonts (`/Library/Fonts`, `system_fonts` in its font path)
  as scalable X fonts and rejects this request with `BadValue`; Xlib's
  default error handler then exits the application. Upstream Tk 8.6 has the
  same code but normally uses Xft instead of core X fonts. This likely
  affects SASfit on macOS whenever a font family is used without a size. CI
  avoids it by starting Xvfb without the macOS system fonts; a fix is to be
  done separately.
- **Windows ARM64**: the test process once exited without any message during
  `grid.test` (release build); 15 runs of `grid.test` and 2 runs of the full
  suite on the same runner type did not reproduce it. Compare the occasional
  crash around `stack.test` in SASfit/tcl on the same runners.
- `focus-5.1` (X11) and `send-8.16` (Ubuntu 22.04) are skipped without a
  known cause, see `.github/workflows/main.yml`.
- Further warnings (Clang 18): pointer/integer casts of different size (~45),
  `-Warray-parameter` (10), `-Wsometimes-uninitialized` (5).
