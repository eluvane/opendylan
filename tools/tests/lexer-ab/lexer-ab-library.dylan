Module: dylan-user
License: See License.txt in this distribution for details.

define library lexer-ab
  use common-dylan;
  use dfmc-common;
  use dfmc-reader;
  use source-records;
end library;

define module lexer-ab
  use common-dylan;
  use byte-vector, import: { copy-bytes };
  use dfmc-common, import: { <compilation-record>, <interactive-compilation-record> };
  use dfmc-reader;
  use simple-format;
  use simple-profiling, import: { \timing };
  use source-records,
    import: { <interactive-source-record>,
              source-location-start-line, source-location-end-line,
              source-location-start-column, source-location-end-column };
end module;
