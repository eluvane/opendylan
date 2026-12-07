import argparse
import json
import subprocess
from pathlib import Path


def method_locations(debugger, target, binding):
    import lldb

    before = {breakpoint.GetID() for breakpoint in target.breakpoint_iter()}
    result = lldb.SBCommandReturnObject()
    debugger.GetCommandInterpreter().HandleCommand(f"dylan-break-gf {binding}", result)
    if not result.Succeeded():
        raise ValueError(f"{binding}: {result.GetError()}")

    addresses = set()
    for breakpoint in target.breakpoint_iter():
        if breakpoint.GetID() in before:
            continue
        if not breakpoint.GetNumResolvedLocations():
            raise ValueError(f"{binding}: unresolved breakpoint {breakpoint.GetID()}")
        for location in breakpoint:
            if location.IsResolved():
                addresses.add(location.GetAddress().GetLoadAddress(target))
    if not addresses or lldb.LLDB_INVALID_ADDRESS in addresses:
        raise ValueError(f"{binding}: no valid method breakpoint locations")
    return addresses


def check_case_insensitive_lookup(debugger, _command, result, _internal_dict):
    import lldb

    target = debugger.GetSelectedTarget()
    startup = target.GetBreakpointAtIndex(0)
    if (target.GetProcess().GetState() != lldb.eStateStopped
            or not startup.GetHitCount()):
        result.SetError("The candidate compiler did not stop at its Dylan main function.")
        return

    try:
        lowercase = method_locations(debugger, target, "size:dylan:dylan")
        uppercase = method_locations(debugger, target, "SIZE:DYLAN:DYLAN")
        if lowercase != uppercase:
            raise ValueError("The two spellings returned different method locations.")
    except ValueError as error:
        result.SetError(str(error))
    else:
        result.AppendMessage(f"Both spellings reached {len(lowercase)} method locations.")


def __lldb_init_module(debugger, _internal_dict):
    debugger.HandleCommand(
        "command script add -f check_case_insensitive_lookup.check_case_insensitive_lookup"
        " check-case-insensitive-lookup"
    )


def main():
    parser = argparse.ArgumentParser(description="Check Dylan name lookup in LLDB.")
    parser.add_argument("compiler", type=Path)
    compiler = parser.parse_args().compiler.resolve(strict=True)
    probe = Path(__file__).resolve()
    helper = probe.with_name("dylan")
    subprocess.run(
        [
            "lldb", "--batch", "--no-lldbinit",
            "-o", "settings set target.disable-aslr false",
            "-o", f"command script import {json.dumps(str(helper))}",
            "-o", f"command script import {json.dumps(str(probe))}",
            "-o", "breakpoint set --name KmainYconsole_environmentVdylan_compilerI",
            "-o", "run -version",
            "-o", "check-case-insensitive-lookup",
            "--", str(compiler),
        ],
        check=True,
        timeout=60,
    )


if __name__ == "__main__":
    main()
