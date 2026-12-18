package FFI::Performance::FakeNoWriteBack;

# Fixture for t/benchmark.t: test4 returns the right value but does not write
# back through its pointers, and there is no test5.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 test4 );

sub test1 { $_[0] }
sub test2 { $_[0] }
sub test3 { my $t = 0; $t += $_ for @_; $t }
sub test4 { ${$_[0]} + ${$_[1]} + 2 }

1;
