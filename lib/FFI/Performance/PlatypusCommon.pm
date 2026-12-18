package FFI::Performance::PlatypusCommon;

use strict;
use warnings;
use FFI::Platypus 2.12;
use FFI::CheckLib qw( find_lib );

# Shared by FFI::Performance::PlatypusAttach (attached xsubs) and
# FFI::Performance::PlatypusCall (function objects) for every signature in
# FFI::Performance::Cases.  Both use the same api => 2 FFI::Platypus object,
# types and record class, so they differ only in how the function is called.

package
  FFI::Performance::PlatypusCommon::Point;

use FFI::Platypus::Record;

record_layout_1(
  sint32 => 'x',
  sint32 => 'y',
);

package FFI::Performance::PlatypusCommon;

our @FUNCTIONS = qw(
  test1 test2 test3 test4 test5
  test_zero test_void test_void_count
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  test_point_ptr test_point_val test_point_ret
  test_varargs test_callback
);

our @HELPERS = qw( make_point point_xy make_callback opaque_address make_varargs );

my %signatures = (
  test1            => [ ['int']                                   => 'int'    ],
  test2            => [ ['string']                                => 'string' ],
  test3            => [ [ ('int') x 10 ]                          => 'int'    ],
  test4            => [ ['int*', 'int*']                          => 'int'    ],
  test5            => [ ['int', 'int[]']                          => 'int'    ],
  test_zero        => [ []                                        => 'int'    ],
  test_void        => [ []                                        => 'void'   ],
  test_void_count  => [ []                                        => 'int'    ],
  test_sint8       => [ ['sint8']                                 => 'sint8'  ],
  test_uint8       => [ ['uint8']                                 => 'uint8'  ],
  test_sint16      => [ ['sint16']                                => 'sint16' ],
  test_uint16      => [ ['uint16']                                => 'uint16' ],
  test_sint32      => [ ['sint32']                                => 'sint32' ],
  test_uint32      => [ ['uint32']                                => 'uint32' ],
  test_sint64      => [ ['sint64']                                => 'sint64' ],
  test_uint64      => [ ['uint64']                                => 'uint64' ],
  test_float       => [ ['float']                                 => 'float'  ],
  test_double      => [ ['double']                                => 'double' ],
  test_double_pair => [ ['double', 'double']                      => 'double' ],
  test_mixed       => [ [qw( sint8 uint16 sint32 sint64 float double )] => 'double' ],
  test_int6        => [ [ ('int') x 6 ]                           => 'int'    ],
  test_opaque_new  => [ []                                        => 'opaque' ],
  test_opaque      => [ ['opaque']                                => 'opaque' ],
  test_point_ptr   => [ ['point*']                                => 'sint32' ],
  test_point_val   => [ ['point']                                 => 'sint32' ],
  test_point_ret   => [ ['sint32', 'sint32']                      => 'point'  ],
  # variadic: one fixed int, then three sint64
  test_varargs     => [ ['int'], [ ('sint64') x 3 ]               => 'sint64' ],
  test_callback    => [ ['callback', 'int']                       => 'int'    ],
);

my $ffi;

sub ffi
{
  return $ffi if $ffi;

  my $lib = find_lib lib => 'foo', libpath => 'foo';
  die "no such library" unless defined $lib && -e $lib;

  $ffi = FFI::Platypus->new( api => 2, lib => [$lib] );
  $ffi->type('record(FFI::Performance::PlatypusCommon::Point)' => 'point');
  $ffi->type('(int)->int' => 'callback');
  $ffi;
}

sub signature { @{ $signatures{$_[1]} } }

# Helpers used by FFI::Performance::Cases outside the timed code.  Records are
# FFI::Platypus::Record objects; callbacks are FFI::Platypus closures, which
# must be kept alive while C can call them; opaque pointers are integers.
sub make_point     { FFI::Performance::PlatypusCommon::Point->new( x => $_[0], y => $_[1] ) }
sub point_xy       { ($_[0]->x, $_[0]->y) }
sub make_callback  { ffi()->closure($_[0]) }
sub opaque_address { $_[0] }
# the variadic types are fixed when the function is attached
sub make_varargs   { [ @_ ] }

# Install the helpers into an implementation's package.
sub install_helpers
{
  my($class, $pkg) = @_;
  no strict 'refs';
  *{"${pkg}::$_"} = \&{$_} for @HELPERS;
}

1;
