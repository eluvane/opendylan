Module: lldb-lookup-fixture

define open generic probe-value (value :: <object>) => (result :: <integer>);

define method probe-value (value :: <integer>) => (result :: <integer>)
  value + 1
end method;

define method probe-value (value :: <string>) => (result :: <integer>)
  size(value)
end method;

define not-inline function main () => ()
  unless (size(generic-function-methods(probe-value)) = 2
            & probe-value(41) = 42 & probe-value("lookup") = 6)
    error("Unexpected lookup fixture methods.");
  end unless;
end function;

main();
