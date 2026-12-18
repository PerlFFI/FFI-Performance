package FFI::Performance::FakeVoidNoop;

# Fixture for t/benchmark.t: like FakeGood, but test_void does nothing.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_void => sub { return },
  );
}

1;
