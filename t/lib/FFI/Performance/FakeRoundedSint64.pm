package FFI::Performance::FakeRoundedSint64;

# Fixture for t/benchmark.t: like FakeGood, but test_sint64 returns a double, rounding the value.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_sint64 => sub { $_[0] + 0.5 - 0.5 },
  );
}

1;
