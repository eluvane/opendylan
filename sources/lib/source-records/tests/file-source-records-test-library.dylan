Module: dylan-user

define library file-source-records-test-suite
  use c-ffi;
  use common-dylan;
  use io;
  use file-source-records;
  use source-records, import: { source-records-implementation };
  use system, import: { file-system };
  use testworks;

  export file-source-records-test-suite;
end library;

define module file-source-records-test-suite
  use c-ffi;
  use common-dylan;
  use file-source-records;
  use file-system, import: { <file-stream>, \with-open-file };
  use source-records-implementation, import: { *check-source-record-date?* };
  use streams;
  use testworks;
  use threads, import: { \dynamic-bind };

  export file-source-records-test-suite;
end module;
