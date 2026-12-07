Module: file-source-records-test-suite

define test test-source-record-header-newlines ()
  let directory = test-temp-directory();
  let body = "define constant $answer = 42;\n";
  for (newline in #("\n", "\r\n", "\r"),
       filename in #("lf.dylan", "crlf.dylan", "cr.dylan"))
    let contents = concatenate("Module: dylan-user", newline, newline, body);
    let path = write-test-file(filename, contents: contents);
    let id = first(file-source-record-ids(<file-source-record>, directory, path));
    let record = id-as-source-record(<file-source-record>, #f, directory, id);
    assert-equal(2, source-record-start-line(record));
    assert-equal(body, as(<byte-string>, source-record-contents(record)));
  end;
end test;

define suite file-source-records-test-suite ()
  test test-source-record-header-newlines;
  // header-reader.dylan
  test test-read-header-from-stream/empty-header;
  test test-read-header-from-stream/no-trailing-newline;
  test test-read-header-from-stream/no-continuation-lines;
  test test-read-header-from-stream/continuation-lines;
end suite;
