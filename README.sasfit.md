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
| `unix/configure`, `unix/tcl.m4` | test programs fixed for GCC ≥ 14, Clang ≥ 16, C23 (see below) |
| `unix/tkUnixFont.c` | an X error when opening a font no longer exits the application (XQuartz; backport from 8.6, see below) |
| `generic/*.c`, `unix/*.c`, `win/*.c`, `xlib/*.c` | K&R function definitions converted to ANSI C prototypes (see below) |
| `unix/tkUnixEvent.c`, `unix/tkUnixSelect.c` | function pointer types with parameters (`()` means `(void)` in C23) |
| `generic/*.c`, `unix/*.c`, `win/*.c`, `generic/tkInt.h` | compiler warnings removed, a few small bugs fixed (see below) |
| `unix/configure`, `unix/tcl.m4` | macOS: no `-prebind` (obsolete) |
| `tests/sasfit-*.test` | additional regression tests |
| `build.sh`, `fetch_tcl.sh`, `test.sh`, `clean.sh`, `tools/knr2ansi.py`, `.github/` | build, test and packaging scripts, CI |

### Silent misconfiguration with modern compilers (fixed)

Some test programs in `unix/configure` (autoconf 2.13) rely on implicit
function declarations, implicit `int` or the unprototyped declaration
`extern double strtod();`. Modern compilers reject them, and configure
interprets a test program that fails to compile as a missing feature,
without any error:

- `strtod` is considered buggy: `-Dstrtod=fixstrtod`, which only exists in
  a Tcl library that was misconfigured the same way, so linking `wish`
  against a correctly built Tcl fails,
- `STDC_HEADERS` is not defined (`AC_HEADER_STDC`),
- X11 is not found where it is installed in the compiler's default paths
  (`AC_PATH_X` calls `XtMalloc()` without a declaration). configure then
  searches a list of directories; on current Linux systems it ends with
  `-lX11` anyway, elsewhere the X11 paths may be missing.

This affected e.g. Clang 18 with default settings, GCC 14 and GCC 15. The
test programs are fixed as in SASfit/tcl: `#include <stdlib.h>` instead of
the declaration of `strtod`, `int main()`, `return` instead of the undeclared
`exit()`, and a declaration `char XtMalloc();` in the way autoconf declares
functions in its link tests. The behaviour of the tests is unchanged. The
`strtod` test is fixed in `tcl.m4` and identically in `configure`; the tests
from autoconf 2.13 internal macros (`AC_HEADER_STDC`, `AC_PATH_X`,
`AC_C_BIGENDIAN`, `AC_C_CHAR_UNSIGNED`) are fixed in `configure` only, so
**they would need to be re-applied if `configure` is ever regenerated with
autoconf 2.13**. All edits keep the line count of `configure`.

`win/configure` has no such test programs.

### X error exits the application with macOS system fonts (fixed)

XQuartz, whose default font path contains the macOS system fonts
(`/Library/Fonts`, `system_fonts`), answers the request to open some of
them with a `BadValue` error instead of returning no font. Seen on the GitHub
macOS runners for Geneva, with and without a size, e.g.
`-apple-geneva-medium-r-normal--0-*-*-*-*-*-iso8859-1` (no size) and
`-apple-geneva-medium-r-normal--17-120-100-100-p-0-iso8859-1` (12 pt), also
from a minimal Xlib program; not in every run, the cause in the X server is
unknown. `XLoadQueryFont()` reports only an unknown font name as a `NULL`
result; other errors went to Xlib's default error handler, which exits the
application, e.g. at `font actual {-family Geneva}` or for a widget with
such a font. This likely affected SASfit on macOS.

