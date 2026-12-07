module: dfmc-optimization
Copyright:    Original Code is Copyright (c) 1995-2004 Functional Objects, Inc.
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

/*
define compilation-pass analyze-environments,
  visit: functions,
  mandatory?: #t;

define compilation-pass allocate-registers,
  visit: functions,
  mandatory?: #t,
  after: analyze-environments,
  check-after?: #t;

define compilation-pass eliminate-assignments,
  visit: functions,
  mandatory?: #t,
  before: analyze-calls;

define compilation-pass constant-fold,
  visit: computations,
  optimization: low,
  after: eliminate-assignments,
  before: analyze-calls;

define compilation-pass analyze-calls,
  visit: computations,
  optimization: low,
  before: single-value-propagation;

define compilation-pass try-inlining,
  visit: computations,
  optimization: low,
  after: analyze-calls,
  before: single-value-propagation,
  triggered-by: analyze-calls,
  trigger: analyze-calls,
  trigger: single-value-propagation;

define compilation-pass analyze-non-local-exits,
  disabled?: #t,
  visit: functions,
  after: try-inlining,
  triggered-by: try-inlining,
  trigger: analyze-calls;

define compilation-pass single-value-propagation,
  visit: computations,
  trigger: analyze-calls,
  before: analyze-environments;

define compilation-pass delete-useless-computations,
  visit: computations,
  optimization: low,
  after: single-value-propagation,
  before: analyze-environments;

define compilation-pass delete-useless-environments,
  visit: functions,
  optimization: low,
  after: delete-useless-computations,
  before: analyze-environments;

*/

define variable *trace-optimizations* :: false-or(<&lambda>) = #f;

define inline function opt-trace
    (key :: <symbol>, description :: <string>)
  if (*trace-optimizations*)
    trace-dfm-phase(*trace-optimizations*, key, description)
  end;
end function;

