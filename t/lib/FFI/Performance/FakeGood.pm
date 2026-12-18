package FFI::Performance::FakeGood;

# Fixture for t/benchmark.t: correct pure-Perl implementation of every case.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 test4 test5 );

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in bin/ffi-performance-benchmark).
our $WRITEBACK = 1;

sub test1 { $_[0] }
sub test2 { $_[0] }
sub test3 { my $t = 0; $t += $_ for @_; $t }
sub test4 { my($x, $y) = map { $$_ + 1 } @_[0,1]; eval { ${$_[0]} = $x; ${$_[1]} = $y }; $x + $y }
sub test5 { my($n, $a) = @_; my $t = 0; $t += $a->[$_] for 0..$n-1; $t }

1;
