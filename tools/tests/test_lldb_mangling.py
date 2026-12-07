import runpy
import unittest
from pathlib import Path


mangling_path = Path(__file__).resolve().parents[1] / 'lldb' / 'dylan' / 'mangling.py'
dylan_mangle_binding = runpy.run_path(str(mangling_path))['dylan_mangle_binding']


class DylanManglingTests(unittest.TestCase):
    def test_size_lookup_is_case_insensitive(self):
        for spelling in ("size:dylan:dylan", "SIZE:DYLAN:DYLAN"):
            with self.subTest(spelling=spelling):
                self.assertEqual(dylan_mangle_binding(*spelling.split(":")), "KsizeVKd")

    def test_dylan_module_abbreviation_is_case_insensitive(self):
        for module, library in (
            ('DYLAN', 'dylan'),
            ('dylan', 'DYLAN'),
            ('Dylan', 'Dylan'),
        ):
            with self.subTest(module=module, library=library):
                self.assertEqual(
                    dylan_mangle_binding('element', module, library), 'KelementVKd'
                )

    def test_equal_module_and_library_ignore_case(self):
        self.assertEqual(
            dylan_mangle_binding('run-test-application', 'Testworks', 'testworks'),
            'Krun_test_applicationVtestworks',
        )

    def test_lowercase_dylan_namespace(self):
        self.assertEqual(dylan_mangle_binding('ELEMENT', 'dylan', 'dylan'), 'KelementVKd')

    def test_distinct_module_and_library(self):
        self.assertEqual(
            dylan_mangle_binding('print-object', 'Print', 'IO'), 'Kprint_objectYprintVio'
        )
