#!/bin/sh
#
# Downloads the Tcl that Tk is built against: the prebuilt release package
# of https://github.com/SASfit/tcl for this platform and build mode.
#
# Since v8.4.21-sasfit.6 the packages contain, in tcl/src/, the parts of the
# Tcl source tree that Tk needs, with the source tree's folder layout: the
# private headers (Tk includes tclInt.h), the script library (used by Tk's
# tests) and doc/man.macros, win/cat.c (used by Tk's Makefiles). The
# installed tclConfig.sh points to it (TCL_SRC_DIR).
#
# tclConfig.sh contains the install path of the machine that built the
# package (TCL_PREFIX; TCL_SRC_DIR lies below it); it is replaced by the
# local path. The TCL_BUILD_* values still name the build machine's build
# directory; Tk's configure uses them only for a Tcl build directory (with
# a Makefile), not for an installed Tcl.
#
# Usage: sh fetch_tcl.sh [release|debug]
#
# Environment variables:
#   TCL_REF      release tag of SASfit/tcl (default below)
#   CC           compiler, to determine the target architecture as build.sh
#                does (default: clang)
#   BUILD_MODE   release or debug, if not given as argument
#   TCL_DEP_DIR  download directory (default: tcl-dep next to this script)
#
# Result: $TCL_DEP_DIR/tcl/lib/tclConfig.sh; build.sh uses this directory as
# TCL_DIR by default.

set -e

tclref="${TCL_REF:-v8.4.21-sasfit.6}"
repo="https://github.com/SASfit/tcl"

mode="$1"
[ -n "$mode" ] || mode="${BUILD_MODE:-release}"
case "$mode" in
    release|debug) ;;
    *) echo "ERROR: invalid mode '$mode' (release|debug)"; exit 1;;
esac

# platform and architecture as in build.sh (and in SASfit/tcl's build.sh,
# which names the packages)
cc_cmd="${CC:-clang}"
arch="$("$cc_cmd" -dumpmachine | awk -F- '{print $1}')"
case "$(uname -s | cut -d_ -f1)" in
    Linux)   plat=linux;;
    Darwin)  plat=macos;;
    MINGW64) plat=windows;;
    *) echo "ERROR: unsupported platform '$(uname -s)'"; exit 1;;
esac

scriptdir="$(cd "$(dirname "$0")" && pwd -P)"
depdir="${TCL_DEP_DIR:-$scriptdir/tcl-dep}"
pkg="tcl-${tclref#v}_${plat}_${arch}_${mode}.tar.xz"

echo "Tcl $tclref: $pkg -> $depdir"
rm -rf "$depdir"
mkdir -p "$depdir"
curl -fsSL --retry 3 -o "$depdir/$pkg" "$repo/releases/download/$tclref/$pkg"
tar -xJf "$depdir/$pkg" -C "$depdir"
rm "$depdir/$pkg"

if [ ! -f "$depdir/tcl/src/generic/tclInt.h" ] || \
   [ ! -f "$depdir/tcl/src/library/init.tcl" ]; then
    echo "ERROR: the package has no Tcl sources in tcl/src/" \
         "(needs SASfit/tcl v8.4.21-sasfit.6 or newer)"
    exit 1
fi

# replace the install path of the build machine in tclConfig.sh
cfg="$depdir/tcl/lib/tclConfig.sh"
oldprefix="$(sed -n "s/^TCL_PREFIX='\(.*\)'\$/\1/p" "$cfg")"
newprefix="$(cd "$depdir/tcl" && pwd)"
if [ -z "$oldprefix" ]; then
    echo "ERROR: no TCL_PREFIX in $cfg"
    exit 1
fi
mv "$cfg" "$cfg.orig"
sed -e "s|$oldprefix|$newprefix|g" "$cfg.orig" > "$cfg"
chmod 755 "$cfg"

echo "TCL_DIR=$(dirname "$cfg")"
grep -E "^TCL_(VERSION|PATCH_LEVEL|DBGX|PREFIX|SRC_DIR|LIB_SPEC)=" "$cfg"
