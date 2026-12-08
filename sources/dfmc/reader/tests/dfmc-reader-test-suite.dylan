Module: dfmc-reader-test-suite
License: See License.txt in this distribution for details.

define function get-token-as-string
    (source :: <string>) => (token :: <string>, builder :: <fragment-builder>)
  let contents = as(<byte-vector>, source);
  let fragment = get-token(make-lexer(source));
  fragment.fragment-source-location.source-location-string
end function;

define test lex-integer-test ()
  let (tok, kind) = get-token-as-string("123,abc");
  assert-equal(tok, "123");
end test lex-integer-test;

define test lex-string-test ()
  assert-equal(get-token-as-string("\"abc\"...."), "\"abc\"");
end test lex-string-test;

define test lex-multi-line-string-test ()
//  assert-equal(get-token-as-string("\"\"\"abc\"\"\"...."), "\"\"\"abc\"\"\"",
//               "basic triple-quoted string");
  assert-equal("\"\"\"ab\nc\"\"\"", get-token-as-string("\"\"\"ab\nc\"\"\"...."),
               "embedded newline");
  // assert-equal(get-token-as-string("\"\"\"ab\"\nc\"\"\""), "\"\"\"ab\"\nc\"\"\"",
  //              "embedded double quote before newline");
  // assert-equal(get-token-as-string("\"\"\"ab\"\"\nc\"\"\""), "\"\"\"ab\"\"\nc\"\"\"",
  //              "two embedded double quotes before newline");
  // assert-equal(get-token-as-string("\"\"\"ab\"\n \"\nc\"\"\""), "\"\"\"ab\"\n \"\nc\"\"\"",
  //              "embedded double quotes on different lines");
end test lex-multi-line-string-test;

define function verify-token-range
    (token :: <byte-string>, start-line :: <integer>, start-column :: <integer>,
     end-line :: <integer>, end-column :: <integer>,
     start-type :: <type>, end-type :: <type>)
  let newlines = make(<byte-string>, size: start-line - 1, fill: '\n');
  let padding = make(<byte-string>, size: start-column, fill: ' ');
  let source = concatenate(newlines, padding, token, ",");
  let fragment = get-token(make-lexer(source));
  let location = fragment.fragment-source-location;
  assert-instance?(start-type, location.source-location-start-offset);
  assert-instance?(end-type, location.source-location-end-offset);
  assert-equal(vector(start-line, start-column),
               vector(location.source-location-start-line, location.source-location-start-column));
  assert-equal(vector(end-line, end-column),
               vector(location.source-location-end-line, location.source-location-end-column));
  assert-equal(token, location.source-location-string);
  fragment
end function;

define test test-token-column-boundaries ()
  verify-token-range("x", 1, 4094, 1, 4095, <small-source-offset>, <small-source-offset>);
  verify-token-range("x", 1, 4095, 1, 4096, <small-source-offset>, <big-source-offset>);
  verify-token-range("x", 1, 4096, 1, 4097, <big-source-offset>, <big-source-offset>);
end test;

define test test-token-line-boundaries ()
  verify-token-range("x", 65535, 0, 65535, 1, <small-source-offset>, <small-source-offset>);
  verify-token-range("x", 65536, 0, 65536, 1, <big-source-offset>, <big-source-offset>);
  verify-token-range("\"\"\"a\nb\"\"\"", 65535, 0, 65536, 4,
                     <small-source-offset>, <big-source-offset>);
end test;

define test test-compact-token-range-boundaries ()
  let short-name = make(<byte-string>, size: 127, fill: 'x');
  let long-name = make(<byte-string>, size: 128, fill: 'x');
  let compact = verify-token-range(short-name, 2047, 127, 2047, 254,
                                   <small-source-offset>, <small-source-offset>);
  assert-instance?(<integer>, compact.fragment-source-position);

  let next-line = verify-token-range(short-name, 2048, 127, 2048, 254,
                                     <small-source-offset>, <small-source-offset>);
  let next-column = verify-token-range(short-name, 2047, 128, 2047, 255,
                                       <small-source-offset>, <small-source-offset>);
  let longer-token = verify-token-range(long-name, 2047, 127, 2047, 255,
                                        <small-source-offset>, <small-source-offset>);
  for (fragment in vector(next-line, next-column, longer-token))
    assert-false(instance?(fragment.fragment-source-position, <integer>));
  end;
end test;

