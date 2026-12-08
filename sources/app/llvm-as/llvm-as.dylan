Module:    llvm-as
Author:    Peter S. Housel
Copyright:    Original Code is Copyright 2009-2018 Gwydion Dylan Maintainers
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

define method main () => ()
  let parser = make(<command-line-parser>,
                    min-positional-options: 1,
                    max-positional-options: 1);
  add-option(parser,
             make(<flag-option>,
                  names: #("b", "output-builder"),
                  default: #f,
                  variable: "WHAT",
                  help: "Output builder code to standard output"));
  add-option(parser,
             make(<parameter-option>,
                  names: #("o"),
                  variable: "FILE",
                  help: "Override bitcode output filename"));

  block ()
    parse-command-line(parser, application-arguments(),
                       description: "assemble LLVM assembly language");
    let filename = parser.positional-options[0];
    let module = make(<llvm-module>, name: filename);
    with-open-file(stream = filename)
      llvm-asm-parse(module, stream);
    end;
    let output = get-option-value(parser, "o");
    unless (output)
      let locator = as(<file-locator>, filename);
      output := make(<file-locator>,
                     directory: locator.locator-directory,
                     base: locator.locator-base,
                     extension: "bc");
    end unless;
    llvm-save-bitcode-file(module, output);
    when (get-option-value(parser, "output-builder"))
      llvm-write-builder(module, *standard-output*);
    end when;

    exit-application(0);
  exception (e :: <simple-error>)
    format(*standard-error*, "%s\n", e);
    force-output(*standard-output*);
    exit-application(1);
  end;
end method main;

begin
  main();
end;
