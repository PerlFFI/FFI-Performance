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

__END__

=encoding utf8

=head1 NAME

FFI::Performance::Raw - benchmark implementation using FFI::Raw

=head1 SYNOPSIS

 perl -Mblib -MFFI::Performance::Raw -E 'say test1(22)'

=head1 DESCRIPTION

This module binds the benchmark functions in F<foo/libfoo> with
L<FFI::Raw>, for the cases in L<FFI::Performance::Cases> that FFI::Raw can
express.  FFI::Raw has no records, variadic functions, write-back through
pointers or equivalent of C<object(Class)>, so the cases that need them are
reported as unsupported.

=head1 CALLBACKS AND EXCEPTIONS

The callback case (27) uses FFI::Raw's ordinary callback implementation,
L<FFI::Raw::Callback>, which handles a Perl exception differently from
L<FFI::Platypus>.  In the callback benchmark FFI::Raw reports substantially
higher throughput than Platypus, and this difference has to be kept in mind
when reading that result.

=head2 FFI::Raw does not contain exceptions

FFI::Raw calls the Perl code of a callback without C<G_EVAL>.  In FFI::Raw
0.32, the version benchmarked when this was written, the libffi closure
handler C<_ffi_raw_cb_wrap> in F<Raw.xs> calls

 retc = call_sv(self -> coderef, G_SCALAR);

so a callback that dies is not caught at the callback boundary.  The
exception unwinds (with C<longjmp>) straight through the native frames
between the callback and the Perl code that called the native function.
Those frames never return: their ordinary cleanup is skipped, so memory
they allocated can leak, locks they hold can stay held, and the native
library's state can be left inconsistent.  A Perl C<eval> around the
original FFI call catches the exception, but only after the unwind, so it
does not prevent any of this.

With the fixture, C<test_callback> returns C<cb(x) + 1>.  When the callback
dies, under FFI::Raw C<test_callback> never adds the 1 and never returns;
the exception arrives at the C<eval> around the call instead.

=head2 FFI::Platypus does

FFI::Platypus calls the Perl code of a closure with C<G_EVAL>.  In
FFI::Platypus 2.12, the minimum version this suite requires and the
version benchmarked when this was written, C<ffi_pl_closure_call> in
F<xs/closure.c> calls

 count = call_sv(closure->coderef, flags | G_EVAL);

then turns an exception into a warning and returns a value to the native
caller as usual.  The native frames return normally.  With the fixture,
when the callback dies Platypus warns and C<test_callback> returns 1.

=head2 What the callback result compares

Platypus pays for this containment on every callback, even when the
callback succeeds: C<G_EVAL> sets up an exception frame and C<ERRSV> is
checked after each call.  The callback results therefore compare
implementations with different exception-handling semantics, and the
performance difference cannot be attributed entirely to callback dispatch
or argument and return marshalling.

The benchmark does not isolate the cost of C<G_EVAL>: there is no case that
runs the same implementation with and without it.  How much of the gap it
accounts for is unknown, so it must not be presented as the sole
explanation for the gap; other differences between the two callback paths
may also contribute.  The benchmark report lists the FFI::Raw and
FFI::Platypus versions it ran, to check this description against.

The benchmark uses each library's normal behavior: FFI::Raw's callbacks are
not changed to contain exceptions, and Platypus's exception containment is
not weakened.

=head1 SEE ALSO

L<FFI::Performance::Cases>, L<FFI::Raw::Callback>,
L<FFI::Platypus::Closure>

=cut
