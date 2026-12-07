Module: file-source-records-implementation
Copyright:    Original Code is Copyright (c) 1995-2004 Functional Objects, Inc.
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

define class <flat-file-source-snapshot> (<vector>)
  constant slot snapshot-header :: <byte-vector>, required-init-keyword: header:;
  constant slot snapshot-body :: <byte-vector>, required-init-keyword: body:;
  constant slot snapshot-module-name :: <symbol>, required-init-keyword: module:;
  constant slot snapshot-language :: <symbol>, required-init-keyword: language:;
  constant slot snapshot-start-line :: <integer>, required-init-keyword: start-line:;
end class;

define method size (snapshot :: <flat-file-source-snapshot>) => (size :: <integer>)
  snapshot.snapshot-header.size + snapshot.snapshot-body.size
end method;

define method element (snapshot :: <flat-file-source-snapshot>, index :: <integer>,
                       #key default = unsupplied()) => (byte)
  let header-size = snapshot.snapshot-header.size;
  if (index < header-size)
    element(snapshot.snapshot-header, index, default: default)
  else
    element(snapshot.snapshot-body, index - header-size, default: default)
  end;
end method;

define method element-type (snapshot :: <flat-file-source-snapshot>) => (type :: <type>)
  <byte>
end method;

define method type-for-copy (snapshot :: <flat-file-source-snapshot>) => (type :: <type>)
  <byte-vector>
end method;

define class <flat-file-snapshot-stream> (<sequence-stream>, <byte-element-stream>) end;

define method read-to-end (stream :: <flat-file-snapshot-stream>) => (bytes :: <sequence>)
  read(stream, stream-size(stream) - stream-position(stream))
end method;

define method read-line (stream :: <flat-file-snapshot-stream>,
                         #key on-end-of-stream = unsupplied())
 => (line-or-eof, newline? :: <boolean>)
  let lf = as(<byte>, '\n');
  let cr = as(<byte>, '\r');
  let carriage-return? = #f;
  let (line, newline?)
    = read-to(stream, lf, on-end-of-stream: on-end-of-stream,
              test: method (byte, marker)
                      carriage-return? := byte == cr;
                      carriage-return? | byte == marker
                    end);
  if (carriage-return? & peek(stream, on-end-of-stream: #f) == lf)
    read-element(stream);
  end;
  values(line, newline?);
end method;

define constant $file-source-snapshot-lock = make(<lock>);

define class <flat-file-source-record> (<file-source-record>)
  slot checked-source-record-snapshot :: false-or(<flat-file-source-snapshot>) = #f;
  slot cached-source-record-module-name :: false-or(<symbol>) = #f;
  slot cached-source-record-language :: false-or(<symbol>) = #f;
  slot cached-source-record-start-line :: false-or(<integer>) = #f;
  slot cached-source-record-start-char :: false-or(<integer>) = #f;
  slot cached-source-record-contents :: false-or(<byte-vector>) = #f;
  slot source-record-removed :: <boolean> = #f;
  slot source-record-modified :: <boolean> = #f;
  constant slot source-record-project :: <object> = #f,
    init-keyword: project:;
  constant slot source-record-unique-id,
    required-init-keyword: unique-id:;
  constant slot source-record-location-slot :: <locator>,
    required-init-keyword: location:;
end;

*default-file-source-record-class* := <flat-file-source-record>;

define class <flat-file-source-record-proxy> (<object>)
  constant slot source-record-proxy-id :: <string>,
    required-init-keyword: id:;
  constant slot source-record-proxy-module-name :: false-or(<symbol>),
    required-init-keyword: module:;
  constant slot source-record-proxy-language :: false-or(<symbol>),
    required-init-keyword: language:;
  constant slot source-record-proxy-start-line :: false-or(<integer>),
    required-init-keyword: start-line:;
end;

// There should be an adjective in define class that does this...
define sealed domain make(singleton(<flat-file-source-record-proxy>));
define sealed domain initialize(<flat-file-source-record-proxy>);

define method as (c == <string>, proxy :: <flat-file-source-record-proxy>)
 => (str :: <string>)
  proxy.source-record-proxy-id;
end method;

define function unique-file-id-iso(location :: <locator>)
 => (id :: <string>)
  let date :: <date> = file-property(location, #"modification-date");
  as-iso8601-string(date)
end;

define constant unique-file-id = unique-file-id-iso;

// cannot be undone
define method source-record-removed?(sr :: <flat-file-source-record>)
 => (yes :: <boolean>);
  sr.source-record-removed
    |
    begin
      let removed? = ~file-exists?(sr.source-record-location-slot);
       if (removed?)
         sr.source-record-removed := #t
       end;
      removed?
    end;
end;

// cannot be undone
define method source-record-modified?(sr :: <flat-file-source-record>)
 => (yes :: <boolean>);
  sr.source-record-modified
    |
    block ()
      let modified? =
        (sr.source-record-unique-id ~=
           unique-file-id(sr.source-record-location-slot));
      if (modified?)
        sr.source-record-modified := #t
      end;
      modified?
    exception (error :: <file-system-error>)
      if (source-record-removed?(sr))
        sr.source-record-modified := #t
      else
        signal(error)
      end;
    end;
end;

define method source-record-location(sr :: <flat-file-source-record>,
                                     #key check-if-exists? = #f)
 => (loc :: <locator>);

  let location = sr.source-record-location-slot;
  if (~check-if-exists? | ~source-record-removed?(sr))
    location
  else
    signal(make(<source-record-missing>,
                source-record: sr,
                format-string: "File %s has been removed.",
                format-arguments: list(location)))
  end
end;

define method source-record-relative-name (sr :: <flat-file-source-record>,
                                           directory :: <locator>)
 => (name :: <string>)
  let location = relative-locator(sr.source-record-location-slot, directory);
  as(<string>, make(<file-locator>,
                    directory: locator-directory(location),
                    base: locator-base(location)))
end method;

define function flat-file-id (location :: <locator>,
                              directory :: <locator>,
                              unique-id :: <string>) => id :: <string>;
  let location = relative-locator(location, directory);
  // pair(location, date)
  // For now, the compiler wants the id to be a one-line string...
  let namestring = as(<string>, location);
//  assert(~member?('\t', namestring));
  concatenate(namestring, "\t", unique-id)
end;

define method id-as-source-record (c == <flat-file-source-record>,
                                   project :: <object>,
                                   directory :: <locator>,
                                   id :: <string>)
 => sr :: <flat-file-source-record>;
  let pos = position(id, '\t');
  debug-assert(pos, "Invalid sr id %=", id);
  let namestring = copy-sequence(id, end: pos);
  let location = merge-locators(as(<file-locator>, namestring), directory);
  let unique-id = copy-sequence(id, start: pos + 1);
  make(c, project: project, location: location, unique-id: unique-id);
end method;

define method id-as-source-record (c == <flat-file-source-record>,
                                   project :: <object>,
                                   directory :: <locator>,
                                   id :: <flat-file-source-record-proxy>)
 => sr :: <flat-file-source-record>;
  let sr
    = id-as-source-record(c, project, directory, id.source-record-proxy-id);
  sr.cached-source-record-module-name :=
    id.source-record-proxy-module-name;
  sr.cached-source-record-language :=
    id.source-record-proxy-language;
  sr.cached-source-record-start-line :=
    id.source-record-proxy-start-line;
  sr
end method;

define method source-record-as-id (sr :: <flat-file-source-record>,
                                   directory :: <locator>)
 => (id :: <flat-file-source-record-proxy>)
  let snapshot = sr.checked-source-record-snapshot;
  make(<flat-file-source-record-proxy>,
       // TODO: Don't need to cons this string, just store the date
       // and abbrev. locator in the proxy.
       id: flat-file-id(sr.source-record-location, directory,
                        sr.source-record-unique-id),
       module: (snapshot & snapshot.snapshot-module-name) | sr.cached-source-record-module-name,
       language: (snapshot & snapshot.snapshot-language) | sr.cached-source-record-language,
       start-line: (snapshot & snapshot.snapshot-start-line) | sr.cached-source-record-start-line)
end method;

define method file-source-record-ids (c  == <flat-file-source-record>,
                                      directory :: <locator>,
                                      location :: <locator>)
 => sr-id* :: <list>;
  block ()
    list(flat-file-id(location, directory, unique-file-id(location)))
  exception (error :: <file-system-error>)
    signal(make(<source-record-missing>,
                source-record: location,
                format-string: "File %s does not exist or cannot be opened.",
                format-arguments: list(location)));
  end;

end method;

define function check-flat-file-source-record-date
    (sr :: <flat-file-source-record>, location :: <locator>) => ();
  if (source-record-modified?(sr))
    flat-file-source-record-modified-error(sr, location);
  end;
end function;

define function flat-file-source-record-modified-error
    (sr :: <flat-file-source-record>, location :: <locator>) => (never-returns :: <bottom>)
  error(make(<source-record-missing>,
             source-record: sr,
             format-string: "%s was unexpectedly modified during compilation.",
             format-arguments: list(location)));
end function;

define method call-with-source-record-input-stream
    (fn :: <function>, sr :: <flat-file-source-record>,
     #key check-date? = *check-source-record-date?*) => (#rest fn-values);
  let location =
    // If we are not checking the date we have to check if file exists.
    source-record-location(sr, check-if-exists?: ~check-date?);
  if (check-date?)
    let existing = sr.checked-source-record-snapshot;
    let snapshot = if (existing)
                     check-flat-file-source-record-date(sr, location);
                     existing
                   else
                     ensure-flat-file-source-snapshot(sr, location)
                   end;
    let stream = make(<flat-file-snapshot-stream>, contents: snapshot, direction: #"input");
    // Keep the stream origin at the beginning of the file.
    stream-position(stream) := snapshot.snapshot-header.size;
    block ()
      fn(stream);
    cleanup
      close(stream);
    end;
  else
    let start-line = sr.source-record-start-line;
    with-open-source-file (stream = location)
      stream-skip-lines(stream, start-line);
      fn(stream);
    end;
  end;
end method;

define method source-record-module-name (sr :: <flat-file-source-record>)
 => module-name :: <symbol>;
  unless (sr.checked-source-record-snapshot | sr.cached-source-record-module-name)
    cache-file-header-data(sr);
  end;
  let snapshot = sr.checked-source-record-snapshot;
  (snapshot & snapshot.snapshot-module-name) | sr.cached-source-record-module-name
end method;

define method source-record-language (sr :: <flat-file-source-record>)
 => language :: <symbol>;
  unless (sr.checked-source-record-snapshot | sr.cached-source-record-language)
    cache-file-header-data(sr);
  end;
  let snapshot = sr.checked-source-record-snapshot;
  (snapshot & snapshot.snapshot-language) | sr.cached-source-record-language
end method;

define method source-record-start-line
    (sr :: <flat-file-source-record>) => (line :: <integer>)
  unless (sr.checked-source-record-snapshot | sr.cached-source-record-start-line)
    cache-file-header-data(sr);
  end;
  let snapshot = sr.checked-source-record-snapshot;
  (snapshot & snapshot.snapshot-start-line) | sr.cached-source-record-start-line
end method;

define function cache-file-header-data (sr :: <flat-file-source-record>)
  let location = source-record-location(sr, check-if-exists?: #t);
  let (headers, lines, chars) = read-file-header(location);
  let (module-name, language) = file-header-module-and-language(headers, location);
  with-lock ($file-source-snapshot-lock)
    unless (sr.checked-source-record-snapshot)
      sr.cached-source-record-module-name := module-name;
      sr.cached-source-record-language := language;
      sr.cached-source-record-start-line := lines;
      sr.cached-source-record-start-char := chars;
    end;
  end;
end function;

define function file-header-module-and-language (headers :: <table>, location :: <locator>)
 => (module-name :: <symbol>, language :: <symbol>)
  let module-strings = element(headers, #"module", default: #f);
  unless (module-strings)
    signal(make(<badly-formed-file-header>,
                format-string: "Source file %s does not contain "
                  "the entry for module, which is mandatory",
                format-arguments: vector(as(<string>, location))))
  end;
  let module-name = first(module-strings);
  if (empty?(module-name))
    signal(make(<badly-formed-file-header>,
                format-string: "Source file %s does not specify "
                  "module name, which is mandatory",
                format-arguments: vector(as(<string>, location))))
  end;
  let language-strings = element(headers, #"language", default: #f);
  let language-name =
    if (language-strings)
      if (empty?(first(language-strings)))
        signal(make(<badly-formed-file-header>,
                    format-string: "Source file %s does not specify "
                      "language name",
                    format-arguments: vector(as(<string>, location))))
      elseif (language-strings.size > 1)
        signal(make(<badly-formed-file-header>,
                    format-string: "Source file %s specifies multiple "
                      "language names",
                    format-arguments: vector(as(<string>, location))))
      else
        first(language-strings)
      end if
    else
      "infix-dylan"
    end if;
  values(as(<symbol>, module-name), as(<symbol>, language-name));
end function;

define function read-flat-file-source-snapshot
    (sr :: <flat-file-source-record>, location :: <locator>)
 => (snapshot :: <flat-file-source-snapshot>)
  check-flat-file-source-record-date(sr, location);
  let bytes :: <byte-string>
    = block ()
        with-open-file (stream = location)
          read-to-end(stream)
        end;
      exception (condition :: type-union(<end-of-stream-error>, <file-system-error>))
        check-flat-file-source-record-date(sr, location);
        error(condition);
      end;
  check-flat-file-source-record-date(sr, location);
  let stream = make(<byte-string-stream>, contents: bytes, direction: #"input");
  let (headers, lines, chars) = read-file-header-in-stream(location, stream);
  let (module-name, language) = file-header-module-and-language(headers, location);
  let header = make(<byte-vector>, size: chars);
  let body = make(<byte-vector>, size: bytes.size - chars);
  copy-bytes(header, 0, bytes, 0, chars);
  copy-bytes(body, 0, bytes, chars, body.size);
  make(<flat-file-source-snapshot>, header: header, body: body,
       module: module-name, language: language, start-line: lines)
end function;

define function flat-file-snapshot-matches-cached-header?
    (snapshot :: <flat-file-source-snapshot>, sr :: <flat-file-source-record>)
 => (matches? :: <boolean>)
  let module-name = sr.cached-source-record-module-name;
  let language = sr.cached-source-record-language;
  let lines = sr.cached-source-record-start-line;
  let chars = sr.cached-source-record-start-char;
  (~module-name | module-name == snapshot.snapshot-module-name)
    & (~language | language == snapshot.snapshot-language)
    & (~lines | lines = snapshot.snapshot-start-line)
    & (~chars | chars = snapshot.snapshot-header.size)
end function;

define function ensure-flat-file-source-snapshot
    (sr :: <flat-file-source-record>, location :: <locator>)
 => (snapshot :: <flat-file-source-snapshot>)
  sr.checked-source-record-snapshot
    | begin
        let candidate = read-flat-file-source-snapshot(sr, location);
        // A metadata-only reader may have cached the previous header.
        let snapshot
          = with-lock ($file-source-snapshot-lock)
              sr.checked-source-record-snapshot
                | begin
                    if (sr.source-record-modified
                        | ~flat-file-snapshot-matches-cached-header?(candidate, sr))
                      sr.source-record-modified := #t;
                      #f
                    else
                      sr.checked-source-record-snapshot := candidate;
                    end
                  end
            end;
        snapshot | flat-file-source-record-modified-error(sr, location)
      end
end function;

define method source-record-name (sr :: <flat-file-source-record>)
 => name :: <string>;
  locator-base(sr.source-record-location-slot)
end method;

// TODO: PERFORMANCE: When do we uncache this? Perhaps keep it around
// only while doing the initial read, and then just rescan the file
// for generating warnings, moving "extract-string" here from the
// reader as an abstraction.

define method source-record-contents
   (sr :: <flat-file-source-record>) => (bytes :: <byte-vector>)
  if (*check-source-record-date?*)
    ensure-flat-file-source-snapshot(sr, source-record-location(sr)).snapshot-body
  else
    let snapshot = sr.checked-source-record-snapshot;
    // Keep source locations and contents on the same revision.
    (snapshot & snapshot.snapshot-body)
      | sr.cached-source-record-contents
      | (sr.cached-source-record-contents
           := call-with-source-record-input-stream(read-to-end, sr, check-date?: #f))
  end;
end method;

define method print-object (sr :: <flat-file-source-record>, stream :: <stream>) => ()
  format(stream, "{flat file %=}", sr.source-record-name);
end method;

define method source-char-offset (sr :: <flat-file-source-record>) => (offset);
  let snapshot = sr.checked-source-record-snapshot;
  (snapshot & snapshot.snapshot-header.size) | sr.cached-source-record-start-char | next-method()
end method;

define method source-char-offset (sr :: <file-source-record>) => (offset);
  // Don't bother caching for now.
  let (headers, lines, chars) =
    read-file-header(source-record-location(sr, check-if-exists?: #t));
  chars;
end method;
