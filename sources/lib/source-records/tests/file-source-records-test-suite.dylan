Module: file-source-records-test-suite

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
  test test-source-record-invalid-header-retries;
  // header-reader.dylan
  test test-read-header-from-stream/empty-header;
  test test-read-header-from-stream/no-trailing-newline;
  test test-read-header-from-stream/no-continuation-lines;
  test test-read-header-from-stream/continuation-lines;
end suite;
