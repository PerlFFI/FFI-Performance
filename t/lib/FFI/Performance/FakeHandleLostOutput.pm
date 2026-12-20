package FFI::Performance::FakeHandleLostOutput;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_mixed does not write to its output pointer.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_mixed => sub { length $_[1] },
  );
}

1;
