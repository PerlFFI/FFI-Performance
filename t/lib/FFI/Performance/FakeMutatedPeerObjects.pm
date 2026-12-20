package FFI::Performance::FakeMutatedPeerObjects;

# Fixture for t/benchmark.t: like FakeGood, but each call to
# test_handle_peer returns a new object and changes every object it returned
# before to wrap the new address.

use strict;
use warnings;
use Scalar::Util qw( weaken );
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_peer => do {
      my @returned;
      sub {
        my $peer = FFI::Performance::FakeGood::Handle::peer($_[0]);
        @returned = grep { defined } @returned;
        $$_ = $$peer for @returned;
        push @returned, $peer;
        weaken $returned[-1];
        $peer;
      };
    },
  );
}

1;
