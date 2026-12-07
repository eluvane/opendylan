#!/bin/sh
set -eu

djam=$(command -v "${1:-djam}")
case "$djam" in
  /*) ;;
  *) djam="$PWD/$djam" ;;
esac
jamfiles=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"

export PKG_CONFIG_LIBDIR="$work"
unset PKG_CONFIG_PATH PKG_CONFIG_SYSROOT_DIR

cat > oddr-empty.pc <<'EOF'
Name: oddr-empty
Description: Package with no flags
Version: 1
EOF
cat > oddr-flags.pc <<'EOF'
Name: oddr-flags
Description: Package with compile and link flags
Version: 1
Cflags: -I/oddr-fixture/include -DODDR_FLAGS=1
Libs: -L/oddr-fixture/lib -loddr
EOF

cat > fixture.jam <<'EOF'
include $(SYSTEM_BUILD_SCRIPTS)/posix-build.jam ;

CCFLAGS = ;
LINKLIBS = ;
SOURCE_GRIST = pkg-config-test ;
target = [ FGristFiles fixture.o ] ;
if $(PKG_CONFIG_OPTION) = --cflags {
  ObjectPkgConfigCcFlags fixture.c : $(PACKAGE) ;
} else {
  LinkPkgConfigLibraries $(target) : $(PACKAGE) ;
}

actions CaptureFlags
{
  printf '%s\n' "cflags=$(CCFLAGS:E=)" "libs=$(LINKLIBS:E=)" > "$(<)"
}
Depends all : $(target) ;
CaptureFlags $(target) ;
EOF

run_jam() {
  "$djam" -s "SYSTEM_BUILD_SCRIPTS=$jamfiles" -s "PKG_CONFIG_OPTION=$1" \
    -s "PACKAGE=$2" -f fixture.jam
}

check_flags() {
  rm -f fixture.o
  case "$1" in
    --cflags) printf 'cflags=%s\nlibs=\n' "$3" ;;
    --libs) printf 'cflags=\nlibs=%s\n' "$3" ;;
  esac > expected
  run_jam "$1" "$2"
  diff -u expected fixture.o
}

for option in --cflags --libs; do
  flags=$(pkg-config "$option" oddr-flags)
  test -n "$flags"
  check_flags "$option" oddr-flags "$flags"

  flags=$(pkg-config "$option" oddr-empty)
  test -z "$flags"
  check_flags "$option" oddr-empty "$flags"

  rm -f fixture.o
  if run_jam "$option" oddr-missing > jam.log 2>&1; then
    cat jam.log >&2
    printf 'Jam succeeded with a missing package for %s\n' "$option" >&2
    exit 1
  fi
  grep -F "pkg-config $option failed for oddr-missing" jam.log
  test ! -e fixture.o
done
