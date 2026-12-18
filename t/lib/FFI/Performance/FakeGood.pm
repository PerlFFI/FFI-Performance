package FFI::Performance::FakeGood;

# Fixture for t/benchmark.t: correct pure-Perl implementation of every case.

use strict;
use warnings;
use base qw( Exporter );

our @EXPORT = qw(
  test1 test2 test3 test4 test5
  test_zero test_void test_void_count
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  test_point_ptr test_point_val test_point_ret
  test_varargs test_callback
  make_point point_xy make_callback opaque_address make_varargs
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

sub test1 { $_[0] }
sub test2 { $_[0] }
sub test3 { my $t = 0; $t += $_ for @_; $t }
sub test4 { my($x, $y) = map { $$_ + 1 } @_[0,1]; eval { ${$_[0]} = $x; ${$_[1]} = $y }; $x + $y }
sub test5 { my($n, $a) = @_; my $t = 0; $t += $a->[$_] for 0..$n-1; $t }

sub test_zero { 42 }
my $void_calls = 0;
sub test_void { $void_calls++; return }
sub test_void_count { $void_calls }
sub test_sint8  { $_[0] }
sub test_uint8  { $_[0] }
sub test_sint16 { $_[0] }
sub test_uint16 { $_[0] }
sub test_sint32 { $_[0] }
sub test_uint32 { $_[0] }
sub test_sint64 { $_[0] }
sub test_uint64 { $_[0] }
sub test_float  { $_[0] }
sub test_double { $_[0] }
sub test_double_pair { $_[0] + $_[1] }
sub test_mixed  { my $t = 0; $t += $_ for @_; $t }
sub test_int6   { my $t = 0; $t += $_ for @_; $t }
sub test_opaque_new { 0x1000 }
sub test_opaque { $_[0] }
sub test_point_ptr { $_[0]->{x} * 100 + $_[0]->{y} }
sub test_point_val { $_[0]->{x} * 100 + $_[0]->{y} }
sub test_point_ret { +{ x => $_[0], y => $_[1] } }
sub test_varargs { my($n, @v) = @_; my $t = 0; $t += $_ for @v[0..$n-1]; $t }
sub test_callback { $_[0]->($_[1]) + 1 }

sub make_point     { +{ x => $_[0], y => $_[1] } }
sub point_xy       { @{ $_[0] }{qw( x y )} }
sub make_callback  { $_[0] }
sub opaque_address { $_[0] }
sub make_varargs   { [ @_ ] }

# Make $package a copy of this implementation with some functions replaced,
# for fixtures that break exactly one case.
sub derive
{
  my($class, $package, %override) = @_;
  no strict 'refs';
  foreach my $name (@EXPORT)
  {
    *{"${package}::$name"} = $override{$name} // \&{"${class}::$name"};
  }
  @{"${package}::EXPORT"} = @EXPORT;
  push @{"${package}::ISA"}, 'Exporter';
}

1;
