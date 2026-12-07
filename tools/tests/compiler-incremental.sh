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
       signature
       dispatch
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
  export <record>, body-value, macro-value, signature-values,
         <dispatch-specific>, dispatch-value;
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

write_signature() {
  local return_declarations='primary :: <integer>' return_expression='input'
  if (( $# > 0 )); then
    return_declarations+=', secondary :: <integer>'
    return_expression="values(input, $1)"
  fi
  cat > signature.dylan <<DYLAN
Module: layout-provider

define function signature-values (input :: <integer>)
 => ($return_declarations)
  $return_expression
end function;
DYLAN
}

write_dispatch() {
  cat > dispatch.dylan <<'DYLAN'
Module: layout-provider

define class <dispatch-base> (<object>) end;
define class <dispatch-specific> (<dispatch-base>) end;

define open generic dispatch-value (input :: <object>) => (result :: <integer>);

define method dispatch-value (input :: <dispatch-base>) => (result :: <integer>)
  ignore(input);
  30
end method;

define sealed domain dispatch-value (<dispatch-base>);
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

begin
  let (primary, secondary) = signature-values(1);
  let input :: <dispatch-specific> = make(<dispatch-specific>);
  format-out("layout=%d body=%d macro=%d signature=(%d,%=) dispatch=%d\n",
             $record-size, body-value(1), macro-value(), primary, secondary,
             dispatch-value(input));
end;
DYLAN

build_and_check() {
  local mode=$1 edit=$2 expected actual
  shift 2
  printf -v expected 'layout=%s body=%s macro=%s signature=(1,%s) dispatch=%s' "$@"
  local scenario="$mode $edit"
  if [[ $mode == clean ]]; then
    remove_fixture_products
  fi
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

write_baseline() {
  write_layout 3
  write_body 10
  write_expansion 100
  write_signature
  write_dispatch
}

check_edits() {
  local mode=$1
  write_layout 7
  build_and_check "$mode" 'after aggregate edit' 7 11 100 '#f' 30

  write_body 20
  build_and_check "$mode" 'after function body edit' 7 21 100 '#f' 30

  write_expansion 200
  build_and_check "$mode" 'after macro edit' 7 21 200 '#f' 30

  write_signature 42
  build_and_check "$mode" 'after result signature edit' 7 21 200 42 30

  cat >> dispatch.dylan <<'DYLAN'

define method dispatch-value (input :: <dispatch-specific>) => (result :: <integer>)
  ignore(input);
  40
end method;
DYLAN
  build_and_check "$mode" 'after sealed domain method edit' 7 21 200 42 40
}

write_baseline
# File revision IDs use second-resolution timestamps.
touch -t 200001010000 layout.dylan body.dylan expansion.dylan signature.dylan dispatch.dylan
"$compiler" -build layout-provider
build_and_check 'baseline' 'without edits' 3 11 100 '#f' 30

check_edits incremental
write_baseline
check_edits clean
