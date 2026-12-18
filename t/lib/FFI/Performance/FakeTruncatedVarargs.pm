package FFI::Performance::FakeTruncatedVarargs;

# Fixture for t/benchmark.t: like FakeGood, but variadic values are truncated to 32 bits.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_varargs => sub { my($n, @v) = @_; my $t = 0; $t += unpack('l', pack('l', $_)) for @v[0..$n-1]; $t },
  );
}

1;
