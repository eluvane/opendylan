import os
import sys
import types
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'lldb'))
try:
  import lldb.formatters.Logger
except ImportError:
  lldb = types.ModuleType('lldb')
  lldb.formatters = types.ModuleType('lldb.formatters')
  lldb.formatters.Logger = types.ModuleType('lldb.formatters.Logger')
  for module in (lldb, lldb.formatters, lldb.formatters.Logger):
    sys.modules[module.__name__] = module

from dylan.summaries import dylan_value_summary


class Target:
  def __init__(self, address_size):
    self.address_size = address_size

  def GetAddressByteSize(self):
    return self.address_size


class Value:
  def __init__(self, tagged_integer, address_size):
    self.tagged_integer = tagged_integer
    self.target = Target(address_size)

  def GetTarget(self):
    return self.target

  def GetValueAsUnsigned(self):
    return self.tagged_integer


class IntegerSummaryTest(unittest.TestCase):
  def assert_integer_summaries(self, address_size):
    word_bits = address_size * 8
    mask = (1 << word_bits) - 1
    limit = 1 << (word_bits - 3)
    for integer in (-1, -limit, 0, 1, limit - 1):
      tagged_integer = ((integer << 2) | 1) & mask
      value = Value(tagged_integer, address_size)
      self.assertEqual(dylan_value_summary(value, {}),
                       '{<integer>: %s}' % integer)

  def test_32_bit_target(self):
    self.assert_integer_summaries(4)

  def test_64_bit_target(self):
    self.assert_integer_summaries(8)


if __name__ == '__main__':
  unittest.main()
