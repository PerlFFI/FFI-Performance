package FFI::Performance::FakeDoubleCopyChanged;

# Fixture for t/benchmark.t: like FakeGood, but test_array_double returns
# the right checksum and then changes an element of an array of integral
# values, which only cases 49 and 50 pass (as a fresh copy each call).

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_array_double => sub {
      my $h = FFI::Performance::FakeGood::_checksum('double', @_);
      $_[0][0] += 0.5 unless grep { $_ != int $_ } @{ $_[0] };
      $h;
    },
  );
}

1;