This is upstream Tk 8.6 ticket
[36e379c01b](https://core.tcl-lang.org/tk/tktview/36e379c01b) ("macOS
Ventura, X11 build with XQuartz: crash in XLoadQueryFont", XQuartz issue
#216), fixed upstream in 2024 with `XLoadQueryFontNoXError()`. Backported:
all font loading in `unix/tkUnixFont.c` goes through this function, which
ignores `BadValue` errors of the `OpenFont` request (with a Tk error
handler), so such a font is treated like an unknown one and Tk's existing
fallbacks choose another font. Nothing changes for fonts that can be
loaded. In addition (not upstream), `GetScreenFont()` no longer reads
`nameList[-1]` when a family has only scalable fonts and the scalable font
could not be opened (a path that becomes reachable once the open error is
ignored); it then falls back to `fixed`.

`tests/sasfit-font.test` loads every font family the X server lists, with
and without size, in a child process. CI runs it on macOS additionally
against XQuartz's Xvfb with its default font path; without the fix it
failed there in most, but not all runs. With the fonts of a typical Linux X
server it passes either way.

### K&R function definitions (converted)

C23 removed function definitions in the old K&R style
(`Tk_Foo(interp, objc) Tcl_Interp *interp; int objc; { ... }`), and GCC 15
compiles C23 by default; Clang warns about them (about 1500
`-Wdeprecated-non-prototype` warnings). All 1937 K&R definitions in the
files that are built were converted to ANSI C prototypes in the style of
Tk 8.5/8.6, with `tools/knr2ansi.py` (the script used for SASfit/tcl), except
4 definitions converted by hand (listed in the script). The parameter
declaration lines and their comments are kept; a declaration of several
parameters (`int x, y;`) becomes one line per parameter.

Not converted, because they are not built on any platform used here and
could therefore not be verified: `unix/tkUnixDialog.c` (Tk 8.4 implements
its dialogs on Unix in Tcl) and `macosx/*.c` (the Carbon based Aqua port,
see Platforms).

In C23, `()` in a function type means `(void)`. Two casts relied on the old
meaning and were given their parameter types (`unix/tkUnixEvent.c`: SIGPIPE
handler, as in Tk 8.5/8.6; `unix/tkUnixSelect.c`: `Tk_ErrorProc *`).
With these changes Tk builds in C23 mode (`-std=gnu2x`) with Clang on
Linux, macOS and Windows (CI checks it on Linux, see CI).

Verification: Tk was built before and after the conversion and the machine
code of every object file was compared (`objdump -d`): GCC 13 and Clang 18
on Linux x86_64, Clang 15 on Linux x86_64 and arm64, Apple Clang on macOS
arm64 and x86_64, MSYS2 Clang on Windows x64 and ARM64, each in release and
debug mode (macOS arm64 debug only in part: no runner was available for the
final check, see PR #9). The code is identical, except for these expected
differences:

- GCC (x86_64) no longer sets `%al`/`%eax` before calls of functions that
  now have a prototype (the number of vector registers, which the x86-64
  calling convention passes only for functions without prototype),
- debug builds: different line numbers in `assert()` calls in
  `tkCanvUtil.c` (a declaration of several parameters now takes several
  lines),
- debug builds, GIF writer (`tkImgGIF.c`): an `int` or `unsigned char`
  argument is passed or loaded in a slightly different way with the same
  value (GCC 13 x86_64, Clang 15 arm64, MSYS2 Clang x64; the prototype
  converts it to the parameter type), and GCC 13 release: one store moved
  across an instruction that is no longer generated.

One definition did not match its prototype: `FreeID(WORD)` in
`win/tkWinMenu.c` (a K&R parameter of a type narrower than `int` is passed
as `int`, Clang's `-Wknr-promoted-parameter`); now it does, and its code is
unchanged.

The full test suite passes on all platforms. CI keeps K&R definitions out
(see CI).

### Compiler warnings (removed)

Tk builds without compiler warnings with GCC and Clang on all platforms
(`git log` has the details of each change):

- **Pointer/integer casts** (about 45 on Linux/macOS, 80 on Windows, where
  `long` has 32 bits): `INT2PTR`/`PTR2INT`/`UINT2PTR`/`PTR2UINT` from Tk 8.6
  (`generic/tkInt.h`). Machine code identical, except where a value was
  wrongly truncated: menu item ids on Windows are `UINT_PTR` (they hold the
  handle of a submenu for cascade entries), as in Tk 8.6.
- **Array parameters** declared like their definitions; **variables** that
  were set but never read removed, or kept only where they are read
  (`assert()`, `PURIFY`).
- **Small bugs** found this way:
  - `Tk_CharBbox()` clipped the width with an uninitialized x when called
    without `xPtr` (not done by Tk itself); x starts at 0, as in Tk 8.6;
  - scale: a `-digits` value with more than 5 digits overflowed the format
    buffer; `-digits` beyond 17 (the precision of a double) is ignored, as
    in Tk 8.6, and the format buffers of scale and spinbox hold any number;
  - line items: the PostScript buffer for a single point was too small
    for four numbers in `%.15g` with large exponents;
  - clipboard: the name of the owning application (target
    `TK_APPLICATION`) ignored the requested offset and was not
    NUL-terminated;
  - Windows: `(0x111 << 29)` (integer overflow) in a faked Alt key message
    is `(1 << 29)`, the value the compilers produced.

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

About 20 tests also need a window manager (iconify, stacking order). Under
Xvfb, start one first, e.g. twm with the configuration used in CI:

```sh
Xvfb :99 -screen 0 1280x1024x24 &
DISPLAY=:99 twm -f .github/scripts/twmrc &
DISPLAY=:99 sh test.sh
```

The Tcl release is set in `fetch_tcl.sh` (`TCL_REF`, currently
`v8.4.21-sasfit.7`; releases before `v8.4.21-sasfit.6` have no `tcl/src/`).
Since `v8.4.21-sasfit.7` the Tcl debug packages for Linux and macOS contain
DTrace probes (`-DUSE_DTRACE=1` in their `TCL_DEFS`). Tk does not use them:
the Unix build of Tk does not take `TCL_DEFS` from `tclConfig.sh`, so
`tclInt.h` does not include `tclDTrace.h` for Tk; the Windows build does
take `TCL_DEFS`, but the Windows packages have no probes. Tk's debug build
on Linux and macOS links the probe-enabled Tcl library. A Tcl build
directory (where SASfit/tcl's `build.sh` was run) can be used instead with
`TCL_DIR=<dir with tclConfig.sh>`.

Since the Tcl library is linked in statically, `wish` looks for Tcl's script
library at the path compiled into the Tcl package, which is the one of the
machine that built it. To run `wish` from the build, set `TCL_LIBRARY`, e.g.
`TCL_LIBRARY=$PWD/tcl-dep/tcl/lib/tcl8.4` (`make test` sets it itself).

`build.sh` configures a static build, installs to `./tk` and packs
`tk-<tag>_<platform>_<arch>_<mode>.tar.xz` (debug packages: see below). Environment variables: `CC`
(default `clang`), `CFLAGS` (appended), `TCL_DIR`, `X11_DIR` (prefix of the
X11 headers and libraries, default on macOS `/opt/X11` from XQuartz),
`TK_EXTRA_WARNINGS` (warning flags applied at make time only, e.g.
`-Werror=old-style-definition`; in `CFLAGS`, `-Werror` would make
configure's test programs fail), `TAG_NAME`.

`build.sh` fails if configure selected the `strtod` replacement
(`-Dstrtod=fixstrtod`): this happens when configure's test programs do not
compile with the compiler (see below), and would otherwise end in a link
error against a correctly configured Tcl.

### Debug packages

Debug packages (`..._debug.tar.xz`, `--enable-symbols`: `-g`, no
optimization, libraries with suffix `g`, e.g. `libtk8.4g.a`) also contain
what a debugger needs besides the libraries:

- `src/`: the Tk sources the debug information refers to (`generic/`,
  `unix/` or `win/` and `xlib/`, `bitmaps/`), in the layout of the source
  tree. The debug information contains the absolute paths of the build
  (in CI: `/home/runner/work/tk/tk`, `/Users/runner/work/tk/tk`,
  `D:/a/tk/tk`); `src/README-debug.txt` names that directory and how to map
  it to `src/` (lldb: `settings set target.source-map <build dir> <src>`,
  gdb: `set substitute-path <build dir> <src>`). Tcl's headers are referred
  to below `<build dir>/tcl-dep/tcl/src`, which is `tcl/src/` of the Tcl
  package; Tcl's `.c` files are not part of the Tcl packages.
- macOS: `bin/wish8.4.dSYM`. On macOS the linker does not copy the debug
  information into the executable, which only refers to the object files
  of the build tree (gone after the CI job); `build.sh` collects it with
  `dsymutil` into the `.dSYM` (including Tcl's from the Tcl debug package),
  which lldb finds next to `wish8.4` (same UUID, checked by `build.sh`).
  The static libraries contain their debug information themselves, so a
  program linked against `libtk8.4g.a` (e.g. SASfit) gets it through its
  own link and `dsymutil` run. On Linux and Windows the executables contain
  the debug information.

CI checks the debug packages after the tests: with the build tree's
sources and object files hidden, gdb (Linux) or lldb (macOS, using the
`.dSYM`) must show the source lines of a function through the package alone
(`.github/scripts/check-debug-package.sh`; Windows: files only).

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

K&R function definitions must not come back: all Clang builds of the
`Build` job treat `-Wdeprecated-non-prototype` as an error. Two further jobs
build Tk and run the full test suite on Linux, without publishing packages,
and are required for a release:

- `Compilers`: GCC 14 and GCC 15 (Docker images `gcc:14`, `gcc:15`; GCC 15
  compiles C23 by default), with `-Werror=old-style-definition`,
- `Clang-C23`: Clang 18 in C23 mode (`-std=gnu2x`).

The full upstream test suite is **required on all platforms** (8262 to 8696
tests per platform, of which 926 to 1388 are skipped by the test suite's own
constraints, e.g. tests for other platforms). Test environment:

- Linux and macOS: Xvfb (1280x1024, 24 bit) with the window manager **twm**
  (Linux: package `twm`; macOS: XQuartz's twm), configured by
  `.github/scripts/twmrc` to place new windows automatically (by default twm
  waits for a mouse click to place each window, and the suite hangs). About
  20 tests iconify, withdraw or restack toplevels and need a window manager;
  upstream Tk's CI runs Xvfb without one and skips them. In diagnostic runs,
  openbox gave the same results except `winfo-13.4`, fluxbox failed 35 tests
  (decorations, geometry). On Linux the classic X11 core fonts are installed
  (`xfonts-base`, `xfonts-75dpi`, `xfonts-100dpi`, `xfonts-scalable`), since
  Tk 8.4 uses only core X fonts (no Xft). On macOS, XQuartz's Xvfb gets only
  XQuartz's own X11 fonts, without the macOS system fonts (whose names and
  aliases differ, e.g. for `unixfont-2.3`); `tests/sasfit-font.test` runs
  additionally against XQuartz's default font path with the macOS system
  fonts (see Changes).
- Windows: the runner's desktop session. The windows-11-arm image starts with
  the Windows setup page "Choose privacy settings for your device" (title
  "Microsoft account", `WWAHost.exe`) full screen in front of everything,
  which tests that look at the screen (`winfo containing`, `raise`, focus)
  would see instead of their own windows. CI closes it before the tests
  (`.github/scripts/clear-desktop.ps1`: `WM_CLOSE` to the setup window, then
  ends the Start menu and Search, which open after it); screenshots of the
  desktop before and after are in the test results artifact. Console and
  terminal windows of the image (GitHub's `hosted-compute-agent`,
  `wsl.exe --update`, which opens at some point during the job) can cover
  the area that `raise.test` looks at; they are minimized, at the start and
  then every second by `.github/scripts/desktop-watch.ps1` in the
  background (its log `desktop-watch.log` is in the artifact). The dialog
  "System Properties" that the image leaves open is closed.

Tests that cannot pass in this environment are skipped by name
(`TK_TEST_SKIP`); the lists and the reason for each test are at the top of
`.github/workflows/main.yml`. In short:

| Platform | Skipped | Reason |
|---|---|---|
| Linux, macOS | `unixWm-45.2`, `unixWm-45.4` | current libX11 writes only the flagged fields of `WM_NORMAL_HINTS` |
| Linux, macOS | `main-3.1` | expects the interactive prompt, stdin is not a terminal in CI |
| Linux, macOS | `unixfont-8.4`, `-8.6`, `-9.1`, `-9.2` | today's ISO 10646 fonts have glyphs for control characters |
| Linux, macOS | `focus-5.1` | focus between two applications under Xvfb, with and without window manager; not investigated |
| Linux, macOS | `send-8.16` | X error of a `send` to a non-existent window not handled in time (Ubuntu 22.04: always; macOS with twm: sometimes); cause not found yet |
| Windows | `textWind-13.2`, `textWind-13.9`, `winWm-5.1` | hard-coded font metrics, menu bar wrapping (rewritten in upstream 8.6) |

Failed tests are run once more (`TK_TEST_RETRY_FAILED=1`), because a few tests
fail randomly on the shared runners (helper processes, selection and
double-click timing); a test that fails twice fails the job, and unstable
tests are listed in the log.

## Known issues

- **Windows ARM64**: the test process once exited without any message during
  `grid.test` (release build); 15 runs of `grid.test` and 2 runs of the full
  suite on the same runner type did not reproduce it. Compare the occasional
  crash around `stack.test` in SASfit/tcl on the same runners.
- `focus-5.1` and `send-8.16` (X11) are skipped without a
  known cause, see `.github/workflows/main.yml`.
- `configure` warns "Different --prefix selected for Tk and Tcl": Tk and
  Tcl are separate packages here, which is intended. On macOS arm64 it also
  warns that it does not know how to enable 64-bit for arm64
  (`--enable-64bit`): it adds no flags then, and arm64 code is 64-bit
  anyway.
