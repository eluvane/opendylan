#!/usr/bin/env bash
set -eu

compiler=$(command -v "${1:-dylan-compiler}")
compiler=$(cd "$(dirname "$compiler")" && pwd)/$(basename "$compiler")
stage_root=${OPEN_DYLAN_USER_ROOT:-}
workspace=$(mktemp -d)
trap 'rm -rf -- "$workspace"' EXIT
cd "$workspace"

mkdir -p registry/generic
printf '%s\n' 'abstract://dylan/layout-provider.lid' > registry/generic/layout-provider
printf '%s\n' 'abstract://dylan/layout-client.lid' > registry/generic/layout-client
export OPEN_DYLAN_USER_REGISTRIES="$PWD/registry${OPEN_DYLAN_USER_REGISTRIES:+:$OPEN_DYLAN_USER_REGISTRIES}"

cat > layout-provider.lid <<'LID'
Library: layout-provider
Target-Type: dll
Files: provider-library
       layout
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
  export <record>;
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
format-out("%d\n", $record-size);
DYLAN

build_and_check() {
  local expected=$1 actual
  "$compiler" -build layout-client
  actual=$(LD_LIBRARY_PATH="$OPEN_DYLAN_USER_ROOT/lib${stage_root:+:$stage_root/lib}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" \
    "$OPEN_DYLAN_USER_ROOT/bin/layout-client")
  if [[ $actual != "$expected" ]]; then
    printf 'Expected size %s in %s, got "%s"\n' "$expected" "$OPEN_DYLAN_USER_ROOT" "$actual" >&2
    return 1
  fi
}

export OPEN_DYLAN_USER_ROOT="$workspace/incremental"
write_layout 3
touch -t 200001010000 layout.dylan
"$compiler" -build layout-provider
build_and_check 3
write_layout 7
build_and_check 7

export OPEN_DYLAN_USER_ROOT="$workspace/clean"
build_and_check 7
