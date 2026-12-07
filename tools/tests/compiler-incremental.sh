#!/usr/bin/env bash
set -eu

compiler=$(command -v "${1:-dylan-compiler}")
compiler=$(cd "$(dirname "$compiler")" && pwd)/$(basename "$compiler")
stage_root=${OPEN_DYLAN_USER_ROOT:-}
workspace=$(mktemp -d)
workspace=$(cd "$workspace" && pwd -P)
trap 'rm -rf -- "$workspace"' EXIT
cd "$workspace"

export OPEN_DYLAN_USER_ROOT="$workspace/root"
export OPEN_DYLAN_USER_INSTALL="$OPEN_DYLAN_USER_ROOT"
export OPEN_DYLAN_USER_BUILD="$OPEN_DYLAN_USER_ROOT/build"

mkdir -p registry/generic
printf '%s\n' 'abstract://dylan/layout-provider.lid' > registry/generic/layout-provider
printf '%s\n' 'abstract://dylan/layout-client.lid' > registry/generic/layout-client
export OPEN_DYLAN_USER_REGISTRIES="$PWD/registry${OPEN_DYLAN_USER_REGISTRIES:+:$OPEN_DYLAN_USER_REGISTRIES}"

cat > layout-provider.lid <<'LID'
Library: layout-provider
Target-Type: dll
Files: provider-library
       layout
       body
       expansion
LID
cat > provider-library.dylan <<'DYLAN'
Module: dylan-user

define library layout-provider
  use common-dylan;
  use c-ffi;
  export layout-provider;
end library;

define module layout-provider
  use common-dylan;
  use c-ffi;
  export <record>, body-value, macro-value;
end module;
DYLAN

write_layout() {
  cat > layout.dylan <<DYLAN
Module: layout-provider

define C-struct <record>
  array slot payload :: <C-unsigned-char>, length: $1, getter: #f, setter: #f;
end C-struct;
DYLAN
}

write_body() {
  cat > body.dylan <<DYLAN
Module: layout-provider

define inline function body-value (input :: <integer>) => (result :: <integer>)
  input + $1
end function;
DYLAN
}

write_expansion() {
  cat > expansion.dylan <<DYLAN
Module: layout-provider

define macro macro-value
  { macro-value () } => { $1 }
end macro;
DYLAN
}

cat > layout-client.lid <<'LID'
Library: layout-client
Target-Type: executable
Files: client-library
       client
LID
cat > client-library.dylan <<'DYLAN'
Module: dylan-user

define library layout-client
  use common-dylan;
  use c-ffi;
  use layout-provider;
end library;

define module layout-client
  use common-dylan;
  use simple-format;
  use c-ffi;
  use layout-provider;
end module;
DYLAN
cat > client.dylan <<'DYLAN'
Module: layout-client

define constant $record-size = size-of(<record>);
format-out("layout=%d body=%d macro=%d\n", $record-size, body-value(1), macro-value());
DYLAN

build_and_check() {
  local scenario=$1 expected=$2 actual
  printf 'Building %s\n' "$scenario"
  "$compiler" -build layout-client
  actual=$(LD_LIBRARY_PATH="$OPEN_DYLAN_USER_ROOT/lib${stage_root:+:$stage_root/lib}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    "$OPEN_DYLAN_USER_ROOT/bin/layout-client")
  if [[ $actual != "$expected" ]]; then
    printf 'Expected "%s" for %s, got "%s"\n' "$expected" "$scenario" "$actual" >&2
    return 1
  fi
}

remove_fixture_products() {
  local library
  # Retain shared dependency products across the clean builds of the fixture.
  for library in layout-client layout-provider; do
    rm -rf -- "${OPEN_DYLAN_USER_BUILD:?}/$library"
    rm -f -- "$OPEN_DYLAN_USER_ROOT/databases/$library.ddb" \
      "$OPEN_DYLAN_USER_ROOT/bin/$library" "$OPEN_DYLAN_USER_ROOT/bin/$library.dbg" \
      "$OPEN_DYLAN_USER_ROOT/lib/$library.mkf" "$OPEN_DYLAN_USER_ROOT/lib/lib$library."*
  done
}

write_layout 3
write_body 10
write_expansion 100
touch -t 200001010000 layout.dylan body.dylan expansion.dylan
"$compiler" -build layout-provider
build_and_check 'baseline' 'layout=3 body=11 macro=100'

write_layout 7
build_and_check 'incremental after aggregate edit' 'layout=7 body=11 macro=100'

write_body 20
build_and_check 'incremental after function body edit' 'layout=7 body=21 macro=100'

write_expansion 200
build_and_check 'incremental after macro edit' 'layout=7 body=21 macro=200'

write_body 10
write_expansion 100
remove_fixture_products
build_and_check 'clean after aggregate edit' 'layout=7 body=11 macro=100'

write_body 20
remove_fixture_products
build_and_check 'clean after function body edit' 'layout=7 body=21 macro=100'

write_expansion 200
remove_fixture_products
build_and_check 'clean after macro edit' 'layout=7 body=21 macro=200'
