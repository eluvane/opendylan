import contextlib
import io
import runpy
import sys
import types
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch


PACKAGE_PATH = Path(__file__).resolve().parents[1] / "lldb" / "dylan"
LLDB = types.SimpleNamespace(eSymbolTypeData=4, eBasicTypeChar=2, LLDB_INVALID_ADDRESS=-1)
DYLAN = types.ModuleType("dylan")
DYLAN.mangling = types.SimpleNamespace(**runpy.run_path(str(PACKAGE_PATH / "mangling.py")))
DYLAN.utils = types.SimpleNamespace(**runpy.run_path(str(PACKAGE_PATH / "utils.py")))
with patch.dict(sys.modules, {"lldb": LLDB, "dylan": DYLAN, "dylan.mangling": DYLAN.mangling}):
    ACCESSORS = runpy.run_path(str(PACKAGE_PATH / "accessors.py"))
    with patch.dict(sys.modules, {"dylan.accessors": types.SimpleNamespace(**ACCESSORS)}):
        COMMANDS = runpy.run_path(str(PACKAGE_PATH / "commands.py"))


class BreakGenericFunctionTests(unittest.TestCase):
    def test_exact_binding_and_entry_addresses(self):
        debugger = Mock()
        target = debugger.GetSelectedTarget.return_value
        symbols = target.FindSymbols.return_value
        symbols.GetSize.return_value = 1
        symbol = symbols.GetContextAtIndex.return_value.GetSymbol.return_value
        address = symbol.GetStartAddress.return_value
        address.GetLoadAddress.return_value = 0x100
        data = target.CreateValueFromAddress.return_value
        generic_function = data.AddressOf.return_value.Cast.return_value
        generic_function.GetError.return_value.Fail.return_value = False
        methods = Mock(return_value=[object(), object()])
        entry_point = Mock(side_effect=[0x200, 0x300, 0x200, 0x300])

        command = COMMANDS["dylan_break_gf"]
        with patch.dict(command.__globals__, {
            "dylan_generic_function_methods": methods,
            "dylan_method_entry_point": entry_point,
        }), contextlib.redirect_stdout(io.StringIO()):
            command(debugger, "size:dylan:dylan SIZE:DYLAN:DYLAN", None, {})

        self.assertEqual(target.FindSymbols.call_args_list, [call("KsizeVKd", LLDB.eSymbolTypeData)] * 2)
        self.assertEqual(methods.call_args_list, [call(generic_function)] * 2)
        self.assertEqual(
            target.BreakpointCreateByAddress.call_args_list,
            [call(0x200), call(0x300), call(0x200), call(0x300)],
        )
        target.CreateValueFromExpression.assert_not_called()
        target.BreakpointCreateByName.assert_not_called()

    def test_method_list_traversal(self):
        list_elements = ACCESSORS["dylan_list_elements"]
        mangle = DYLAN.mangling.dylan_mangle_wrapper
        empty = Mock(wrapper=mangle("<empty-list>", "dylan", "dylan"))
        first = Mock(wrapper=mangle("<pair>", "dylan", "dylan"))
        second = Mock(wrapper=first.wrapper)
        first.GetValueAsUnsigned.return_value = 0x100
        second.GetValueAsUnsigned.return_value = 0x200
        first.members = ["first", second]
        second.members = ["second", empty]
        with patch.dict(list_elements.__globals__, {
            "dylan_object_wrapper_symbol_name": lambda value: value.wrapper,
            "dylan_slot_element": lambda value, slot: value.members[slot],
        }):
            self.assertEqual(list_elements(first), ["first", "second"])
            second.members[1] = first
            with self.assertRaisesRegex(ValueError, "Invalid Dylan list"):
                list_elements(first)
            second.members[1] = Mock(wrapper=None)
            with self.assertRaisesRegex(ValueError, "Invalid Dylan list"):
                list_elements(first)

    def test_generic_methods_can_be_stored_in_a_vector(self):
        generic_methods = ACCESSORS["dylan_generic_function_methods"]
        method_vector = Mock()
        method_vector.GetError.return_value.Success.return_value = True
        vector_elements = Mock(return_value=[object(), object()])
        list_elements = Mock()
        with patch.dict(generic_methods.__globals__, {
            "dylan_slot_element": Mock(return_value=method_vector),
            "dylan_is_simple_vector": Mock(return_value=True),
            "dylan_vector_elements": vector_elements,
            "dylan_list_elements": list_elements,
        }):
            self.assertEqual(generic_methods(object()), vector_elements.return_value)
        vector_elements.assert_called_once_with(method_vector)
        list_elements.assert_not_called()
