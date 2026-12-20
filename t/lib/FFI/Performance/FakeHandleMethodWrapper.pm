package FFI::Performance::FakeHandleMethodWrapper;

# Fixture for t/benchmark.t: like FakeGood, but the value method is a different function from test_handle_value.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_value => sub { FFI::Performance::FakeGood::Handle::value(@_) },
  );
}

1;
