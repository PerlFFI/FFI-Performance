package FFI::Performance::FakeUncheckedPeer;

# Fixture for t/benchmark.t: like FakeGood, but test_handle_peer accepts anything, like an opaque pointer, instead of only a handle object.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_handle_peer => sub { FFI::Performance::FakeGood::_handle_obj(FFI::Performance::FakeGood::Handle::peer_opaque(ref $_[0] ? ${ $_[0] } : $_[0])) },
  );
}

1;
