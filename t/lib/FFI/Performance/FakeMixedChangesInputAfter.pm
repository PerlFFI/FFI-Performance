package FFI::Performance::FakeMixedChangesInputAfter;

# Fixture for t/benchmark.t: like FakeGood, but test_array_mixed returns
# the right checksum and then changes an element of its uint8[].

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_array_mixed => sub {
      my $h = FFI::Performance::FakeGood::test_array_mixed(@_);
      $_[5][3]++;
      $h;
    },
  );
}

1;