define test test-token-after-comments-and-whitespace ()
  let lexer = make-lexer("x\n // first\n /* second\n    */\n  y");
  assert-equal("x", get-source(get-token(lexer)));
  let fragment = get-token(lexer);
  let location = fragment.fragment-source-location;
  assert-equal(5, location.source-location-start-line);
  assert-equal(2, location.source-location-start-column);
  assert-equal(5, location.source-location-end-line);
  assert-equal(3, location.source-location-end-column);
  assert-equal("y", location.source-location-string);
  assert-instance?(<eof-marker>, get-token(lexer));
end test;

define test test-mixed-whitespace-ranges ()
  let whitespace = "\t \f\r\n \t ";
  let lexer = make-lexer(concatenate(whitespace, "x,\f"));
  let fragment = get-token(lexer);
  let location = fragment.fragment-source-location;
  assert-equal("x", location.source-location-string);
  assert-equal(#[2, 3], vector(location.source-location-start-line,
                               location.source-location-start-column));
  assert-instance?(<comma-fragment>, get-token(lexer));

  let eof = get-token(lexer);
  assert-instance?(<eof-marker>, eof);
  let location = eof.fragment-source-location;
  assert-equal(#[2, 6], vector(location.source-location-start-line,
                               location.source-location-start-column));

  block ()
    get-token(make-lexer(concatenate(whitespace, "\0")));
    assert-true(#f, "expected invalid token after whitespace");
  exception (condition :: <invalid-token>)
    let location = condition.condition-source-location;
    assert-equal(#[2, 3], vector(location.source-location-start-line,
                                 location.source-location-start-column));
    assert-equal(#[2, 3], vector(location.source-location-end-line,
                                 location.source-location-end-column));
  end;
end test;

define test test-otherwise-transition ()
  expect-condition(<error>,
                   make-transition-table(vector(#(#"otherwise" . #"bar"),
                                                #(#"otherwise" . #"baz"))),
                   "only one otherwise clause is allowed");

  expect-condition(<error>,
                   make-transition-table(vector(pair($full-character-set, #"orange"),
                                                #(#"otherwise" . #"pear"))),
                   "otherwise had no effect");

  let transitions
    = make-transition-table(vector(#('t' . #"tiger"),
                                   #('j' . #"jaguar"),
                                   #(#"otherwise" . #"lion")));
  // spot checks...
  expect-false(transitions[0],
               "\\0 is not part of the valid Dylan source code character set");
  expect-equal(#"lion", transitions[as(<integer>, '\t')]);
  expect-equal(#"lion", transitions[128]);
  expect-equal(#"lion", transitions[255]);
  expect-equal(#"tiger", transitions[as(<integer>, 't')]);
  expect-equal(#"jaguar", transitions[as(<integer>, 'j')]);
end test;

define test test-end-of-file-handling ()
  assert-instance?(<eof-marker>, get-token(make-lexer("  ")));
  assert-instance?(<eof-marker>, get-token(make-lexer("")));
  // This is a special case because according to the state machine the leading / in /* is
  // an accepting state. There is now code in the lexer to prevent that.
  assert-signals(<invalid-token>, get-token(make-lexer("/* ")));
end test;

// Leading numeric - https://github.com/dylan-lang/opendylan/issues/1395
define test test-name-with-leading-numeric ()
  assert-instance?(<integer-fragment>, get-token(make-lexer("0q")),
                   "variable names with leading numeric must have at least two"
                     " alphabetics");

  let frag = read-fragment("0yy ");
  assert-instance?(<variable-name-fragment>, frag);
  assert-equal(#"0yy", frag.fragment-name);

  let frag = read-fragment("9xx ");
  assert-instance?(<variable-name-fragment>, frag);
  assert-equal(#"9xx", frag.fragment-name);

  let frag = read-fragment("123ab");
  assert-instance?(<variable-name-fragment>, frag);
  assert-equal(#"123ab", frag.fragment-name);
end test;

define suite dfmc-reader-test-suite ()
  suite literal-test-suite;
  suite comments-test-suite;
  suite expressions-test-suite;
  test lex-integer-test;
  test lex-string-test;
  test lex-multi-line-string-test;
  test test-token-column-boundaries;
  test test-token-line-boundaries;
  test test-compact-token-range-boundaries;
  test test-token-after-comments-and-whitespace;
  test test-mixed-whitespace-ranges;
  test test-otherwise-transition;
  test test-end-of-file-handling;
  test test-name-with-leading-numeric;
end suite;
