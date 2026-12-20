package FFI::Performance::FakeSharedHandleObject;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_first returns the same object every time.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_first => do { my $h = FFI::Performance::FakeGood::Handle::first(); sub { $h } },
  );
}

1;
