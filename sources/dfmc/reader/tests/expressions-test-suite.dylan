Module: dfmc-reader-test-suite
License: See License.txt in this distribution for details.

define test variable-name-test ()
  let f = read-fragment("x");
  assert-true(instance?(f, <variable-name-fragment>));
  assert-equal(f.fragment-name, #"x");
end test variable-name-test;

define test not-unary-operator-test ()
  let f = read-fragment("~x");
  assert-true(instance?(f, <unary-operator-call-fragment>));
  assert-equal(f.fragment-function.fragment-name, #"~");
  assert-equal(f.fragment-arguments.size, 1);
  let f-arg = f.fragment-arguments.first;
  assert-true(instance?(f-arg, <variable-name-fragment>));
  assert-equal(f-arg.fragment-name, #"x");
end test not-unary-operator-test;

define test negative-unary-operator-test ()
  let f = read-fragment("-x");
  assert-true(instance?(f, <unary-operator-call-fragment>));
  // The function name is transformed during reading into
  // "negative". See initialize on <unary-operator-call-fragment>.
  assert-equal(f.fragment-function.fragment-name, #"negative");
  assert-equal(f.fragment-arguments.size, 1);
  let f-arg = f.fragment-arguments.first;
  assert-true(instance?(f-arg, <variable-name-fragment>));
  assert-equal(f-arg.fragment-name, #"x");
end test negative-unary-operator-test;

define function verify-binary-operator
    (code :: <string>, operator :: <symbol>)
 => ()
  let f = read-fragment(code);
  assert-true(instance?(f, <binary-operator-call-fragment>));
  assert-equal(f.fragment-function.fragment-name, operator);
  assert-equal(f.fragment-arguments.size, 2);
  let f-x-arg = f.fragment-arguments.first;
  assert-true(instance?(f-x-arg, <variable-name-fragment>));
  assert-equal(f-x-arg.fragment-name, #"x");
  let f-1-arg = f.fragment-arguments.second;
  verify-literal(f-1-arg, 1, <integer-fragment>);
end function verify-binary-operator;

define test binary-+-test ()
  verify-binary-operator("x + 1", #"+");
end test binary-+-test;

define test binary---test ()
  verify-binary-operator("x - 1", #"-");
end test binary---test;

define test binary-*-test ()
  verify-binary-operator("x * 1", #"*");
end test binary-*-test;

define test binary-/-test ()
  verify-binary-operator("x / 1", #"/");
end test binary-/-test;

define  test binary-^-test ()
  verify-binary-operator("x ^ 1", #"^");
end test binary-^-test;

define test binary-=-test ()
  verify-binary-operator("x = 1", #"=");
end test binary-=-test;

define test binary-==-test ()
  verify-binary-operator("x == 1", #"==");
end test binary-==-test;

define test binary-~=-test ()
  verify-binary-operator("x ~= 1", #"~=");
end test binary-~=-test;

define test binary-~==-test ()
  verify-binary-operator("x ~== 1", #"~==");
end test binary-~==-test;

define test binary-<-test ()
  verify-binary-operator("x < 1", #"<");
end test binary-<-test;

define test binary-<=-test ()
  verify-binary-operator("x <= 1", #"<=");
end test binary-<=-test;

define test binary->-test ()
  verify-binary-operator("x > 1", #">");
end test binary->-test;

define test binary->=-test ()
  verify-binary-operator("x >= 1", #">=");
end test binary->=-test;

define test binary-operator-precedence-test ()
  let comparison = read-fragment("x < 2 * 3 + 4");
  assert-instance?(<binary-operator-call-fragment>, comparison);
  assert-equal(#"<", comparison.fragment-function.fragment-name);
  let sum = comparison.fragment-arguments.second;
  assert-instance?(<binary-operator-call-fragment>, sum);
  assert-equal(#"+", sum.fragment-function.fragment-name);
  assert-equal("2 * 3 + 4", get-source(sum));
  let product = sum.fragment-arguments.first;
  assert-instance?(<binary-operator-call-fragment>, product);
  assert-equal(#"*", product.fragment-function.fragment-name);
  assert-equal("2 * 3", get-source(product));
end test;

define test binary-operator-associativity-test ()
  let call = read-fragment("x(1 - 2 - 3, 1 ^ 2 ^ 3)");
  assert-instance?(<prefix-call-fragment>, call);
  let difference = call.fragment-arguments.first;
  let power = call.fragment-arguments.second;
  assert-instance?(<binary-operator-call-fragment>, difference);
  assert-instance?(<binary-operator-call-fragment>, power);
  assert-equal("1 - 2", get-source(difference.fragment-arguments.first));
  assert-equal("2 ^ 3", get-source(power.fragment-arguments.second));
end test;

define test call-argument-list-test ()
  for (source in #("x()", "x(1)", "x(1, 2)", "x(count: 2)", "x(1, count: 2)"),
       expected in #(#(), #(1), #(1, 2), #(#"count", 2), #(1, #"count", 2)))
    let call = read-fragment(source);
    assert-instance?(<prefix-call-fragment>, call);
    assert-equal(expected, map(fragment-value, call.fragment-arguments));
  end for;
end test;

define test escaped-name-test ()
  let f = read-fragment("\\+");
  assert-true(instance?(f, <escaped-name-fragment>));
  assert-equal(f.fragment-name, #"+");
end test escaped-name-test;

define function verify-hash-literal-function-call
    (code :: <string>, fn :: <symbol>, arg :: <string>) => ()
  let f = read-fragment(code);
  assert-true(instance?(f, <prefix-call-fragment>));
  assert-equal(f.fragment-function.fragment-name, fn);
  assert-equal(f.fragment-arguments.size, 1);
  let arg1 = f.fragment-arguments[0];
  assert-true(instance?(arg1, <string-fragment>));
  assert-equal(arg1.fragment-value, arg);
end function;

define test hash-literal-ast-test ()
  verify-hash-literal-function-call("#:foo:bar", #"foo-parser", "bar");
  verify-hash-literal-function-call("#:foo:{\nbar\n}", #"foo-parser", "\nbar\n");
end test;

define suite expressions-test-suite ()
  test variable-name-test;
  test not-unary-operator-test;
  test negative-unary-operator-test;
  test binary-+-test;
  test binary---test;
  test binary-*-test;
  test binary-/-test;
  test binary-^-test;
  test binary-=-test;
  test binary-==-test;
  test binary-~=-test;
  test binary-~==-test;
  test binary-<-test;
  test binary-<=-test;
  test binary->-test;
  test binary->=-test;
  test binary-operator-precedence-test;
  test binary-operator-associativity-test;
  // This doesn't test &, | and := yet.
  test call-argument-list-test;
  test escaped-name-test;
  test hash-literal-ast-test;
end suite expressions-test-suite;
