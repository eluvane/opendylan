#!/bin/sh
set -eu

djam=$(command -v "${1:-djam}")
case "$djam" in
  /*) ;;
  *) djam="$PWD/$djam" ;;
esac
cc=$(command -v "${CC:-cc}")
jamfiles=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
work=$(CDPATH='' cd -- "$work" && pwd -P)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir -p source/include build

cat > fixture.jam <<'EOF'
include $(SYSTEM_BUILD_SCRIPTS)/posix-build.jam ;

SOURCE_GRIST = header-test ;
SEARCH_SOURCE = source ;
SUBDIR = source ;
LOCATE_TARGET = build ;

DylanLibraryCSources header-test : fixture.c ;
DylanLibraryCHeaders header-test : $(FIXTURE_ROOT)/source/include/value.h
                                  legacy.h missing-legacy.h ;
Depends all : [ FGristFiles fixture.o ] ;
EOF

cat > source/fixture.c <<'EOF'
#define FIXTURE_HEADER "include/value.h"
#include FIXTURE_HEADER
#include "legacy.h"

int fixture_value(void)
{
    return VALUE + LEGACY_VALUE;
}
EOF

cat > check.c <<'EOF'
#include <stdio.h>

int fixture_value(void);

int main(void)
{
    printf("%d\n", fixture_value());
    return 0;
}
EOF

run_jam() {
  "$djam" -s "SYSTEM_BUILD_SCRIPTS=$jamfiles" -s "FIXTURE_ROOT=$work" \
    -s "CC=$cc" -f fixture.jam
}

check_value() {
  "$cc" check.c build/fixture.o -o check
  actual=$(./check)
  if [ "$actual" != "$1" ]; then
    printf 'Expected fixture value %s, got %s\n' "$1" "$actual" >&2
    exit 1
  fi
}

printf '#define VALUE 11\n' > source/include/value.h
printf '#define LEGACY_VALUE 20\n' > source/legacy.h
touch -t 200001010000 source/fixture.c source/include/value.h source/legacy.h
run_jam
check_value 31

touch -d 2001-01-01T00:00:00Z build/fixture.o
cp -p build/fixture.o original.o
run_jam
test ! build/fixture.o -nt original.o

printf '#define VALUE 12\n' > source/include/value.h
touch -d 2001-01-01T00:00:00.500000Z source/include/value.h
if [ ! source/include/value.h -nt build/fixture.o ]; then
  printf 'The fixture requires subsecond file timestamps\n' >&2
  exit 1
fi
run_jam
check_value 32

touch -t 200301010000 build/fixture.o
printf '#define LEGACY_VALUE 23\n' > source/legacy.h
touch -t 200401010000 source/legacy.h
run_jam
check_value 35

rm build/fixture.o
run_jam
check_value 35
