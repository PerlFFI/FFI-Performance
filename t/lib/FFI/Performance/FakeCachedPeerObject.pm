package FFI::Performance::FakeCachedPeerObject;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_peer returns a cached object for each handle instead of a new one.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_peer => do { my %cache; sub { my $peer = FFI::Performance::FakeGood::Handle::peer($_[0]); $cache{$$peer} //= $peer } },
  );
}

1;
