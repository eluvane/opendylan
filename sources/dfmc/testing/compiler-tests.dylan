Module:   dfmc-testing
Author:   Jonathan Bachrach, Keith Playford, Paul Haahr
Copyright:    Original Code is Copyright (c) 1995-2004 Functional Objects, Inc.
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

define test optimization-trace-test (tags: #["optimization-trace"])
  let events = make(<stretchy-vector>);
  with-testing-context (#f)
    dynamic-bind (*progress-stream* = #f,
                  *demand-load-library-only?* = #f,
                  *trace-dfm-outputter* = identity,
                  *trace-dfm-file* = #"scratch-source",
                  *trace-dfm-callback* = method (event) add!(events, event) end)
      compile-template
        ("define method trace-call (callback :: <function>, x)\n"
         "  callback(x)\n"
         "end method;\n",
         compiler: compile-library-until-optimized);
    end;
  end;

  assert-true(any?(method (event) get-property(event, #"type") == #"start-phase-for-code" end,
                   events));
  assert-true(every?(method (event) get-property(event, #"file") = "scratch-source" end,
                     events));
  assert-true(any?(method (event)
                     get-property(event, #"type") == #"optimization-phase"
                       & get-property(event, #"pass") == #"worklist"
                       & instance?(get-property(event, #"elapsed-microseconds"), <integer>)
                   end,
                   events));
  assert-true(any?(method (event)
                     get-property(event, #"reason") == #"worklist-drained"
                       & get-property(event, #"budget") = 10000
                       & get-property(event, #"count") > 0
                   end,
                   events));
  for (pass in #[#"inlining", #"type-inference"],
       reason in #[#"no-inline-target", #"general-call-result"])
    assert-true(any?(method (event)
                       get-property(event, #"pass") == pass
                         & get-property(event, #"reason") == reason
                         & get-property(event, #"source-file") = "scratch-source"
                         & instance?(get-property(event, #"line"), <integer>)
                     end,
                     events));
  end;
end test;

define test test-float-primitive-folding (tags: #["primitive-folding"])
  with-testing-context (#f)
    let single = make-raw-literal(1.75s0);
    let double = make-raw-literal(-1.75d0);
    assert-instance?(<&raw-single-float>, single);
    assert-instance?(<&raw-double-float>, double);

    let convert-single = primitive-value(dylan-value(#"primitive-single-float-as-integer"));
    let convert-double = primitive-value(dylan-value(#"primitive-double-float-as-integer"));
    assert-equal(1, ^raw-object-value(convert-single(compile-stage(single))));
    assert-equal(-1, ^raw-object-value(convert-double(compile-stage(double))));
  end;
end test;

define constant <single-float-triple> = limited(<vector>, of: <single-float>, size: 3);

define not-inline function divide-single-float-triple! (v :: <single-float-triple>) => ()
  v[0] := v[1] / 40.0s0;
  v[1] := v[2] / 40.0s0;
  v[2] := v[0] / 40.0s0;
end function;

define test test-single-float-vector-division (tags: #["float-vector-division"])
  let v = make(<single-float-triple>, fill: 0.0s0);
  v[0] := 1.0s0;
  v[1] := 2.0s0;
  v[2] := 3.0s0;
  divide-single-float-triple!(v);
  assert-equal(0.05s0, v[0]);
  assert-equal(0.075s0, v[1]);
  assert-equal(0.00125s0, v[2]);
end test;

define not-inline function record-float-division (divisor :: <double-float>)
 => (events :: <stretchy-vector>)
  let events = make(<stretchy-vector>);
  block ()
    block ()
      add!(events, 1.0d0 / divisor);
    cleanup
      add!(events, #"cleanup");
    end block;
  exception (<division-by-zero-error>)
    add!(events, #"caught");
  end block;
  events
end function;

define not-inline function discard-float-division (divisor :: <single-float>) => ()
  1.0s0 / divisor;
end function;

define test test-float-division-cleanup
    (tags: #["float-division-cleanup"], when: method () $platform-name == #"x86_64-linux" end)
  assert-equal(#[2.0d0, #"cleanup"], record-float-division(0.5d0));
  assert-equal(#[#"cleanup", #"caught"], record-float-division(0.0d0));
  assert-signals(<division-by-zero-error>, discard-float-division(-0.0s0));
  assert-signals(<division-by-zero-error>, 1.0d0 / 0.0d0);
end test;

define constant <closure-integer> = limited(<integer>, min: -2, max: 2);

define not-inline function make-limited-integer-closures
    (state :: <closure-integer>) => (read-state :: <function>, write-state :: <function>)
  values(method () => (value :: <closure-integer>, opposite :: <closure-integer>)
           values(state, -state)
         end method,
         method (value :: <closure-integer>) => (new-value :: <closure-integer>)
           state := value
         end method)
end function;

define test test-limited-integer-closures (tags: #["closure-representation"])
  let (read-first, write-first) = make-limited-integer-closures(-2);
  let read-second = make-limited-integer-closures(2);
  let (#rest initial) = read-first();
  assert-equal(#[-2, 2], initial);

  write-first(1);
  let (#rest updated) = read-first();
  assert-equal(#[1, -1], updated);
  let (#rest unchanged) = read-second();
  assert-equal(#[2, -2], unchanged);
end test;

define constant <signed-local-integer> = limited(<integer>, min: -256, max: 255);
define constant <unsigned-local-integer> = limited(<integer>, min: 0, max: 255);

define not-inline function update-limited-integer-locals
    (signed-value :: <signed-local-integer>, unsigned-value :: <unsigned-local-integer>,
     new-signed :: <signed-local-integer>, new-unsigned :: <unsigned-local-integer>)
 => (before-signed :: <signed-local-integer>, before-unsigned :: <unsigned-local-integer>,
     after-signed :: <signed-local-integer>, after-unsigned :: <unsigned-local-integer>)
  let before-signed = signed-value;
  let before-unsigned = unsigned-value;
  signed-value := new-signed;
  unsigned-value := new-unsigned;
  values(before-signed, before-unsigned, signed-value, unsigned-value)
end function;

define test test-limited-integer-locals (tags: #["closure-representation"])
  let (#rest actual) = update-limited-integer-locals(-256, 200, -255, 255);
  assert-equal(#[-256, 200, -255, 255], actual);
end test;

define not-inline function gather-merged-values
    (use-fixed? :: <boolean>, producer :: <function>)
 => (result :: <simple-object-vector>)
  let (#rest result)
    = if (use-fixed?)
        values(1, 2)
      else
        producer()
      end if;
  result
end function;

define not-inline function remaining-applied-values
    (arguments :: <simple-object-vector>) => (result :: <simple-object-vector>)
  let (first, #rest result) = apply(values, arguments);
  ignore(first);
  result
end function;

define not-inline function gather-first-two-values
    (use-fixed? :: <boolean>, arguments :: <simple-object-vector>)
 => (result :: <simple-object-vector>)
  let (first, second)
    = if (use-fixed?)
        values(1, 2)
      else
        apply(values, arguments)
      end if;
  vector(first, second)
end function;

define test test-local-rest-values (tags: #["llvm-local-rest-values"])
  let zero-values = method () values() end;
  let one-value = method () values(#"only") end;
  let pair-values = method () values(3, 4) end;
  let triple-values = method () values(5, 6, 7) end;
  assert-equal(#[1, 2], gather-merged-values(#t, triple-values));
  assert-equal(#[], gather-merged-values(#f, zero-values));
  assert-equal(#[#"only"], gather-merged-values(#f, one-value));
  assert-equal(#[3, 4], gather-merged-values(#f, pair-values));
  assert-equal(#[5, 6, 7], gather-merged-values(#f, triple-values));
  assert-equal(#[2, 3], remaining-applied-values(#[1, 2, 3]));
  assert-equal(#[], remaining-applied-values(#[1]));
  assert-equal(#[], remaining-applied-values(#[]));
  assert-equal(#[1, 2], gather-first-two-values(#t, #[]));
  assert-equal(#[3, 4], gather-first-two-values(#f, #[3, 4, 5]));
  assert-equal(#[3, #f], gather-first-two-values(#f, #[3]));
  assert-equal(#[#f, #f], gather-first-two-values(#f, #[]));
end test;

define open generic dispatch-with-marker (a, b, c, #key marker) => (value);

define method dispatch-with-marker (a :: <integer>, b, c, #key marker) => (value)
  marker
end method;

define not-inline function call-or-report-arguments
    (operation :: <function>, arguments :: <simple-object-vector>)
  block ()
    apply(operation, arguments)
  exception (condition :: <simple-error>)
    let details = condition-format-arguments(condition);
    if (details.size = 2 & details.first == operation)
      details[1]
    end
  end
end function;

define test test-dispatch-keyword-arguments ()
  let required = #[#"a", #"b", #"c"];
  let with-keyword = #[#"a", #"b", #"c", #"marker", #"supplied"];
  assert-equal(required, call-or-report-arguments(dispatch-with-marker, required));
  assert-equal(with-keyword, call-or-report-arguments(dispatch-with-marker, with-keyword));
  assert-equal(#"supplied",
               call-or-report-arguments(dispatch-with-marker,
                                        #[1, #"b", #"c", #"marker", #"supplied"]));
  assert-equal(6, dispatch-with-marker(1, #"b", #"c", marker: 6));
end test;

define macro wildcard-prefix-match
  { wildcard-prefix-match (?prefix:* ending-with ?last:token) }
    => { vector(?prefix ?last) }
  { wildcard-prefix-match (?unmatched:*) }
    => { #f }
end macro;

define test test-wildcard-prefix-match ()
  let ending-with = 20;
  assert-equal(#[10, 20, 30],
               wildcard-prefix-match(10, ending-with, ending-with 30));
  assert-equal(#[30], wildcard-prefix-match(ending-with 30));
  assert-false(wildcard-prefix-match(10, 20));
end test;

define test test-nested-macro-case-bindings ()
  let input = #{ (10, (20; 30; 40), 50) };
  let captured
    = macro-case (input)
        { (?first:token,
           (?second:token; ?third:token; ?fourth:token),
           ?last:token) }
          => vector(fragment-value(third),
                    fragment-value(first),
                    fragment-value(second),
                    fragment-value(last),
                    fragment-value(fourth));
      end macro-case;
  assert-equal(#[30, 10, 20, 50, 40], captured);
end test;

define test test-strict-macro-part-splitting ()
  let first-token = make-literal-fragment(10);
  let second-token = make-literal-fragment(20);
  let tokens = list(first-token, second-token);
  for (matcher in list(match-body-part-strict, match-list-part-strict),
       separator in list(make-semicolon-fragment(), make-comma-fragment()))
    let (missing?, after-missing, before-missing) = matcher(tokens);
    assert-true(missing?);
    assert-true(after-missing == #() & before-missing == #());
    for (suffix in list(#(), list(second-token)))
      let input = pair(first-token, pair(separator, suffix));
      let (failed?, after, before) = matcher(input);
      assert-false(failed?);
      assert-true(after == suffix);
      assert-true(before ~== input);
      assert-true(before.first == first-token & before.tail == #());
    end for;
  end for;
end test;

define test test-property-list-key-specs ()
  let key = make(<keyword-syntax-symbol-fragment>, value: #"option");
  let first-value = make-literal-fragment(10);
  let second-value = make-literal-fragment(20);
  let default-value = make-literal-fragment(30);
  let tokens = list(key, first-value, make-comma-fragment(), key, second-value);
  let defaults = 0;
  local method default-thunk ()
    defaults := defaults + 1;
    default-value
  end method;
  let (failure, remains, parsed, #rest matches)
    = match-property-list(tokens, #"*",
                          #"option", #"token", #f,
                          #"option", list(#"token"), #f,
                          #"absent", #"token", default-thunk);
  assert-false(failure);
  assert-true(remains == #());
  assert-equal(tokens, parsed);
  assert-equal(3, size(matches));
  assert-equal(list(first-value), matches[0]);
  assert-equal(list(list(first-value), list(second-value)), matches[1]);
  assert-true(matches[2] == default-value);
  assert-equal(1, defaults);
  for (partial in list(#(#"truncated"), #(#"truncated", #"token")),
       default-count from 2)
    let details
      = block ()
          apply(match-property-list, tokens, #f,
                #"absent", #"token", default-thunk, partial);
          #f
        exception (condition :: <simple-error>)
          condition-format-arguments(condition)
        end block;
    assert-equal(list(size(partial)), details);
    assert-equal(default-count, defaults);
  end for;
end test;

define test test-template-fragment-continuations ()
  let first-token = make-literal-fragment(10);
  let inner-token = make-literal-fragment(20);
  let last-token = make-literal-fragment(30);
  let parens
    = make-parens-fragment(list(make(<template>, fragments: #()),
                                list(inner-token, #())));
  let input
    = list(make(<sequence-fragment>, fragments: #()),
           make(<template>, fragments: list(first-token)),
           parens,
           make(<sequence-fragment>, fragments: list(list(last-token))));
  let (failed?, parsed)
    = parse-template-fragments-as($start-fragment-constraint, input);
  assert-false(failed?);
  assert-equal(3, size(parsed));
  assert-true(parsed[0] == first-token);
  let parsed-parens = parsed[1];
  assert-true(fragment-left-delimiter(parsed-parens)
                == fragment-left-delimiter(parens));
  let inner = fragment-nested-fragments(parsed-parens);
  assert-equal(1, size(inner));
  assert-true(inner.first == inner-token);
  assert-true(fragment-right-delimiter(parsed-parens)
                == fragment-right-delimiter(parens));
  assert-true(parsed[2] == last-token);
end test;

define test test-definition-fragment-tokens ()
  let define-word = dylan-variable-name(#"method");
  let modifier-tokens
    = list(dylan-variable-name(#"inline"), dylan-variable-name(#"sealed"));
  let body-tokens
    = list(dylan-variable-name(#"sample-method"), make-parens-fragment(#()));
  for (modifiers in list(#(), modifier-tokens))
    for (body in list(#(), body-tokens))
      let fragment = make(<body-definition-fragment>,
                          modifiers: modifiers, define-word: define-word,
                          body-fragment: body);
      let tokens = call-as-fragment-tokens(fragment);
      let marker-and-body = tokens;
      for (modifier in modifiers)
        assert-true(marker-and-body.head == modifier);
        marker-and-body := marker-and-body.tail;
      end for;
      assert-instance?(<end-of-modifiers-marker>, marker-and-body.head);
      assert-true(marker-and-body.tail == body);
      let fresh-tokens = call-as-fragment-tokens(fragment);
      assert-true(marker-and-body.head ~== fresh-tokens[size(modifiers)]);
    end for;
  end for;
end test;

define macro record-initializer-order-definer
  { define record-initializer-order ?:name end }
    => { define constant ?name = make(<stretchy-vector>);
         add!(?name, 1);
         begin end;
         begin
           add!(?name, 2);
           add!(?name, 3);
         end;
         add!(?name, 4) }
end macro;

define record-initializer-order top-level-initializer-order end;

define test test-top-level-initializer-order ()
  assert-equal(#[1, 2, 3, 4], top-level-initializer-order);
end test;

define compiler-test reference
  = #{ i=(1, 1) & p=(#f, #f) & p=(#t, #t)
       /* & p=(\+, \+) & p=(#[1], #[1]) */ };

define compiler-test definition
  = #{ define constant x = 1;
       i=(x, 1) };

define compiler-test global-assignment
  = #{ define variable y = 1;
       i=((y := 2), 2) &
       i=(y, 2) };

define compiler-test \begin
  = #{ p=(begin end, #f) &
       i=(begin 1 end, 1) &
       i=(begin 1; 2 end, 2) &
       i=(begin 1; 2; 3 end, 3) &
       i=(begin 1; begin 2 end end, 2) };

define compiler-test primitive
  = #{ define constant z = i+(1, 3);
       i=(z, 4) &
       i=(i+(1, 2), 3) &
       i>(2, 1) &
       i<(1, 2)
       /* &
          %true?(primitive-machine-word-equals?(
                   primitive-machine-word-add(integer-as-raw(1), integer-as-raw(2)),
                   integer-as-raw(3))) &
          %false?(%raw-machine-word-greater-than?(integer-as-raw(1), integer-as-raw(2))) &
           %true?(%raw-machine-word-less-than?(integer-as-raw(1), integer-as-raw(2))) &
           i=(primitive-vector-element(#[1], integer-as-raw(0)), 1) */
       };

define compiler-test \if
  = #{ i=(if (#t) 1 else 2 end, 1) &
       i=(if (#f) 1 else 2 end, 2) &
       i=(if (#t) begin 1; 2 end else 3 end, 2) &
       i=(if (i=(1, 2)) 3 else 4 end, 4) };

define compiler-test scope
  = #{ i=(begin let a = 1; let b = i+(a, 1); b end, 2) &
       i=(begin let a = 1; let a = i-(a, 1); a end, 0) };

define compiler-test call
  = #{ p=((method () end)(), #f) &
       i=((method (x) 1 end)(2), 1) &
       i=((method (x) x end)(1), 1) &
       i=((method (x, y) x end)(1, 2), 1) &
       i=((method (x) (method (y) y end)(x) end)(1), 1) &
       i=((method (p?, x, y) if (p?) x else y end end)(#t, 1, 0), 1) &
       i=((method (p?, x, y) if (p?) x else y end end)(#f, 1, 0), 0)  };

define compiler-test rest-call
  = #{ i=(primitive-vector-size((method (#rest x) x end)()), 0) &
       i=(primitive-vector-element((method (#rest x) x end)(1), 0), 1) &
       i=(primitive-vector-element((method (x, #rest y) y end)(1, 2), 0), 2) &
       i=((method (x, #rest y) x end)(1, 2), 1) &
       i=(primitive-vector-size((method (x, y, #rest z) z end)(1, 2, 3)), 1) };

define compiler-test key-call
  = #{ p=((method (#key x) x end)(), #f) &
       i=((method (#key x = 0) x end)(), 0) &
       i=((method (#key x) x end)(x: 1), 1) &
       i=((method (#key x, y) x end)(x: 1), 1) &
       i=((method (#key x, y) y end)(y: 1), 1) &
       i=((method (#key x = 0) x end)(x: 1), 1)  /* &
       i=((method (#key x = 0, y = x) y end)(x: 1), 1) */ };

define compiler-test key-rest-call
  = #{ i=(primitive-vector-size((method (#rest r, #key x) r end)()), 0) &
       i=(primitive-vector-size((method (#rest r, #key x) r end)(x: 1)), 2) &
       p=(primitive-vector-element((method (#rest r, #key x) r end)(x: 1), 0), #"x") &
       i=(primitive-vector-element((method (#rest r, #key x) r end)(x: 1), 1), 1) &
       i=((method (#rest r, #key x) x end)(x: 1), 1) };

define compiler-test apply
  = #{ i=(apply(method (x) x end, #[1]), 1) &
       i=(apply(method (x, y) x end, 1, #[2]), 1) &
       i=(apply(method (x, y) y end, 1, #[2]), 2) &
       i=(apply(method (x, y) x end, #[1, 2]), 1) &
       i=(apply(method (x, y) y end, #[1, 2]), 2) &
       begin
         i=(primitive-vector-element(apply(method (#rest x) x end, #[1]), 0), 1) &
         i=(primitive-vector-element(apply(method (#rest x) x end, 1, #[2]), 0), 1) &
         i=(primitive-vector-element(apply(method (#rest x) x end, 1, #[2]), 1), 2) &
         i=(primitive-vector-size(apply(method (#rest x) x end, 1, #[2])), 2) &
         i=(apply(method (x, #rest y) x end, #[1]), 1) &
         i=(primitive-vector-element(apply(method (x, #rest y) y end, 1, #[2]), 0), 2) &
         i=(apply(method (x, #rest y) x end, #[1, 2]), 1) &
         i=(primitive-vector-element(apply(method (x, #rest y) y end, #[1, 2]), 0), 2)
       end };

define compiler-test recursion
  = #{ define constant f =
         method (n) if (i<(n, 1)) 1 else i*(n, f(i-(n, 1))) end end;
       i=(f(1), 1) &
       i=(f(2), 2) &
       i=(f(3), 6) &
       i=(f(4), 24) };

define compiler-test closure
  = #{ i=((method (x) (method () x end)() end)(1), 1) &
       i=(((method (x) (method () x end) end)(1))(), 1) &
       i=((method (x) (method () x := i+(x, 1) end)() end)(0), 1) &
       i=(((method (x) (method () x := i+(x, 1) end) end)(0))(), 1) };

define compiler-test labels
  = #{ i=(begin
            local
              method f () g() end method,
              method g () 1 end method;
            f()
          end, 1) &
       i=(begin
            local
              method f (x) g(x) end method,
              method g (y) y end method;
            f(1)
          end, 1) &
       i=(begin
            local
              method f (n) if (i<(n, 1)) 1 else i*(n, f(i-(n, 1))) end end;
            f(4)
          end,
          24) &
       i=(begin
            local method f (n, r)
              if (i<(n, 1)) r else f(i-(n, 1), i*(n, r)) end
            end method;
            f(4, 1)
          end,
          24) &
       i=(begin
            local
              method f (x) if (i<(x, 10)) g(i+(x, 2)) else x end end method,
              method g (y) f(i-(y, 1)) end method;
            f(1)
          end,
          10) &
       begin
         local method f (n, x, y)
           if (i>(n, 0)) f(i-(n, 1), y, x) else x end
         end method;
         i=(f(0, 1, 2), 1) & i=(f(1, 1, 2), 2) & i=(f(2, 1, 2), 1)
       end &
       i=(begin
            let f = method (self, x, y)
                      if (i=(x, 0))
                        y
                      else
                        self(self, i-(x, 1), i+(y, 1))
                      end if
                    end method;
            f(f, 4, 0)
          end,
          4) };

define compiler-test bind-exit
  = #{ i=(block (return) return(1) end, 1) &
       i=(block (return) return(1); 2 end, 1) &
       i=(block (return) i+(return(1), 2) end, 1) &
       i=(block (return) (method (r) r(1) end)(return) end, 1) };

define compiler-test unwind-protect
  = #{ i=(block () 1 cleanup 2 end, 1) &
       i=(block (return) return(1) cleanup 2 end, 1) &
       i=(block (return)
            return(1)
          cleanup
            block ()
              return(1)
            cleanup
              return(3)
            end
          end,
          3) &
       i=(begin
            let a = 1;
            block (return)
              return(1)
            cleanup
              a := 2
            end;
            a
          end,
          2) &
       i=(block (a)
            block (b)
              block (c)
                c(0)
              cleanup
                a(13)
              end
            cleanup
              b(42)
            end
          end,
          42) };

define compiler-test multiple-values
  = #{ p=(values(), #f) &
       i=(values(1), 1) &
       begin let (x, y) = values(3, 2); i=(x, 3) & i=(y, 2) end &
       begin
         let (x, y, z, none) = values(1, 2, 3);
         i=(x, 1) & i=(y, 2) & i=(z, 3) & p=(none, #f)
       end &
       begin let (x, y, z, none)
               = block () values(1, 2, 3) cleanup values(4, 5) end;
             i=(x, 1) & i=(y, 2) & i=(z, 3) & p=(none, #f)
       end &
       begin let (x, y, z, none)
               = block () values(1, 2, 3) afterwards values(4, 5) end;
             i=(x, 1) & i=(y, 2) & i=(z, 3) & p=(none, #f)
       end };

define compiler-test slot-init-expression
 = #{ define variable s-i-e-v = 0;
      define class <s-i-e-c> (<object>)
        slot s-i-e-s-1 = (s-i-e-v := s-i-e-v + 1);
      end;
      i=(s-i-e-s-1(make(<s-i-e-c>)), 1) &
      i=(s-i-e-s-1(make(<s-i-e-c>)), 2) &
      i=(s-i-e-s-1(make(<s-i-e-c>)), 3) };
