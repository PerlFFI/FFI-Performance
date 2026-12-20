package FFI::Performance::FakeMixedAnyObject;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_mixed accepts an object of any class, not only a handle object.

use strict;
use warnings;
use Scalar::Util ();
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_mixed => sub { die "not an object\n" unless Scalar::Util::blessed($_[0]); FFI::Performance::FakeGood::Handle::mixed_opaque(${ $_[0] }, @_[1..3]) },
  );
}

1;
