import argparse
import json
import subprocess
from pathlib import Path


FIRST_BINDING = "probe-value:lldb-lookup-fixture:lldb-lookup-fixture"
SECOND_BINDING = "PROBE-VALUE:LLDB-LOOKUP-FIXTURE:Lldb-Lookup-Fixture"
first_lookup = None


def method_locations(target, known_breakpoints):
    import lldb

    created = set()
    addresses = set()
    for breakpoint in target.breakpoint_iter():
        number = breakpoint.GetID()
        if number in known_breakpoints:
            continue
        if breakpoint.GetNumLocations() != 1 or breakpoint.GetNumResolvedLocations() != 1:
            raise ValueError(f"Breakpoint {number} should have one resolved location.")
        address = breakpoint.GetLocationAtIndex(0).GetAddress().GetLoadAddress(target)
        if address == lldb.LLDB_INVALID_ADDRESS:
            raise ValueError(f"Breakpoint {number} should have a valid load address.")
        created.add(number)
        addresses.add(address)
    if len(created) != 2 or len(addresses) != 2:
        raise ValueError("Expected two distinct method breakpoint locations.")
    return created, addresses


def check_case_insensitive_lookup(debugger, command, result, _internal_dict):
    import lldb

    global first_lookup
    target = debugger.GetSelectedTarget()
    startup = target.GetBreakpointAtIndex(0)
    if (target.GetProcess().GetState() != lldb.eStateStopped
            or not startup.GetHitCount()):
        result.SetError("The lookup fixture did not stop at its Dylan main function.")
        return

    try:
        if command.strip() == "first":
            first_lookup = method_locations(target, {startup.GetID()})
            result.AppendMessage("First spelling reached two method locations.")
        elif command.strip() == "second" and first_lookup is not None:
            known_breakpoints, first_addresses = first_lookup
            _, second_addresses = method_locations(target, known_breakpoints | {startup.GetID()})
            if first_addresses != second_addresses:
                raise ValueError("The two spellings returned different method locations.")
            result.AppendMessage("Both spellings reached the same two method locations.")
        else:
            raise ValueError("Check the first spelling before the second spelling.")
    except ValueError as error:
        result.SetError(str(error))


def __lldb_init_module(debugger, _internal_dict):
    debugger.HandleCommand(
        "command script add -f check_case_insensitive_lookup.check_case_insensitive_lookup"
        " check-case-insensitive-lookup"
    )


def main():
    parser = argparse.ArgumentParser(description="Check Dylan name lookup in LLDB.")
    parser.add_argument("fixture", type=Path)
    fixture = parser.parse_args().fixture.resolve(strict=True)
    probe = Path(__file__).resolve()
    helper = probe.with_name("dylan")
    subprocess.run(
        [
            "lldb", "--batch", "--no-lldbinit",
            "-o", "settings set target.disable-aslr false",
            "-o", f"command script import {json.dumps(str(helper))}",
            "-o", f"command script import {json.dumps(str(probe))}",
            "-o", "breakpoint set --name KmainVlldb_lookup_fixtureI",
            "-o", "run",
            "-o", f"dylan-break-gf {FIRST_BINDING}",
            "-o", "check-case-insensitive-lookup first",
            "-o", f"dylan-break-gf {SECOND_BINDING}",
            "-o", "check-case-insensitive-lookup second",
            "--", str(fixture),
        ],
        check=True,
        timeout=60,
    )


if __name__ == "__main__":
    main()
