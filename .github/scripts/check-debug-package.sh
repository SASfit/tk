#!/bin/sh
# Checks a debug package (CI, after the tests): it must contain the sources
# the debug information refers to (src/), and on macOS the debug information
# of wish (bin/wish8.4.dSYM). A debugger has to find a function's source
# lines through the package alone: the object files and sources of the
# build tree are hidden during the check.
#
# Usage: sh check-debug-package.sh <package.tar.xz>
# Run in the build directory (the source tree where build.sh ran).
# Linux needs gdb, macOS lldb and dwarfdump; Windows: only the files are
# checked.

set -e
pkgfile="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
builddir="$(pwd -P)"
tmp="${RUNNER_TEMP:-/tmp}"
# MSYS2: RUNNER_TEMP is a Windows path (D:\a\_temp), which tar would take
# for a remote host
! command -v cygpath > /dev/null || tmp="$(cygpath -u "$tmp")"
tmp="$tmp/debug-package-check"
rm -rf "$tmp"
mkdir -p "$tmp/pkg" "$tmp/hidden"
tar xJf "$pkgfile" -C "$tmp/pkg"
pkg="$(ls -d "$tmp"/pkg/*)"
src="$pkg/src"
plat="$(uname -s)"

echo "== $pkgfile"
cat "$src/README-debug.txt"
echo "source files: $(find "$src" -type f -name '*.[ch]' | wc -l)"
for f in generic/tkWindow.c generic/tkInt.h bitmaps/error.bmp; do
    [ -f "$src/$f" ] || { echo "ERROR: $f missing in src/"; exit 1; }
done
case "$plat" in
    MINGW*|MSYS*) [ -f "$src/win/tkWinWm.c" ] || { echo "ERROR: win/ missing"; exit 1; }
                  echo "OK (files only)"; exit 0;;
    *)            [ -f "$src/unix/tkUnixWm.c" ] || { echo "ERROR: unix/ missing"; exit 1; };;
esac

# hide the build tree's sources and object files
mv "$builddir/generic" "$builddir/unix" "$tmp/hidden/"
mkdir "$tmp/hidden/obj"
mv "$builddir"/*.o "$tmp/hidden/obj/"
restore() {
    mv "$tmp/hidden/generic" "$tmp/hidden/unix" "$builddir/"
    mv "$tmp/hidden/obj"/*.o "$builddir/"
}
trap restore EXIT

exe="$(find "$pkg/bin" -maxdepth 1 -type f -name 'wish*' | head -n 1)"
rc=0
if [ "$plat" = Darwin ]; then
    dwarfdump --uuid "$exe" "$exe.dSYM"
    [ "$(dwarfdump --uuid "$exe" | awk '{print $2}')" = \
      "$(dwarfdump --uuid "$exe.dSYM" | awk '{print $2}')" ] || { echo "ERROR: UUIDs differ"; rc=1; }
    echo "compile units in the dSYM: $(dwarfdump --debug-info "$exe.dSYM" | grep -c 'DW_TAG_compile_unit')"
    lldb --batch -o "settings set target.source-map $builddir $src" \
        -o "image lookup -v -n Tk_MainWindow" -o "source list -n Tk_MainWindow -c 3" \
        "$exe" > "$tmp/lldb.log" 2>&1 || true
    cat "$tmp/lldb.log"
    grep -q 'LineEntry: .*tkWindow.c' "$tmp/lldb.log" || { echo "ERROR: no line information (dSYM)"; rc=1; }
    grep -qE '^ *[0-9]+[[:space:]]+Tk_MainWindow\(' "$tmp/lldb.log" || { echo "ERROR: source not found"; rc=1; }
else
    gdb -batch -ex "set substitute-path $builddir $src" -ex "list Tk_MainWindow" -ex "info source" \
        "$exe" > "$tmp/gdb.log" 2>&1 || true
    cat "$tmp/gdb.log"
    grep -q "Located in $src/generic/tkWindow.c" "$tmp/gdb.log" || { echo "ERROR: source not found"; rc=1; }
    grep -qE '^[0-9]+[[:space:]]+Tk_MainWindow\(' "$tmp/gdb.log" || { echo "ERROR: source lines missing"; rc=1; }
fi
[ $rc = 0 ] && echo "OK"
exit $rc
