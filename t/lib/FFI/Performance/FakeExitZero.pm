package FFI::Performance::FakeExitZero;

# Fixture for t/benchmark.t: the process exits with status 0 mid-run,
# before writing any results.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 );

sub test1 { exit 0 }

1;
