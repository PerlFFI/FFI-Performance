package FFI::Performance::FakeArrayChangesInput;

# Fixture for t/benchmark.t: like FakeGood, but test_array_uint32 changes an
# element of the array it only reads, as a wrong write-back would.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_array_uint32 => sub {
      my($a, $n) = @_;
      my $h = FFI::Performance::FakeGood::_checksum('uint32', $a, $n);
      $a->[0]++;
      $h;
    },
  );
}

1;
