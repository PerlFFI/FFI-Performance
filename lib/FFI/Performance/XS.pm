package FFI::Performance::XS;

use strict;
use warnings;
use base qw( Exporter );

# test_sint64, test_uint64, test_mixed and test_varargs need 64-bit Perl
# integers and are only compiled when IVs are 64 bits; @EXPORT is filtered
# below to what was actually compiled.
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

our $VERSION = '0.01';

require XSLoader;
XSLoader::load('FFI::Performance::XS', $VERSION);

# The handle functions are xsubs in the handle class, so they can be called
# as methods; the same xsubs are exported as test_handle_<method> (see cases
# 28-36 in FFI::Performance::Cases).
foreach my $method (qw( value first peer mixed ))
{
  no strict 'refs';
  *{"test_handle_$_"} = \&{"FFI::Performance::XS::Handle::$_"} for $method, "${method}_opaque";
}

@EXPORT = grep { __PACKAGE__->can($_) } @EXPORT;

# Helpers used by FFI::Performance::Cases outside the timed code.  Records
# are hash references; callbacks are plain code references; opaque pointers
# are integers.
sub make_point     { +{ x => $_[0], y => $_[1] } }
sub point_xy       { @{ $_[0] }{qw( x y )} }
sub make_callback  { $_[0] }
sub opaque_address { $_[0] }
sub make_varargs   { [ @_ ] }
# handle objects are references to the address, blessed into the handle class
sub handle_address { ref $_[0] eq 'FFI::Performance::XS::Handle' ? ${ $_[0] } : undef }

sub new
{
  my($class) = @_;
  bless {}, $class;
}

1;
