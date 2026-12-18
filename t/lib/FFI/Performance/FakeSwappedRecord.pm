package FFI::Performance::FakeSwappedRecord;

# Fixture for t/benchmark.t: like FakeGood, but records passed by pointer have their members swapped.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_point_ptr => sub { $_[0]->{y} * 100 + $_[0]->{x} },
  );
}

1;
