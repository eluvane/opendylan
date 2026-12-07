Module: lexer-ab
License: See License.txt in this distribution for details.

// Standalone scanning needs a classifier for the corpus's identifier.
define sideways method classify-word-in (context == #f, word == #"read-sample")
  $unreserved-name-token
end method;

define constant $line
  = "  /* skipped /* inner */ tail */ read-sample(123456, \"quoted text\", #t); // sample\n";

define constant $expected-tokens
  = vector(vector("read-sample", <variable-name-fragment>),
           vector("(", <lparen-fragment>),
           vector("123456", <integer-fragment>, 123456),
           vector(",", <comma-fragment>),
           vector("\"quoted text\"", <string-fragment>, "quoted text"),
           vector(",", <comma-fragment>),
           vector("#t", <true-fragment>, #t),
           vector(")", <rparen-fragment>),
           vector(";", <semicolon-fragment>));

define constant $lines = 4096;
define constant $scans = 24;
define constant $tokens-per-scan = $lines * $expected-tokens.size;

define function make-corpus () => (record :: <compilation-record>)
  let bytes = as(<byte-vector>, $line);
  let source = make(<byte-vector>, size: $lines * bytes.size);
  for (line from 0 below $lines)
    copy-bytes(source, line * bytes.size, bytes, 0, bytes.size);
  end;
  let record = make(<interactive-source-record>,
                    project: #f, module: #"scratch", source: source);
  make(<interactive-compilation-record>, library: #f, source-record: record)
end function;

define function verify-token (token :: <fragment>, index :: <integer>) => ()
  let (row, column) = floor/(index, $expected-tokens.size);
  let expected = $expected-tokens[column];
  let location = token.fragment-source-location;
  let start-column = location.source-location-start-column;
  let end-column = location.source-location-end-column;
  // Each line has the same bytes. Use its columns without scanning earlier lines.
  unless (location.source-location-start-line = row + 1
            & location.source-location-end-line = row + 1
            & copy-sequence($line, start: start-column, end: end-column) = expected[0]
            & instance?(token, expected[1]))
    error("Unexpected token %d, expected %s", index, expected[0]);
  end;
  when (instance?(token, <literal-constant-fragment>))
    unless (token.fragment-value = expected[2])
      error("Unexpected literal value in token %d", index);
    end;
  end;
end function;

define function scan-corpus (record :: <compilation-record>, #key verify?) => ()
  let lexer = make(<lexer>, source: record);
  for (index from 0 below $tokens-per-scan)
    let token = get-token(lexer);
    when (instance?(token, <eof-marker>))
      error("Unexpected end of input at token %d", index);
    end;
    when (verify?)
      verify-token(token, index);
    end;
  end;
  unless (instance?(get-token(lexer), <eof-marker>))
    error("Expected end of input after %d tokens", $tokens-per-scan);
  end;
end function;

let record = make-corpus();
scan-corpus(record, verify?: #t);
let (seconds, microseconds)
  = timing ()
      for (iteration from 0 below $scans)
        scan-corpus(record);
      end;
    end;
format-out("lexer-ab %d %d %d\n", $tokens-per-scan, $scans, seconds * 1000000 + microseconds);
