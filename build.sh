#!/bin/sh
#
# Configures, builds, installs and packages Tk (static library and wish).
# Debug packages also contain the sources the debug information refers to
# (src/) and, on macOS, the debug information of wish (bin/wish8.4.dSYM),
# see the end of this script.
#
# Usage: sh build.sh [release|debug] [cfgonly]
#
# Tk is built against Tcl: TCL_DIR is the directory with its tclConfig.sh.
# By default this is the prebuilt release package of
# https://github.com/SASfit/tcl downloaded by fetch_tcl.sh (tcl-dep/tcl/lib),
# whose tclConfig.sh also points to the Tcl sources of the same release (Tk
# includes private Tcl headers and its tests use Tcl's script library).
# A Tcl build directory (where SASfit/tcl's build.sh was run) works as well.
#
# Environment variables:
#   CC              compiler (default: clang)
#   CFLAGS          appended to the default compiler flags
#   TCL_DIR         directory with tclConfig.sh (default: tcl-dep/tcl/lib)
#   X11_DIR         prefix of the X11 headers and libraries (include/, lib/)
#                   if configure does not find them (Linux, macOS);
#                   default on macOS: /opt/X11 (XQuartz) if it exists
#   TK_EXTRA_WARNINGS  warning flags for compiling only (see below)
#   TAG_NAME        version string in the package name
#   PKG_NAME        name of the install dir and package (default: tk)

# abort if anything fails
set -e
# show commands
set -x

# compiler used for building, clang by default (as for Tcl)
cc_cmd="${CC:-clang}"

uname -a
for bin in make gcc clang ld ar ranlib windres dsymutil dwarfdump; do which $bin || true; done
"$cc_cmd" --version

pkgname="tk"
[ -z "$PKG_NAME" ] || pkgname="$PKG_NAME"
mode="$1"
step="$2"
[ -z "$mode" ] && mode="$BUILD_MODE" # use env var if empty
# target architecture of the compiler, e.g. x86_64, aarch64, arm64
arch="$("$cc_cmd" -dumpmachine | awk -F- '{print $1}')"
plat="$(uname -s)"
conf=
case "$(echo $plat | cut -d_ -f1)" in
    Linux)   plat=linux;  conf=unix/configure;;
    Darwin)  plat=macos;  conf=unix/configure;;
    MINGW64) plat=windows;conf=win/configure;;
esac

[ -z "$CC" ] || echo "Using CC=$CC"
[ -z "$CXX" ] || echo "Using CXX=$CXX"

# path of this script
scriptdir="$(cd "$(dirname "$0")" && pwd -P)"
# output dir
outdir="$scriptdir/$pkgname"
mkdir -p "$outdir"

# the Tcl build to build against
tcldir="${TCL_DIR:-$scriptdir/tcl-dep/tcl/lib}"
if [ ! -f "$tcldir/tclConfig.sh" ]; then
    echo "ERROR: no tclConfig.sh in '$tcldir', run fetch_tcl.sh or set TCL_DIR"
    exit 1
fi
tcldir="$(cd "$tcldir" && pwd -P)"

# add debug symbols?
DBG_ARGS=
if [ "$mode" = "debug" ]; then
    DBG_ARGS=--enable-symbols
    # macOS: dsymutil collects the debug information of wish into a .dSYM
    # (see below); stop now instead of producing an incomplete package
    if [ "$plat" = macos ]; then
        for bin in dsymutil dwarfdump; do
            if ! command -v $bin > /dev/null; then
                echo "ERROR: $bin not found (Xcode command line tools), needed for debug builds"
                exit 1
            fi
        done
    fi
fi

# X11 location (macOS: XQuartz installs to /opt/X11)
[ -n "$X11_DIR" ] || [ "$plat" != macos ] || [ ! -d /opt/X11 ] || X11_DIR=/opt/X11
set --
if [ -n "$X11_DIR" ] && [ "$plat" != windows ]; then
    set -- --x-includes="$X11_DIR/include" --x-libraries="$X11_DIR/lib"
fi

# absolute path, so that the build refers to its source and library
# directories by absolute paths (tests change the working directory)
sh "$scriptdir/$conf" --prefix="$outdir" --with-tcl="$tcldir" \
    --enable-static --disable-shared --enable-64bit --with-pic $DBG_ARGS "$@"

