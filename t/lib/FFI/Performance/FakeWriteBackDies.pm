package FFI::Performance::FakeWriteBackDies;

# Fixture for t/benchmark.t: test4 dies when given writable scalars.

use strict;
use warnings;
use FFI::Performance::FakeGood ();
use base qw( Exporter );

our @EXPORT = qw( test1 test2 test3 test4 );

*test1 = \&FFI::Performance::FakeGood::test1;
*test2 = \&FFI::Performance::FakeGood::test2;
*test3 = \&FFI::Performance::FakeGood::test3;

sub test4
{
  my($x, $y) = (${$_[0]} + 1, ${$_[1]} + 1);
  die "FakeWriteBackDies: cannot write back\n" unless Internals::SvREADONLY(${$_[0]});
  $x + $y;
}

1;
