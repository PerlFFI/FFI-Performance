package FFI::Performance::FakeLostWriteBack;

# Fixture for t/benchmark.t: declares write-back support, but test4 does not write back.

use strict;
use warnings;
use FFI::Performance::FakeGood ();
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 test4 );
our $WRITEBACK = 1;

*test1 = \&FFI::Performance::FakeGood::test1;
*test2 = \&FFI::Performance::FakeGood::test2;
*test3 = \&FFI::Performance::FakeGood::test3;

sub test4 { ${$_[0]} + ${$_[1]} + 2 }

1;