# Guard against a misconfigured build: when configure's test programs fail
# to compile (e.g. with Clang >= 16 or GCC >= 14), configure wrongly concludes
# that strtod() is buggy and replaces it by fixstrtod(), which only exists in
# a Tcl that was misconfigured the same way. Fail early with a clear message
# instead of a link error (or a silently imprecise build).
if grep -q 'strtod=fixstrtod' Makefile; then
    echo "ERROR: configure selected the strtod replacement (fixstrtod)."
    echo "This indicates failed configure tests, see config.log."
    exit 1
fi

# configuration only (e.g. 'sh build.sh release cfgonly'): stop here
[ "$step" != cfgonly ] || exit 0

# Additional warning flags for compiling only, e.g.
# TK_EXTRA_WARNINGS=-Werror=old-style-definition; they are appended to
# CFLAGS_WARNING at make time instead of CFLAGS, because configure would apply
# them to its test programs too (-Werror makes those fail and leads to a
# misconfigured build).
if [ -n "$TK_EXTRA_WARNINGS" ]; then
    warnflags="$(sed -n 's/^CFLAGS_WARNING[[:space:]]*=[[:space:]]*//p' Makefile)"
    set -- CFLAGS_WARNING="$warnflags $TK_EXTRA_WARNINGS"
else
    set --
fi

make -j 4 "$@"

make install "$@"

if [ "$mode" = "debug" ]; then
    # Sources for debugging: the debug information refers to the files of
    # this source tree by absolute paths ($scriptdir/generic/..., also
    # $scriptdir/unix/../generic/...), so src/ keeps the layout of the tree;
    # a debugger maps $scriptdir to src/ (see src/README-debug.txt).
    # bitmaps/: included by generic/tkBitmap.c.
    srcout="$outdir/src"
    rm -rf "$srcout"
    mkdir -p "$srcout"
    if [ "$plat" = windows ]; then
        srcdirs="generic win xlib bitmaps"
        builddir="$(cygpath -m "$scriptdir")"
    else
        srcdirs="generic unix bitmaps"
        builddir="$scriptdir"
    fi
    (cd "$scriptdir" && find $srcdirs -type f \( -name '*.c' -o -name '*.h' -o -name '*.bmp' \) \
        | sort | tar cf - -T -) | (cd "$srcout" && tar xf -)
    cat > "$srcout/README-debug.txt" <<EOF
Sources of this debug build of Tk, for debugging.

The debug information refers to the sources by the paths they had when
this package was built, below the directory
  $builddir
Map this directory to the directory of this file (here: <src>), e.g.:
  lldb: settings set target.source-map $builddir <src>
  gdb:  set substitute-path $builddir <src>

Tcl's headers (inline code, macros) are referred to below
  $builddir/tcl-dep/tcl/src
which corresponds to tcl/src/ in the Tcl package Tk was built with.
EOF
    if [ "$plat" = macos ]; then
        # The linker leaves the debug information of wish in the object
        # files of the build tree (the executable only refers to them);
        # dsymutil copies it into wish8.4.dSYM next to wish, where lldb
        # finds it (same UUID). It includes Tcl's debug information from
        # the debug package of Tcl.
        for exe in "$outdir"/bin/wish*; do
            case "$exe" in *.dSYM) continue;; esac
            [ -f "$exe" ] && [ ! -L "$exe" ] || continue
            rm -rf "$exe.dSYM"
            dsymutil "$exe" -o "$exe.dSYM"
            uuid_exe="$(dwarfdump --uuid "$exe" | awk '{print $2}')"
            uuid_dsym="$(dwarfdump --uuid "$exe.dSYM" | awk '{print $2}')"
            if [ -z "$uuid_exe" ] || [ "$uuid_exe" != "$uuid_dsym" ]; then
                echo "ERROR: UUID of $exe ($uuid_exe) and its dSYM ($uuid_dsym) differ"
                exit 1
            fi
        done
    fi
fi

chmod 755 "$outdir/lib/tkConfig.sh"
[ -z "$TAG_NAME" ] || ver="-$TAG_NAME"
tar Jcf "${pkgname}${ver}_${plat}_${arch}_${mode}.tar.xz" "$pkgname"
