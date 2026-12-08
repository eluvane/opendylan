module: dfmc-testing

define suite dfmc-test-suite ()
  test optimization-trace-test;
  test test-float-primitive-folding;
  test test-single-float-vector-division;
  test test-float-division-cleanup;
  test test-local-rest-values;
  test test-dispatch-keyword-arguments;
  test test-wildcard-prefix-match;
  test test-nested-macro-case-bindings;
  test test-strict-macro-part-splitting;
  test test-property-list-key-specs;
  test test-template-fragment-continuations;
  test test-definition-fragment-tokens;
  test test-top-level-initializer-order;
  test test-limited-integer-closures;
  test test-limited-integer-locals;
  suite block-exception-suite;
  suite dfmc-typist-algebra-suite;
  suite dfmc-typist-inference-suite;
  suite dfmc-execution-suite;
  suite dfmc-flow-graph-environment-suite;
end;

define function callback-handler (#rest args)
  format-out("%=\n", args);
end function callback-handler;

define function main()
  let project = find-project("dylan");
  open-project-compiler-database(project,
                                 warning-callback: callback-handler,
                                 error-handler: callback-handler);

  run-test-application(dfmc-test-suite);
end;

main();
