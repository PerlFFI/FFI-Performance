package FFI::Performance::Raw;

use strict;
use warnings;
use FFI::Raw;
use FFI::CheckLib;
use base qw( Exporter );

our @EXPORT = qw(
  test1 test2 test3
  test_zero test_void test_void_count
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  test_callback
  test_handle_value_opaque test_handle_first_opaque test_handle_peer_opaque
  make_callback opaque_address
);

# FFI::Raw has no record or variadic support, so test_point_* and
# test_varargs are not provided.  It has no equivalent of object(Class) and
# no write-back through pointers, so of the handle cases only the opaque
# baselines 28, 31 and 33 are provided.

my $lib = find_lib lib => 'foo', libpath => 'foo';

die "no such library $lib" unless -e $lib;

my $test1 = FFI::Raw->new(
  $lib, 'test1',
  FFI::Raw::int,
  FFI::Raw::int,
);

my $test2 = FFI::Raw->new(
  $lib, 'test2',
  FFI::Raw::str,
  FFI::Raw::str,
);

my $test3 = FFI::Raw->new(
  $lib, 'test3',
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
  FFI::Raw::int,
);

sub test1 { $test1->call(@_) }
sub test2 { $test2->call(@_) }
sub test3 { $test3->call(@_) }

{
  my %signatures = (
    # name             => [ return, args... ]
    test_zero        => [ FFI::Raw::int ],
    test_void        => [ FFI::Raw::void ],
    test_void_count  => [ FFI::Raw::int ],
    test_sint8       => [ FFI::Raw::char,   FFI::Raw::char   ],
    test_uint8       => [ FFI::Raw::uchar,  FFI::Raw::uchar  ],
    test_sint16      => [ FFI::Raw::short,  FFI::Raw::short  ],
    test_uint16      => [ FFI::Raw::ushort, FFI::Raw::ushort ],
    test_sint32      => [ FFI::Raw::int,    FFI::Raw::int    ],
    test_uint32      => [ FFI::Raw::uint,   FFI::Raw::uint   ],
    test_sint64      => [ FFI::Raw::int64,  FFI::Raw::int64  ],
    test_uint64      => [ FFI::Raw::uint64, FFI::Raw::uint64 ],
    test_float       => [ FFI::Raw::float,  FFI::Raw::float  ],
    test_double      => [ FFI::Raw::double, FFI::Raw::double ],
    test_double_pair => [ FFI::Raw::double, FFI::Raw::double, FFI::Raw::double ],
    test_mixed       => [ FFI::Raw::double, FFI::Raw::char, FFI::Raw::ushort, FFI::Raw::int,
                          FFI::Raw::int64, FFI::Raw::float, FFI::Raw::double ],
    test_int6        => [ FFI::Raw::int, (FFI::Raw::int) x 6 ],
    test_opaque_new  => [ FFI::Raw::ptr ],
    test_opaque      => [ FFI::Raw::ptr, FFI::Raw::ptr ],
    test_callback    => [ FFI::Raw::int, FFI::Raw::ptr, FFI::Raw::int ],
    test_handle_value_opaque => [ FFI::Raw::int, FFI::Raw::ptr ],
    test_handle_first_opaque => [ FFI::Raw::ptr ],
    test_handle_peer_opaque  => [ FFI::Raw::ptr, FFI::Raw::ptr ],
  );

  # Perl name => native function, where they differ
  my %native = map { ("test_handle_${_}_opaque" => "test_handle_$_") } qw( value first peer );

  foreach my $name (sort keys %signatures)
  {
    my $function = FFI::Raw->new($lib, $native{$name} // $name, @{ $signatures{$name} });
    no strict 'refs';
    *{$name} = sub { $function->call(@_) };
  }
}

# Helpers used by FFI::Performance::Cases outside the timed code.  Callbacks
# are FFI::Raw::Callback objects; opaque pointers are integers.
sub make_callback  { FFI::Raw::Callback->new($_[0], FFI::Raw::int, FFI::Raw::int) }
sub opaque_address { $_[0] }

1;
