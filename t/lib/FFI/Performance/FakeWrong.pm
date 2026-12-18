package FFI::Performance::FakeWrong;

# Fixture for t/benchmark.t: test1 returns the wrong value.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 );

sub test1 { $_[0] + 1 }
sub test2 { $_[0] }
sub test3 { my $t = 0; $t += $_ for @_; $t }

1;
