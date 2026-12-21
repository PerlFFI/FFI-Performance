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
  test_handle_value test_handle_value_opaque test_handle_first test_handle_first_opaque
  test_handle_peer test_handle_peer_opaque test_handle_mixed test_handle_mixed_opaque
  handle_address
  test_array_sint32 test_array_sint32_ptr test_array_uint32 test_array_uint8
  test_array_sint64 test_array_double test_array_string test_array_flip_sint32
  test_array_mixed
);

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

# test_array_flip_sint32 writes its array back (cases 52-54)
our $ARRAY_WRITEBACK = 1;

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

# Handles: two fake addresses that are each other's peer, and objects that
# are references to the address blessed into the handle class, as
# object(Class) makes them.  The handle functions are methods of the handle
# class, exported as test_handle_<method>.
my %handle_value = ( 0x2000 => 11, 0x3000 => 22 );
my %handle_peer  = ( 0x2000 => 0x3000, 0x3000 => 0x2000 );
sub _handle_ptr
{
  my($h) = @_;
  die "argument must be an object of class FFI::Performance::FakeGood::Handle\n"
    unless ref $h eq 'FFI::Performance::FakeGood::Handle';
  $$h;
}
sub _handle_obj { my $p = $_[0]; bless \$p, 'FFI::Performance::FakeGood::Handle' }
sub FFI::Performance::FakeGood::Handle::value_opaque { $handle_value{$_[0]} // -1 }
sub FFI::Performance::FakeGood::Handle::value        { $handle_value{_handle_ptr($_[0])} // -1 }
sub FFI::Performance::FakeGood::Handle::first_opaque { 0x2000 }
sub FFI::Performance::FakeGood::Handle::first        { _handle_obj(0x2000) }
sub FFI::Performance::FakeGood::Handle::peer_opaque  { $handle_peer{$_[0]} }
sub FFI::Performance::FakeGood::Handle::peer         { _handle_obj($handle_peer{_handle_ptr($_[0])}) }
sub FFI::Performance::FakeGood::Handle::mixed_opaque { ${$_[3]} = $handle_value{$_[0]} * 100 + $_[2]; length $_[1] }
sub FFI::Performance::FakeGood::Handle::mixed        { FFI::Performance::FakeGood::Handle::mixed_opaque(_handle_ptr($_[0]), @_[1..3]) }
BEGIN {
  no strict 'refs';
  *{"test_handle_$_"} = \&{"FFI::Performance::FakeGood::Handle::$_"}
    for map { ($_, "${_}_opaque") } qw( value first peer mixed );
}

# Arrays: the checksums of foo/array.c, computed by FFI::Performance::Cases.
require FFI::Performance::Cases;
sub _checksum { my($kind, $a, $n) = @_; FFI::Performance::Cases::array_checksum($kind, @{$a}[0 .. $n - 1]) }
sub test_array_sint32     { _checksum('sint32', @_) }
sub test_array_sint32_ptr { _checksum('sint32', @_) }
sub test_array_uint32     { _checksum('uint32', @_) }
sub test_array_uint8      { _checksum('uint8',  @_) }
sub test_array_sint64     { _checksum('sint64', @_) }
sub test_array_double     { _checksum('double', @_) }
sub test_array_string     { _checksum('string', @_) }
sub test_array_flip_sint32
{
  my($a, $n) = @_;
  my $h = _checksum('sint32', $a, $n);
  $_ = -$_ - 1 for @{$a}[0 .. $n - 1];
  $h;
}
sub test_array_mixed
{
  my($i, $pair, $s, $quad, $p, $bytes, $n) = @_;
  my $h = FFI::Performance::Cases::array_checksum('sint32', $i);
  $h = FFI::Performance::Cases::_mix_sint64($h, int($_ * 2)) for @$pair;
  $h = FFI::Performance::Cases::_mix_string($h, $s);
  $h = FFI::Performance::Cases::_mix($h, $_) for @$quad, (defined $p && $p == test_opaque_new() ? 1 : 2), @{$bytes}[0 .. $n - 1], $n;
  $h;
}

sub make_point     { +{ x => $_[0], y => $_[1] } }
sub point_xy       { @{ $_[0] }{qw( x y )} }
sub make_callback  { $_[0] }
sub opaque_address { $_[0] }
sub make_varargs   { [ @_ ] }
sub handle_address { ref $_[0] eq 'FFI::Performance::FakeGood::Handle' ? ${ $_[0] } : undef }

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
