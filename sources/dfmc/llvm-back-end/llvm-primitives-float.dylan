Module: dfmc-llvm-back-end
Copyright:    Original Code is Copyright (c) 1995-2004 Functional Objects, Inc.
              Additional code is Copyright 2009-2010 Gwydion Dylan Maintainers
              All rights reserved.
License:      See License.txt in this distribution for details.
Warranty:     Distributed WITHOUT WARRANTY OF ANY KIND

/// Single Float

define constant $libm-attribute-list
  = make(<llvm-attribute-list>,
	 function-attributes:
	   llvm-attribute-merge($llvm-attribute-nounwind,
				$llvm-attribute-readnone));

define method op--call-libm
    (be :: <llvm-back-end>, name :: <string>, args :: <sequence>,
     #rest options)
  => (result :: <llvm-value>)
  unless (llvm-builder-global-defined?(be, name))
    let float-type
      = if (name.last == 'f') $llvm-float-type else $llvm-double-type end if;
    let function-type
      = make(<llvm-function-type>,
	     parameter-types:
	       make(<vector>, size: args.size, fill: float-type),
	     return-type: float-type,
	     varargs?: #f);
    let global
      = make(<llvm-function>,
	     name: name,
	     linkage: #"external",
	     type: llvm-pointer-to(be, function-type),
	     attribute-list: $libm-attribute-list);
    llvm-builder-define-global(be, name, global);
  end unless;
  apply(ins--call, be, llvm-builder-global(be, name), args,
	attribute-list: $libm-attribute-list,
	options)
end method;

define function op--float-divide
    (be :: <llvm-back-end>, dividend :: <llvm-value>, divisor :: <llvm-value>,
     magnitude-mask :: <llvm-integer-constant>, infinity :: <llvm-integer-constant>)
 => (ratio :: <llvm-value>)
  if (instance?(be, <llvm-x86_64-linux-back-end>))
    let raw-type = magnitude-mask.llvm-value-type;
    let zero = make(<llvm-integer-constant>, type: raw-type, integer: 0);
    let zero-divisor-bb = make(<llvm-basic-block>);
    let error-bb = make(<llvm-basic-block>);
    let divide-bb = make(<llvm-basic-block>);
    let divisor-bits = ins--bitcast(be, divisor, raw-type);
    let divisor-magnitude = ins--and(be, divisor-bits, magnitude-mask);
    let zero-divisor? = ins--icmp-eq(be, divisor-magnitude, zero);
    ins--br(be, zero-divisor?, zero-divisor-bb, divide-bb);

    ins--block(be, zero-divisor-bb);
    let dividend-bits = ins--bitcast(be, dividend, raw-type);
    let dividend-magnitude = ins--and(be, dividend-bits, magnitude-mask);
    let nonzero? = ins--icmp-ne(be, dividend-magnitude, zero);
    let finite? = ins--icmp-ult(be, dividend-magnitude, infinity);
    ins--br(be, ins--and(be, nonzero?, finite?), error-bb, divide-bb);

    ins--block(be, error-bb);
    // The error call supplies an unwind edge inside a protected body.
    op--call-error-iep(be, #"float-divide-by-0");

    ins--block(be, divide-bb);
  end if;
  ins--fdiv(be, dividend, divisor)
end function;

define function op--float-multiply
    (be :: <llvm-back-end>, x :: <llvm-value>, y :: <llvm-value>,
     raw-type :: <llvm-integer-type>, fraction-bits :: <integer>, bias :: <integer>)
 => (product :: <llvm-value>)
  if (instance?(be, <llvm-aarch64-linux-back-end>))
    let word-type = be.%type-table["iWord"];
    let wide-type = be.%type-table["iDoubleWord"];
    let hidden-bit = generic/ash(1, fraction-bits);
    let fraction-mask = generic/-(hidden-bit, 1);
    let exponent-mask = 2 * bias + 1;
    // The maximum normal exponent is bias. The sum still includes both biases.
    let overflow-exponent = 3 * bias;
    let check-bb = make(<llvm-basic-block>);
    let boundary-bb = make(<llvm-basic-block>);
    let overflow-bb = make(<llvm-basic-block>);
    let tiny-test-bb = make(<llvm-basic-block>);
    let underflow-bb = make(<llvm-basic-block>);
    let multiply-bb = make(<llvm-basic-block>);

    local method exponent-and-fraction (value)
            let bits = op--integer-cast(be, ins--bitcast(be, value, raw-type), word-type);
            values(ins--and(be, ins--lshr(be, bits, fraction-bits), exponent-mask),
                   ins--and(be, bits, fraction-mask))
          end method,
          method wide-constant (value)
            make(<llvm-integer-constant>, type: wide-type, integer: value)
          end method;

    let (x-exponent, x-fraction) = exponent-and-fraction(x);
    let (y-exponent, y-fraction) = exponent-and-fraction(y);
    let x-zero-exponent? = ins--icmp-eq(be, x-exponent, 0);
    let y-zero-exponent? = ins--icmp-eq(be, y-exponent, 0);
    let exponent-sum = ins--add(be, x-exponent, y-exponent);
    // For normal operands the exponent sum rules out both errors in the usual range.
    let near-limit?
      = ins--or(be, ins--icmp-ule(be, exponent-sum, bias),
                    ins--icmp-uge(be, exponent-sum, overflow-exponent));
    let zero-exponent? = ins--or(be, x-zero-exponent?, y-zero-exponent?);
    ins--br(be, ins--or(be, near-limit?, zero-exponent?), check-bb, multiply-bb);

    ins--block(be, check-bb);
    let x-finite? = ins--icmp-ne(be, x-exponent, exponent-mask);
    let y-finite? = ins--icmp-ne(be, y-exponent, exponent-mask);
    let x-nonzero? = ins--icmp-ne(be, ins--or(be, x-exponent, x-fraction), 0);
    let y-nonzero? = ins--icmp-ne(be, ins--or(be, y-exponent, y-fraction), 0);
    let finite? = ins--and(be, x-finite?, y-finite?);
    let nonzero? = ins--and(be, x-nonzero?, y-nonzero?);
    ins--br(be, ins--and(be, finite?, nonzero?), boundary-bb, multiply-bb);

    ins--block(be, boundary-bb);
    let x-significand = ins--or(be, x-fraction, ins--select(be, x-zero-exponent?, 0, hidden-bit));
    let y-significand = ins--or(be, y-fraction, ins--select(be, y-zero-exponent?, 0, hidden-bit));
    let effective-exponent-sum
      = ins--add(be, ins--select(be, x-zero-exponent?, 1, x-exponent),
                     ins--select(be, y-zero-exponent?, 1, y-exponent));
    let exact-product = ins--mul(be, ins--zext(be, x-significand, wide-type),
                                    ins--zext(be, y-significand, wide-type));
    // At the highest exponent, the midpoint above the largest finite value
    // rounds to infinity.
    let high-product = ins--lshr(be, exact-product, wide-constant(fraction-bits - 1));
    let overflow-significand = generic/-(generic/ash(1, fraction-bits + 2), 1);
    let rounds-up? = ins--icmp-uge(be, high-product, wide-constant(overflow-significand));
    let rounds-to-infinity?
      = ins--and(be, ins--icmp-eq(be, effective-exponent-sum, overflow-exponent), rounds-up?);
    let overflows?
      = ins--or(be, ins--icmp-ugt(be, effective-exponent-sum, overflow-exponent),
                   rounds-to-infinity?);
    ins--br(be, overflows?, overflow-bb, tiny-test-bb);

    ins--block(be, overflow-bb);
    op--call-error-iep(be, #"float-overflow");

    ins--block(be, tiny-test-bb);
    let leading-zeros = ins--call-intrinsic(be, "llvm.ctlz", vector(exact-product, $llvm-true));
    let trailing-zeros = ins--call-intrinsic(be, "llvm.cttz", vector(exact-product, $llvm-true));
    let high-bit
      = ins--sub(be, wide-type.llvm-integer-type-width - 1, ins--trunc(be, leading-zeros, word-type));
    let low-bit = ins--trunc(be, trailing-zeros, word-type);
    // AArch64 detects tininess before rounding. A tiny product is exact if
    // its lowest set bit is at or above the smallest subnormal exponent.
    let tiny?
      = ins--icmp-ult(be, ins--add(be, effective-exponent-sum, high-bit),
                     bias + 2 * fraction-bits + 1);
    let inexact?
      = ins--icmp-ult(be, ins--add(be, effective-exponent-sum, low-bit),
                     bias + fraction-bits + 1);
    ins--br(be, ins--and(be, tiny?, inexact?), underflow-bb, multiply-bb);

    ins--block(be, underflow-bb);
    op--call-error-iep(be, #"float-underflow");

    ins--block(be, multiply-bb);
  end if;
  ins--fmul(be, x, y)
end function;

define side-effect-free stateless dynamic-extent mapped &primitive-descriptor primitive-single-float-as-raw
    (x :: <single-float>) => (r :: <raw-single-float>);
  let ptr
    = op--getslotptr(be, x, #"<single-float>", #"%single-float-data");
  ins--load(be, ptr, alignment: back-end-word-size(be));
end;

define side-effect-free stateless dynamic-extent mapped &runtime-primitive-descriptor primitive-raw-as-single-float
    (r :: <raw-single-float>) => (x :: <single-float>);
  let result  = op--allocate-untraced(be, #"<single-float>");
  let ptr
    = op--getslotptr(be, result, #"<single-float>", #"%single-float-data");
  ins--store(be, r, ptr, alignment: back-end-word-size(be));
  result
end;

// NOTE: The Dylan library expects this primitive to round towards
// zero (i.e., truncate)
define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-as-integer
    (f :: <raw-single-float>) => (i :: <raw-integer>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-integer>"));
  ins--fptosi(be, f, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-integer-as-single-float
    (x :: <raw-integer>) => (z :: <raw-single-float>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-single-float>"));
  ins--sitofp(be, x, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-as-double-integer
    (f :: <raw-single-float>) => (low :: <raw-machine-word>, high :: <raw-machine-word>);
  let full = ins--fptosi(be, f, be.%type-table["iDoubleWord"]);
  op--split-double-integer(be, full)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-integer-as-single-float
    (low :: <raw-machine-word>, high :: <raw-machine-word>) => (f :: <raw-single-float>);
  let full = op--double-integer-merge(be, low, high);
  let type = llvm-reference-type(be, dylan-value(#"<raw-single-float>"));
  ins--sitofp(be, full, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-cast-single-float-as-machine-word
    (f :: <raw-single-float>) => (b :: <raw-machine-word>);
  let f-bits = ins--bitcast(be, f, $llvm-i32-type);
  if (back-end-word-size(be) = 4)
    f-bits
  else
    let type = llvm-reference-type(be, dylan-value(#"<raw-machine-word>"));
    ins--zext(be, f-bits, type)
  end if
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-cast-machine-word-as-single-float
    (b :: <raw-machine-word>) => (f :: <raw-single-float>);
  let f-bits
    = if (back-end-word-size(be) = 4)
        b
      else
        ins--trunc(be, b, $llvm-i32-type)
      end if;
  ins--bitcast(be, f-bits, $llvm-float-type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-negate
    (x :: <raw-single-float>) => (negated :: <raw-single-float>);
  ins--fsub(be, -0.0s0, x)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-add
    (x :: <raw-single-float>, y :: <raw-single-float>) => (sum :: <raw-single-float>);
  ins--fadd(be, x, y)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-subtract
    (x :: <raw-single-float>, y :: <raw-single-float>) => (difference :: <raw-single-float>);
  ins--fsub(be, x, y);
end;

define side-effecting stateful dynamic-extent can-unwind &primitive-descriptor primitive-single-float-multiply
    (x :: <raw-single-float>, y :: <raw-single-float>) => (product :: <raw-single-float>);
  op--float-multiply(be, x, y, $llvm-i32-type, 23, 127)
end;

define side-effecting stateful dynamic-extent can-unwind &primitive-descriptor primitive-single-float-divide
    (x :: <raw-single-float>, y :: <raw-single-float>) => (ratio :: <raw-single-float>);
  op--float-divide(be, x, y, i32(#x7fffffff), i32(#x7f800000))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-equals?
    (x :: <raw-single-float>, y :: <raw-single-float>) => (equal? :: <boolean>);
  let cmp = ins--fcmp-oeq(be, x, y);
  op--boolean(be, cmp)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-less-than?
    (x :: <raw-single-float>, y :: <raw-single-float>) => (less? :: <boolean>);
  let cmp = ins--fcmp-olt(be, x, y);
  op--boolean(be, cmp)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-sqrt
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  ins--call-intrinsic(be, "llvm.sqrt", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-log
    (x :: <raw-single-float>) => (z :: <raw-single-float>)
  ins--call-intrinsic(be, "llvm.log", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-exp
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  ins--call-intrinsic(be, "llvm.exp", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-expt
    (base :: <raw-single-float>, power :: <raw-single-float>) => (z :: <raw-single-float>);
  ins--call-intrinsic(be, "llvm.pow", vector(base, power))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-sin
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  ins--call-intrinsic(be, "llvm.sin", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-cos
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  ins--call-intrinsic(be, "llvm.cos", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-tan
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  op--call-libm(be, "tanf", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-asin
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  op--call-libm(be, "asinf", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-acos
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  op--call-libm(be, "acosf", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-atan
    (x :: <raw-single-float>) => (z :: <raw-single-float>);
  op--call-libm(be, "atanf", vector(x))
end;


/// Double Float

define side-effect-free stateless dynamic-extent mapped &primitive-descriptor primitive-double-float-as-raw
    (x :: <double-float>) => (r :: <raw-double-float>);
  let ptr
    = op--getslotptr(be, x, #"<double-float>", #"%double-float-data");
  ins--load(be, ptr, alignment: back-end-word-size(be));
end;

define side-effect-free stateless dynamic-extent mapped &runtime-primitive-descriptor primitive-raw-as-double-float
    (r :: <raw-double-float>) => (x :: <double-float>);
  let result = op--allocate-untraced(be, #"<double-float>");
  let ptr
    = op--getslotptr(be, result, #"<double-float>", #"%double-float-data");
  ins--store(be, r, ptr, alignment: back-end-word-size(be));
  result
end;

// NOTE: The Dylan library expects this primitive to round towards
// zero (i.e., truncate)
define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-as-integer
    (f :: <raw-double-float>) => (i :: <raw-integer>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-integer>"));
  ins--fptosi(be, f, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-integer-as-double-float
    (x :: <raw-integer>) => (z :: <raw-double-float>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-double-float>"));
  ins--sitofp(be, x, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-as-double-integer
    (f :: <raw-double-float>)
 => (low :: <raw-machine-word>, high :: <raw-machine-word>);
  let full = ins--fptosi(be, f, be.%type-table["iDoubleWord"]);
  op--split-double-integer(be, full)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-integer-as-double-float
    (low :: <raw-machine-word>, high :: <raw-machine-word>)
 => (f :: <raw-double-float>);
  let full = op--double-integer-merge(be, low, high);
  let type = llvm-reference-type(be, dylan-value(#"<raw-double-float>"));
  ins--sitofp(be, full, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-cast-double-float-as-machine-words
    (f :: <raw-double-float>)
 => (low :: <raw-machine-word>, high :: <raw-machine-word>);
  let word-size = back-end-word-size(be);
  let type = llvm-reference-type(be, dylan-value(#"<raw-machine-word>"));

  let f-bits = ins--bitcast(be, f, $llvm-i64-type);
  if (word-size = 4)
    let low = ins--trunc(be, f-bits, type);
    let high-64 = ins--lshr(be, f-bits, i64(32));
    let high = ins--trunc(be, high-64, type);
    values(low, high)
  elseif (word-size = 8)
    let low-mask = generic/-(generic/ash(1, 32), 1);
    let low = ins--and(be, f-bits, low-mask);
    let high = ins--lshr(be, f-bits, i64(32));
    values(low, high)
  else
    error("Unsupported word-size "
            "for primitive-cast-double-float-as-machine-words");
  end if
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-cast-machine-words-as-double-float
    (low :: <raw-machine-word>, high :: <raw-machine-word>)
 => (f :: <raw-double-float>);
  let word-size = back-end-word-size(be);
  let f-bits
    = if (word-size = 4)
        let low-64 = ins--zext(be, low, $llvm-i64-type);
        let high-64 = ins--zext(be, high, $llvm-i64-type);
        let high-64-shifted = ins--shl(be, high-64, i64(32));
        ins--or(be, high-64-shifted, low-64)
      elseif (word-size = 8)
        let high-shifted = ins--shl(be, high, i64(32));
        ins--or(be, high-shifted, low)
      end if;
  ins--bitcast(be, f-bits, $llvm-double-type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-negate
    (x :: <raw-double-float>) => (negated :: <raw-double-float>);
  ins--fsub(be, -0.0d0, x)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-add
    (x :: <raw-double-float>, y :: <raw-double-float>)
 => (sum :: <raw-double-float>);
  ins--fadd(be, x, y)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-subtract
    (x :: <raw-double-float>, y :: <raw-double-float>)
 => (difference :: <raw-double-float>);
  ins--fsub(be, x, y);
end;

define side-effecting stateful dynamic-extent can-unwind &primitive-descriptor primitive-double-float-multiply
    (x :: <raw-double-float>, y :: <raw-double-float>)
 => (product :: <raw-double-float>);
  op--float-multiply(be, x, y, $llvm-i64-type, 52, 1023)
end;

define side-effecting stateful dynamic-extent can-unwind &primitive-descriptor primitive-double-float-divide
    (x :: <raw-double-float>, y :: <raw-double-float>)
 => (ratio :: <raw-double-float>);
  op--float-divide(be, x, y, i64(#x7fffffffffffffff), i64(#x7ff0000000000000))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-equals?
    (x :: <raw-double-float>, y :: <raw-double-float>) => (equal? :: <boolean>);
  let cmp = ins--fcmp-oeq(be, x, y);
  op--boolean(be, cmp)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-less-than?
    (x :: <raw-double-float>, y :: <raw-double-float>) => (less? :: <boolean>);
  let cmp = ins--fcmp-olt(be, x, y);
  op--boolean(be, cmp)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-sqrt
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.sqrt", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-log
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.log", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-exp
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.exp", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-expt
    (base :: <raw-double-float>, power :: <raw-double-float>)
 => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.pow", vector(base, power))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-sin
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.sin", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-cos
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  ins--call-intrinsic(be, "llvm.cos", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-tan
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  op--call-libm(be, "tan", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-asin
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  op--call-libm(be, "asin", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-acos
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  op--call-libm(be, "acos", vector(x))
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-atan
    (x :: <raw-double-float>) => (z :: <raw-double-float>);
  op--call-libm(be, "atan", vector(x))
end;


/// Inter-float Conversions

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-single-float-as-double
    (s :: <raw-single-float>) => (d :: <raw-double-float>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-double-float>"));
  ins--fpext(be, s, type)
end;

define side-effect-free stateless dynamic-extent &primitive-descriptor primitive-double-float-as-single
    (d :: <raw-double-float>) => (s :: <raw-single-float>);
  let type = llvm-reference-type(be, dylan-value(#"<raw-single-float>"));
  ins--fptrunc(be, d, type)
end;
