Module: dylan-user
License: See License.txt in this distribution for details.

define library big-integers-test-suite-app
  use dylan;
  use common-dylan;
  use generic-arithmetic;
  use big-integers;
  use testworks;
end library big-integers-test-suite-app;

define module big-integers-test-suite-app
  use generic-arithmetic-common-dylan;
  use dylan-arithmetic, import: { $minimum-integer }, prefix: "dylan/";
  use machine-words, import: { $machine-word-size };
  use testworks;
end module big-integers-test-suite-app;
