package FFI::Performance::FakeAliasedRecord;

# Fixture for t/benchmark.t: like FakeGood, but test_point_ret reuses one record for every call.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_point_ret => do { my $p = {}; sub { @$p{qw( x y )} = @_; $p } },
  );
}

1;
