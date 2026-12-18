package FFI::Performance::FakeCrash;

# Fixture for t/benchmark.t: the process is killed by a signal mid-run.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 );

sub test1 { kill 'KILL', $$; $_[0] }
sub test2 { $_[0] }
sub test3 { my $t = 0; $t += $_ for @_; $t }

1;