define inline function trace-optimization-decision
    (c :: false-or(<computation>), pass :: <symbol>, reason :: <symbol>,
     #key count, budget) => ()
  if (*trace-dfm-callback* & c)
    let env = c.environment;
    let code = env & env.lambda;
    if (code)
      trace-dfm-remark(code, dfm-source-location(c),
                       type: #"optimization-decision", pass: pass, reason: reason,
                       count: count, budget: budget);
    end;
  end;
end function;

define inline function do-optimization-phase
    (body :: <function>, code :: <&lambda>, pass :: <symbol>, description :: <string>) => ()
  if (*trace-optimizations*)
    opt-trace(#"start-phase-for-code", description);
    profiling (cpu-time-seconds, cpu-time-microseconds, allocation)
      body();
    results
      trace-dfm-remark(code, code.lambda-source-location,
                       type: #"optimization-phase", pass: pass,
                       elapsed-seconds: cpu-time-seconds,
                       elapsed-microseconds: cpu-time-microseconds,
                       allocated-bytes: allocation);
    end;
  else
    body();
  end;
end function;

define macro with-optimization-phase
  { with-optimization-phase (?code:expression, ?pass:expression, ?description:expression)
      ?:body
    end }
    => { do-optimization-phase(method () ?body end, ?code, ?pass, ?description) }
end macro;

// The reoptimization limit counts rounds after the first round of the loop.
define constant $max-reoptimization-iterations = 50;
define constant $max-optimization-iterations   = 10000;

define sealed method really-run-compilation-passes (code)
end method;

define sealed method really-run-compilation-passes (code :: <&lambda>)
  dynamic-bind(*trace-optimizations* = if (tracing-dfm?(code)) code end)
    unless (~code.body | lambda-optimized?(code))
      block ()
        for-all-lambdas (f in code)
          lambda-optimized?(f) := #t;
        end for-all-lambdas;
        with-simple-abort-retry-restart
            ("Abort all analysis passes and continue.",
             "Restart all analysis passes.")
          with-dependent-context ($compilation of model-creator(code))
            with-optimization-phase (code, #"ssa", "static single assignment conversion")
              for-all-lambdas (f in code)
                // make sure we've got some DFM to play with
                // elaborate-top-level-definitions(f);
                // finish pseudo-SSA conversion
                if (f == code | ~maybe-delete-function-body(f))
                  eliminate-assignments(f);
                end;
              end for-all-lambdas;
            end;
            with-optimization-phase
                (code, #"worklist", "dead code removal, constant fold, call upgrading, inlining")
              for-all-lambdas (f in code)
                if (f == code | lambda-used?(f))
                  // Now we're ready for some fun.
                  run-optimizations(f);
                end;
              end for-all-lambdas;
              iterate loop (count = 0)
                let something? = #f;
                for-all-lambdas (f in code)
                  if (f == code | lambda-used?(f))
                    something? := something? | run-optimizations(f);
                  end;
                end for-all-lambdas;
                if (something? & count < $max-reoptimization-iterations)
                  loop(count + 1)
                else
                  if (something?)
                    opt-trace(#"debug-string", "MAX REOPTIMIZATIONS REACHED");
                  end;
                  if (*trace-optimizations*)
                    trace-dfm-remark(code, code.lambda-source-location,
                                     type: #"optimization-budget", pass: #"reoptimization",
                                     reason: if (something?)
                                               #"reoptimization-budget-exhausted"
                                             else
                                               #"reoptimization-drained"
                                             end,
                                     count: count + 1,
                                     budget: $max-reoptimization-iterations + 1);
                  end;
                end;
              end iterate;
            end;
            // now carry out the global stuff like environment analysis
            with-optimization-phase
                (code, #"cse", "common subexpression elimination, useless environment deletion")
              for-all-lambdas (f in code)
                if (f == code | lambda-used?(f) | lambda-top-level?(f))
                  share-common-subexpressions(f);
                  delete-useless-environments(f);
                end;
              end for-all-lambdas;
            end;
            with-optimization-phase
                (code, #"dynamic-extent", "analyze dynamic-extent, check optimized computations")
              for-all-lambdas (f in code)
                if (f == code | lambda-used?(f) | lambda-top-level?(f))
                  analyze-dynamic-extent-for(f);
                  analyze-environments(f);
                  check-optimized-computations(f);
                end;
              end for-all-lambdas;
            end;
            with-optimization-phase (code, #"prune-closures", "prune closures")
              for-all-lambdas (f in code)
                if (f == code | lambda-used?(f) | lambda-top-level?(f))
                  prune-closure(environment(f));
                end;
              end for-all-lambdas;
            end;
            with-optimization-phase (code, #"fold-closures", "constant fold closures")
              for-all-lambdas (f in code)
                if (f == code | lambda-used?(f) | lambda-top-level?(f))
                  constant-fold-closure(f);
                end;
              end for-all-lambdas;
            end;
            opt-trace(#"finished-phase-for-code", "finished optimizations");
          end with-dependent-context;
        end with-simple-abort-retry-restart;
      cleanup
        for-all-lambdas (f in code)
          optimization-queue(f) := #f;
          strip-environment(environment(f));
        end for-all-lambdas;
      end block;
    end unless;
  end dynamic-bind;
end method;

define method ensure-optimization-queue (code)
  optimization-queue(code)
    | begin
        init-optimization-queue(code);
        optimization-queue(code);
      end;
end method;

define method run-optimizations (code) => (b :: <boolean>)
  // run the computation based ones first
  let queue = ensure-optimization-queue(code);
  let something? = queue-head(queue);
  for (count from 0 below $max-optimization-iterations,
       item = something? then queue-head(queue), while: item)
    trace-dfm-nodes(queue, #"highlight-queue");
    if (do-optimize(item))
      something? := #t;
    else
      unless (item.item-status == $queueable-item-dead)
        queue-pop(queue);
      end unless;
    end if
  finally
    if (count = $max-optimization-iterations)
      opt-trace(#"debug-string", "MAX REOPTIMIZATIONS REACHED");
    end if;
    if (*trace-optimizations*)
      // Reading the head can remove dead entries from the queue.
      let exhausted? = count = $max-optimization-iterations
                       & any?(method (entry) entry.item-status ~== $queueable-item-dead end,
                              queue);
      trace-dfm-remark(code, code.lambda-source-location,
                       type: #"optimization-budget", pass: #"worklist",
                       reason: if (exhausted?)
                                 #"worklist-budget-exhausted"
                               else
                                 #"worklist-drained"
                               end,
                       count: count, budget: $max-optimization-iterations);
    end;
  end;
  if (something?) #t else #f end;
end method;

/*
     OPTIMIZE

 The entry point for optimization of computations. If an
 optimization succeeds or maybe the type of the computation changes
 we would expect the nodes which are now *potentially* subject to
 optimization to be re-scheduled for optimization by calling
 re-optimize on them.
*/

define generic optimize (item :: <computation>) => (b :: <boolean>);

// An "around" method to establish some context.

define function do-optimize (item :: <computation>) => (b :: <boolean>)
  with-parent-computation (item)
    optimize(item) & #t;
  end;
end function;

define inline method run-optimizer
    (name :: <string>, optimize :: <function>, c :: <computation>)
 => (b :: <boolean>)
  trace-dfm-node(#"optimizing", c, name);
  optimize(c) & #t;
end method;

define compiler-sideways method re-optimize-type-estimate (c :: <computation>)
 => ()
  let tmp = temporary(c);
  if (tmp)
    type-estimate-retract(c)
  end if;
end method;

// the default method just pops the computation
define method optimize (c :: <computation>) => (b :: <boolean>)
  run-optimizer("DELETE", delete-useless-computations, c)
    | run-optimizer("FOLD", constant-fold, c)
  // delete-useless-computations(c) | constant-fold(c)
end method optimize;

/// Here's some examples of optimize

define method optimize (c :: <bind>) => (b :: <boolean>)
end method optimize;

// We try 3 things on <function-calls>: constant fold, dispatch or inline
define method optimize (c :: <function-call>) => (b :: <boolean>)
  next-method()
    | run-optimizer("UPGRADE", analyze-calls, c)
    | run-optimizer("INLINE", try-inlining, c)
  //  | analyze-calls(c) | try-inlining(c)
end method optimize;

define method optimize (c :: <primitive-call>) => (b :: <boolean>)
  next-method()
    | run-optimizer("UPGRADE", analyze-calls, c)
  //   | analyze-calls(c)
end method optimize;

// check for case in which <end-protected-block> is only remaining
// user of the protected temporary, in which case we can remove that
// use as well.                                    gts,98feb27
define method optimize (c :: <unwind-protect>) => (b :: <boolean>)
  let temp = c.protected-end & return-temp(c.protected-end);
  if (temp & temp.used?)
    let users = temp.users;
    if (size(users) == 1)
      debug-assert(head(users) == c.protected-end);
      // gts-debug("cleanups", "Removing end-protected user of %=.\n", temp);
      remove-user!(temp, c.protected-end);
    end if;
  end if;
  next-method()
end method optimize;

define method optimize (c :: <if>) => (b :: <boolean>)
  next-method()
    | run-optimizer("RENAME", maybe-rename-temporaries-in-conditional, c)
end method optimize;

