package FFI::Performance::FakeDispatch;

# Fixture for t/benchmark.t: like FakeGood, but reports a dispatch path for
# each binding, as Affix does.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__);
}

sub dispatch { ( test1 => 'fast', test2 => 'generic', test3 => 'generic' ) }

1;
