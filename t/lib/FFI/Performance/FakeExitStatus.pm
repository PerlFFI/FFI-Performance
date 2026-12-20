package FFI::Performance::FakeExitStatus;

# Fixture for t/benchmark.t: the process exits with status 3 mid-run.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 );

sub test1 { exit 3 }

1;
