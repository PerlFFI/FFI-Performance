package FFI::Performance::FakeUncheckedHandle;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_value accepts anything, like an opaque pointer, instead of only a handle object.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_value => sub { FFI::Performance::FakeGood::Handle::value_opaque(ref $_[0] ? ${ $_[0] } : $_[0]) },
  );
}

1;
