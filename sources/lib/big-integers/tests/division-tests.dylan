Module: big-integers-test-suite-app
License: See License.txt in this distribution for details.

define test test-signed-double-integer-division ()
  let word-base = ash(1, $machine-word-size);
  let quotient-magnitude = ash(1, $machine-word-size - 1);

  let (quotient, remainder) = truncate/(-word-base, 2);
  assert-equal(-quotient-magnitude, quotient);
  assert-equal(0, remainder);

  let (quotient, remainder) = truncate/(-word-base, -2);
  assert-equal(quotient-magnitude, quotient);
  assert-equal(0, remainder);

  let (quotient, remainder) = truncate/(-word-base + 1, 2);
  assert-equal(-quotient-magnitude + 1, quotient);
  assert-equal(-1, remainder);

  let (quotient, remainder) = truncate/(word-base + 1, -2);
  assert-equal(-quotient-magnitude, quotient);
  assert-equal(1, remainder);

  let (quotient, remainder) = floor/(-word-base + 1, 2);
  assert-equal(-quotient-magnitude, quotient);
  assert-equal(1, remainder);

  let (quotient, remainder) = ceiling/(-word-base + 1, 2);
  assert-equal(-quotient-magnitude + 1, quotient);
  assert-equal(-1, remainder);
end test;

define test test-double-integer-division-boundaries ()
  let smallest-divisor = dylan/$minimum-integer;
  let dividend = ash(smallest-divisor, $machine-word-size) + 1;

  let (quotient, remainder) = truncate/(dividend, smallest-divisor);
  assert-equal(ash(1, $machine-word-size) - 1, quotient);
  assert-equal(smallest-divisor + 1, remainder);

  let smallest-dividend = lognot($maximum-integer);
  let (quotient, remainder) = truncate/(smallest-dividend, 1);
  assert-equal(smallest-dividend, quotient);
  assert-equal(0, remainder);
  assert-signals(<arithmetic-overflow-error>, truncate/(smallest-dividend, -1));
  assert-signals(<division-by-zero-error>, truncate/(smallest-dividend, 0));

  let (quotient, remainder) = truncate/(0, 2);
  assert-equal(0, quotient);
  assert-equal(0, remainder);
end test;

define suite big-integers-test-suite ()
  test test-signed-double-integer-division;
  test test-double-integer-division-boundaries;
end suite;

run-test-application(big-integers-test-suite);
