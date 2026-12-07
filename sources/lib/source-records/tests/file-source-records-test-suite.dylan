Module: file-source-records-test-suite

define C-function source-record-test-set-mtime
  parameter path :: <C-string>;
  result status :: <C-int>;
  c-name: "source_record_test_set_mtime";
end;

define test test-source-record-header-newlines ()
  let directory = test-temp-directory();
  let body = "define constant $answer = 42;\n";
  for (newline in #("\n", "\r\n", "\r"),
       filename in #("lf.dylan", "crlf.dylan", "cr.dylan"))
    let header = concatenate("Module: dylan-user", newline, newline);
    let contents = concatenate(header, body);
    let path = write-test-file(filename, contents: contents);
    let id = first(file-source-record-ids(<file-source-record>, directory, path));
    let record = id-as-source-record(<file-source-record>, #f, directory, id);
    assert-equal(2, source-record-start-line(record));
    assert-equal(body, as(<byte-string>, source-record-contents(record)));
    assert-equal(header.size, source-char-offset(record));
  end;
end test;

define test test-source-record-header-at-end-of-file ()
  let directory = test-temp-directory();
  let header = "Module: dylan-user";
  let path = write-test-file("header-only.dylan", contents: header);
  let id = first(file-source-record-ids(<file-source-record>, directory, path));
  let record = id-as-source-record(<file-source-record>, #f, directory, id);
  assert-equal(#"dylan-user", source-record-module-name(record));
  assert-equal(header.size, source-char-offset(record));
  assert-true(empty?(source-record-contents(record)));
end test;

define test test-source-record-cached-body-and-offset ()
  let directory = test-temp-directory();
  let header = "Module: dylan-user\n\n";
  let body = "define constant $answer = 1;\n";
  let path = write-test-file("edited.dylan", contents: concatenate(header, body));
  let id = first(file-source-record-ids(<file-source-record>, directory, path));
  let record = id-as-source-record(<file-source-record>, #f, directory, id);
  assert-equal(body, as(<byte-string>, source-record-contents(record)));

  let proxy = source-record-as-id(record, directory);
  let restored = id-as-source-record(<file-source-record>, #f, directory, proxy);
  assert-equal(body, as(<byte-string>, source-record-contents(restored)));

  let new-header = "Module: dylan-user\nSynopsis: An edited file\n\n";
  let new-body = "define constant $answer = 2;\n";
  let output = make(<file-stream>, locator: path,
                    direction: #"output", if-exists: #"replace");
  block ()
    write(output, concatenate(new-header, new-body));
  cleanup
    close(output);
  end;

  for (snapshot in list(record, restored))
    assert-equal(2, source-record-start-line(snapshot));
    assert-equal(header.size, source-char-offset(snapshot));
    assert-equal(body, as(<byte-string>, source-record-contents(snapshot)));
  end;

  let new-id = first(file-source-record-ids(<file-source-record>, directory, path));
  let new-record = id-as-source-record(<file-source-record>, #f, directory, new-id);
  assert-equal(3, source-record-start-line(new-record));
  assert-equal(new-header.size, source-char-offset(new-record));
  assert-equal(new-body, as(<byte-string>, source-record-contents(new-record)));
end test;

define test test-source-record-checked-snapshot-with-same-modification-date ()
  let directory = test-temp-directory();
  let old-header = "Module: one\n\n";
  let old-body = "define constant $answer = 1;\n";
  let new-header = "Module: second-module\n\n";
  let new-body = "define constant $answer = 2;\n";
  let path = write-test-file("same-modification-date.dylan",
                             contents: concatenate(old-header, old-body));
  let pathname = as(<byte-string>, as(<string>, path));
  with-c-string (c-path = pathname)
    assert-equal(0, source-record-test-set-mtime(c-path));
  end;
  let id = first(file-source-record-ids(<file-source-record>, directory, path));
  let record = id-as-source-record(<file-source-record>, #f, directory, id);
  call-with-source-record-input-stream
    (method (stream)
       assert-equal(<byte>, stream-element-type(stream));
       assert-equal(old-header.size, stream-position(stream));
       assert-equal(#"one", source-record-module-name(record));
     end,
     record, check-date?: #t);
  let proxy = source-record-as-id(record, directory);
  let restored = id-as-source-record(<file-source-record>, #f, directory, proxy);
  let header-only = id-as-source-record(<file-source-record>, #f, directory, id);
  assert-equal(#"one", source-record-module-name(header-only));

  with-open-file (stream = path, direction: #"output", if-exists: #"replace")
    write(stream, concatenate(new-header, new-body));
  end;
  with-c-string (c-path = pathname)
    assert-equal(0, source-record-test-set-mtime(c-path));
  end;
  assert-equal(id, first(file-source-record-ids(<file-source-record>, directory, path)));

  assert-equal(old-body, as(<byte-string>, source-record-contents(record)));
  assert-equal(old-header.size, source-char-offset(record));
  call-with-source-record-input-stream
    (method (stream)
       assert-equal(old-header.size, stream-position(stream));
       let (line, newline?) = read-line(stream);
       assert-equal("define constant $answer = 1;", as(<byte-string>, line));
       assert-true(newline?);
       stream-position(stream) := 0;
       assert-equal(concatenate(old-header, old-body), as(<byte-string>, read-to-end(stream)));
     end,
     record, check-date?: #t);
  assert-equal(new-body,
               as(<byte-string>,
                  call-with-source-record-input-stream(read-to-end, record, check-date?: #f)));
  assert-signals(<source-record-missing>, source-record-contents(restored));
  assert-signals(<source-record-missing>, source-record-contents(header-only));

  let fresh = id-as-source-record(<file-source-record>, #f, directory, id);
  assert-equal(new-body, as(<byte-string>, source-record-contents(fresh)));
  assert-equal(#"second-module", source-record-module-name(fresh));
  assert-equal(new-header.size, source-char-offset(fresh));
end test;

define test test-source-record-checked-snapshot-replaces-unchecked-cache ()
  let directory = test-temp-directory();
  let header = "Module: one\n\n";
  let old-body = "define constant $answer = 1;\n";
  let new-body = "define constant $answer = 222;\n";
  let path = write-test-file("unchecked-first.dylan",
                             contents: concatenate(header, old-body));
  let pathname = as(<byte-string>, as(<string>, path));
  with-c-string (c-path = pathname)
    assert-equal(0, source-record-test-set-mtime(c-path));
  end;
  let id = first(file-source-record-ids(<file-source-record>, directory, path));
  let record = id-as-source-record(<file-source-record>, #f, directory, id);
  dynamic-bind (*check-source-record-date?* = #f)
    assert-equal(old-body, as(<byte-string>, source-record-contents(record)));
  end;

  with-open-file (stream = path, direction: #"output", if-exists: #"replace")
    write(stream, concatenate(header, new-body));
  end;
  with-c-string (c-path = pathname)
    assert-equal(0, source-record-test-set-mtime(c-path));
  end;
  assert-equal(id, first(file-source-record-ids(<file-source-record>, directory, path)));

  assert-equal(new-body, as(<byte-string>, source-record-contents(record)));
  dynamic-bind (*check-source-record-date?* = #f)
    assert-equal(new-body, as(<byte-string>, source-record-contents(record)));
  end;
end test;

define test test-source-record-invalid-header-retries ()
  let directory = test-temp-directory();
  let path = write-test-file("invalid.dylan", contents: "Module: dylan-user\nLanguage:\n\n");
  let id = first(file-source-record-ids(<file-source-record>, directory, path));
  let record = id-as-source-record(<file-source-record>, #f, directory, id);
  assert-signals(<badly-formed-file-header>, source-record-module-name(record));
  assert-signals(<badly-formed-file-header>, source-record-module-name(record));
end test;

define suite file-source-records-test-suite ()
  test test-source-record-header-newlines;
  test test-source-record-header-at-end-of-file;
  test test-source-record-cached-body-and-offset;
  test test-source-record-checked-snapshot-with-same-modification-date;
  test test-source-record-checked-snapshot-replaces-unchecked-cache;
  test test-source-record-invalid-header-retries;
  // header-reader.dylan
  test test-read-header-from-stream/empty-header;
  test test-read-header-from-stream/no-trailing-newline;
  test test-read-header-from-stream/no-continuation-lines;
  test test-read-header-from-stream/continuation-lines;
end suite;
