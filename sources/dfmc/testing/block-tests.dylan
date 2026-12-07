Module: dfmc-testing
License: See License.txt in this distribution for details.

define test test-block-exception-cleanup-order ()
  let events = make(<stretchy-vector>);
  let condition = make(<division-by-zero-error>);
  let result
    = block ()
        block ()
          error(condition);
        cleanup
          add!(events, #"inner-cleanup");
        end;
      cleanup
        add!(events, #"outer-cleanup");
      exception (caught :: <division-by-zero-error>)
        assert-true(caught == condition);
        add!(events, #"caught");
        #"returned"
      end;
  assert-equal(#[#"inner-cleanup", #"outer-cleanup", #"caught"], events);
  assert-equal(#"returned", result);

  let cleanup-count = 0;
  let result
    = block ()
        error(condition);
      cleanup
        cleanup-count := cleanup-count + 1;
        error("Cleanup condition");
      exception (<division-by-zero-error>)
        #"body"
      exception (<simple-error>)
        #"cleanup"
      end;
  assert-equal(1, cleanup-count);
  assert-equal(#"cleanup", result);

  let result
    = block (exit)
        error(condition);
      cleanup
        exit(#"cleanup-exit");
      exception (<division-by-zero-error>)
        #"caught"
      end;
  assert-equal(#"cleanup-exit", result);
end test;

define test test-block-exception-parallel-handlers ()
  assert-signals(<simple-error>,
                 block ()
                   signal(make(<simple-error>))
                 exception (e :: <simple-error>)
                   signal(e)
                 exception (e :: <error>)
                   "this should not be executed"
                 end,
                 "other exception clauses should not be in effect when any one of them is executed");

  let condition = make(<simple-error>);
  let result
    = block ()
        block ()
          error(condition);
        exception (<simple-error>, test: method (caught) caught == condition end)
          error(condition);
        exception (<error>)
          #"sibling"
        end;
      exception (<simple-error>)
        #"outer"
      end;
  assert-equal(#"outer", result);
end test;

define not-inline function maybe-exit-test-block
    (exit-block :: <function>, exit? :: <boolean>)
  if (exit?)
    exit-block(#"exited");
  end;
end function;

define test test-block-exception-values ()
  let condition = make(<division-by-zero-error>);
  let (#rest normal)
    = block ()
        values(#f, 17);
      exception (<division-by-zero-error>)
        #"caught"
      end;
  assert-equal(#[#f, 17], normal);

  let (#rest no-values)
    = block ()
        values()
      exception (<division-by-zero-error>)
        #"caught"
      end;
  assert-equal(#[], no-values);

  let (#rest empty-return)
    = block (exit)
        maybe-exit-test-block(exit, #f);
        values()
      end;
  assert-equal(#[], empty-return);

  let (#rest false-return)
    = block (exit)
        maybe-exit-test-block(exit, #f);
        #f
      end;
  assert-equal(#[#f], false-return);

  let (#rest returned)
    = block ()
        error(condition);
      exception (<division-by-zero-error>)
        values(19, #f, 23)
      end;
  assert-equal(#[19, #f, 23], returned);

  let (#rest empty-result)
    = block ()
        error(condition);
      exception (<division-by-zero-error>)
        values()
      end;
  assert-equal(#[], empty-result);

  let (#rest exited)
    = block (exit)
        error(condition);
      exception (<division-by-zero-error>)
        exit(#"named-exit", 29)
      end;
  assert-equal(#[#"named-exit", 29], exited);
end test;

define suite block-exception-suite ()
  test test-block-exception-cleanup-order;
  test test-block-exception-parallel-handlers;
  test test-block-exception-values;
end suite;
