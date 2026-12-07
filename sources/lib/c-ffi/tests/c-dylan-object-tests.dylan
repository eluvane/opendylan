Module:    c-ffi-test-suite
Copyright:    Original Code is Copyright (c) 1995-2004 Functional Objects, Inc.
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

//
// -------------
// tests for <c-dylan-object>

define c-struct <test-dylan-object>
  slot object-handle :: <c-dylan-object>;
  pointer-type-name: <test-dylan-object*>;
end;

define test c-dylan-object-test ()
  let obj = pair(1, 2);         // make an object
  register-c-dylan-object(obj); // register it
  let struct = make(<test-dylan-object*>);
  let handle = export-c-dylan-object(obj);
  object-handle(struct) := handle;
  check-equal("<C-dylan-object> importing handle",
             import-c-dylan-object(handle), obj);
  check-equal("<C-dylan-object> extracting handle from struct",
             import-c-dylan-object(object-handle(struct)),
             obj);
  // do more here.
  // ...
  unregister-c-dylan-object(obj);
  destroy(struct);
end;

define C-function call-registered-object
  parameter handle :: <C-dylan-object>;
  result value :: <C-int>;
  c-name: "call_registered_object";
end;

define C-callable-wrapper read-registered-object of
    method (handle :: <C-dylan-object>) => (value :: <integer>)
      collect-garbage();
      let payload = import-c-dylan-object(handle);
      payload.head + payload.tail
    end
  parameter handle :: <C-dylan-object>;
  result value :: <C-int>;
  c-name: "dylan_read_registered_object";
end;
ignore(read-registered-object);

define not-inline function make-registered-handle () => (handle :: <C-dylan-object>)
  let payload = pair(19, 23);
  register-c-dylan-object(payload);
  register-c-dylan-object(payload);
  unregister-c-dylan-object(payload);
  export-c-dylan-object(payload)
end;

define test registered-object-in-callback-test ()
  let handle = make-registered-handle();
  block ()
    check-equal("Registered object survives collection inside a callback",
                42, call-registered-object(handle));
  cleanup
    unregister-c-dylan-object(import-c-dylan-object(handle));
  end;
end;
