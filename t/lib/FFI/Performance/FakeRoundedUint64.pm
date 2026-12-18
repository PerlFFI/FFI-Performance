package FFI::Performance::FakeRoundedUint64;

# Fixture for t/benchmark.t: like FakeGood, but test_uint64 returns a double, rounding 2**64 - 1 to 2**64.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_uint64 => sub { $_[0] + 0.5 - 0.5 },
  );
}

1;
