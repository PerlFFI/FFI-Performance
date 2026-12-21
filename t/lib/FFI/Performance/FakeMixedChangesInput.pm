package FFI::Performance::FakeMixedChangesInput;

# Fixture for t/benchmark.t: like FakeGood, but test_array_mixed changes an
# element of its sint32[4] before computing its checksum, so its result
# matches a checksum computed from the arrays after the call.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_array_mixed => sub {
      $_[3][0]++;
      FFI::Performance::FakeGood::test_array_mixed(@_);
    },
  );
}

1;
