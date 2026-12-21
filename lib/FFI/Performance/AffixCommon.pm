package FFI::Performance::AffixCommon;

use strict;
use warnings;
use B ();
use Cwd qw( abs_path );
use File::Spec;
use FFI::CheckLib qw( find_lib );

# Shared loader for FFI::Performance::Affix and FFI::Performance::AffixNoFast.
#
# Each variant is installed under _affix/<variant> by "./Build affix".  Both
# provide the package Affix, so only one variant can be loaded per process;
# bin/ffi-performance-benchmark runs every implementation in its own process.

our $VARIANT;     # which variant is loaded in this process
our %DISPATCH;    # test name => 'fast' | 'generic'

sub load
{
  my($class, $variant) = @_;

  die "Affix variant $VARIANT is already loaded in this process, cannot also load $variant"
    if defined $VARIANT && $VARIANT ne $variant;
  return if defined $VARIANT;

  my $dir = abs_path("_affix/$variant/lib/perl5");
  die "Affix variant $variant is not built (run ./Build affix)"
    unless defined $dir && -d $dir;

  require lib;
  lib->import($dir);
  require Affix;

  die "loaded Affix from $INC{'Affix.pm'}, expected it under $dir"
    unless $class->path_within($INC{'Affix.pm'}, $dir);

  # and exactly one Affix XS library, this variant's: the two variants
  # must never share a process
  my @xs = $class->xs_libraries;
  die "expected one Affix XS library under $dir, loaded: @{[ @xs ? join(', ', @xs) : 'none' ]}"
    unless @xs == 1 && $class->path_within($xs[0], $dir);

  $VARIANT = $variant;
}

# True if $path is $dir or inside it.  Both are made canonical absolute
# paths (symbolic links resolved, . and .. removed, the platform's
# separators), then compared a whole directory name at a time, so a sibling
# whose name merely starts with $dir's last name (perl5-other for perl5) is
# outside it.  Names are compared case-insensitively where the platform's
# file names are (File::Spec->case_tolerant).  A path that cannot be
# resolved is not within anything.
sub path_within
{
  my($class, $path, $dir) = @_;
  my @path = _path_components($path) or return 0;
  my @dir  = _path_components($dir)  or return 0;
  return 0 if @path < @dir;
  my $fold = File::Spec->case_tolerant ? sub { lc $_[0] } : sub { $_[0] };
  foreach my $i (0 .. $#dir)
  {
    return 0 unless $fold->($path[$i]) eq $fold->($dir[$i]);
  }
  1;
}

# the volume and directory names of a path's canonical absolute form
sub _path_components
{
  my($path) = @_;
  return () unless defined $path && length $path;
  my $abs = abs_path($path);
  return () unless defined $abs;
  my($volume, $dirs, $file) = File::Spec->splitpath(File::Spec->canonpath($abs));
  ($volume, grep { length } File::Spec->splitdir($dirs), $file);
}

sub bind
{
  my($class, $pkg) = @_;

  my $lib = find_lib lib => 'foo', libpath => 'foo';
  die "no such library $lib" unless defined $lib && -e $lib;

  my $Int     = Affix::Int();
  my $String  = Affix::String();
  my $IntPtr  = Affix::Pointer([$Int]);
  my $Double  = Affix::Double();
  my $Opaque  = Affix::Pointer([Affix::Void()]);
  my $Point   = Affix::Struct([ x => Affix::SInt32(), y => Affix::SInt32() ]);

  my %sig = (
    test1            => [ [ $Int ]                   => $Int    ],
    test2            => [ [ $String ]                => $String ],
    test3            => [ [ ($Int) x 10 ]            => $Int    ],
    test4            => [ [ $IntPtr, $IntPtr ]       => $Int    ],
    test5            => [ [ $Int, $IntPtr ]          => $Int    ],
    test_zero        => [ []                         => $Int    ],
    test_void        => [ []                         => Affix::Void()   ],
    test_void_count  => [ []                         => $Int    ],
    test_sint8       => [ [ Affix::SInt8() ]         => Affix::SInt8()  ],
    test_uint8       => [ [ Affix::UInt8() ]         => Affix::UInt8()  ],
    test_sint16      => [ [ Affix::SInt16() ]        => Affix::SInt16() ],
    test_uint16      => [ [ Affix::UInt16() ]        => Affix::UInt16() ],
    test_sint32      => [ [ Affix::SInt32() ]        => Affix::SInt32() ],
    test_uint32      => [ [ Affix::UInt32() ]        => Affix::UInt32() ],
    test_sint64      => [ [ Affix::SInt64() ]        => Affix::SInt64() ],
    test_uint64      => [ [ Affix::UInt64() ]        => Affix::UInt64() ],
    test_float       => [ [ Affix::Float() ]         => Affix::Float()  ],
    test_double      => [ [ $Double ]                => $Double ],
    test_double_pair => [ [ $Double, $Double ]       => $Double ],
    test_mixed       => [ [ Affix::SInt8(), Affix::UInt16(), Affix::SInt32(), Affix::SInt64(),
                            Affix::Float(), $Double ] => $Double ],
    test_int6        => [ [ ($Int) x 6 ]             => $Int    ],
    test_opaque_new  => [ []                         => $Opaque ],
    test_opaque      => [ [ $Opaque ]                => $Opaque ],
    test_point_ptr   => [ [ Affix::Pointer([$Point]) ] => Affix::SInt32() ],
    test_point_val   => [ [ $Point ]                 => Affix::SInt32() ],
    test_point_ret   => [ [ Affix::SInt32(), Affix::SInt32() ] => $Point ],
    # variadic: one fixed int, then sint64 values.  Affix v1.4.4 does not
    # use the declared VarArgs type: it rebuilds the variadic part of the
    # signature on every call from the arguments, and passes a plain
    # integer as sint32.  make_varargs coerces the values to SInt64.
    test_varargs     => [ [ $Int, Affix::VarArgs([Affix::SInt64()]) ] => Affix::SInt64() ],
    test_callback    => [ [ Affix::Callback([ [$Int] => $Int ]), $Int ] => $Int ],
    # opaque baselines of the handle cases (28, 31, 33 and 35); see below
    test_handle_value_opaque => [ [ $Opaque ]        => Affix::SInt32() ],
    test_handle_first_opaque => [ []                 => $Opaque ],
    test_handle_peer_opaque  => [ [ $Opaque ]        => $Opaque ],
    test_handle_mixed_opaque => [ [ $Opaque, $String, Affix::SInt32(), Affix::Pointer([Affix::SInt32()]) ] => Affix::SInt32() ],
  );

  # arrays (cases 37-55): Affix passes an array reference to a Pointer[]
  # argument as a native array of its elements, of the array's length, and
  # copies the elements back after the call.  It has no separate variable
  # length array type, so test_array_sint32 (sint32[]) and
  # test_array_sint32_ptr (sint32*) are the same binding.
  my $Size = Affix::Size_t();
  my $U32  = Affix::UInt32();
  my $array = sub { [ [ Affix::Pointer([ $_[0] ]), $Size ] => $U32 ] };
  %sig = (%sig,
    test_array_sint32      => $array->(Affix::SInt32()),
    test_array_sint32_ptr  => $array->(Affix::SInt32()),
    test_array_uint32      => $array->(Affix::UInt32()),
    test_array_uint8       => $array->(Affix::UInt8()),
    test_array_sint64      => $array->(Affix::SInt64()),
    test_array_double      => $array->($Double),
    test_array_string      => $array->($String),
    test_array_flip_sint32 => $array->(Affix::SInt32()),
    test_array_mixed       => [ [ Affix::SInt32(), Affix::Array([ $Double, 2 ]), $String, Affix::Array([ Affix::SInt32(), 4 ]),
                                  $Opaque, Affix::Pointer([ Affix::UInt8() ]), $Size ] => $U32 ],
  );

  # Perl name => native function, where they differ
  my %native = map { ("test_handle_${_}_opaque" => "test_handle_$_") } qw( value first peer mixed );
  $native{test_array_sint32_ptr} = 'test_array_sint32';

  require FFI::Platypus;
  my $ffi = FFI::Platypus->new( api => 2, lib => [$lib] );

  foreach my $name (sort keys %sig)
  {
    my $native = $native{$name} // $name;
    Affix::affix($lib, [ $native => "${pkg}::$name" ], @{ $sig{$name} });

    # A specialized XSUB stores the native function address in CvXSUBANY;
    # the generic dispatch path stores its Affix struct there instead.
    my $any = B::svref_2object(\&{"${pkg}::$name"})->XSUBANY;
    $DISPATCH{$name} = $any == $ffi->find_symbol($native) ? 'fast' : 'generic';
  }
}

sub dispatch { %DISPATCH }

# The Affix XS libraries loaded in this process.
sub xs_libraries
{
  grep { my $f = $_; $f =~ s{\\}{/}g; $f =~ m{/auto/Affix/Affix\.[^/]+$} } @DynaLoader::dl_shared_objects;
}

our @FUNCTIONS = qw(
  test1 test2 test3 test4 test5
  test_zero test_void test_void_count
  test_sint8 test_uint8 test_sint16 test_uint16
  test_sint32 test_uint32 test_sint64 test_uint64
  test_float test_double test_double_pair test_mixed test_int6
  test_opaque_new test_opaque
  test_point_ptr test_point_val test_point_ret
  test_varargs test_callback
  test_handle_value_opaque test_handle_first_opaque test_handle_peer_opaque test_handle_mixed_opaque
  test_array_sint32 test_array_sint32_ptr test_array_uint32 test_array_uint8
  test_array_sint64 test_array_double test_array_string test_array_flip_sint32
  test_array_mixed
);

# Affix v1.4.4 has no equivalent of object(Class): a pointer it returns is
# its own magical pointer reference (a reference to a scalar with ext
# magic), which it cannot bless into a user's class.  So only the opaque
# baselines of the handle cases are bound, and the object cases (29, 30, 32,
# 34 and 36) are reported as unsupported.  Note that the Affix baselines
# already create that magical reference for each returned pointer, where
# Platypus and XS return a plain integer.

our @HELPERS = qw( make_point point_xy make_callback opaque_address make_varargs );

# Helpers used by FFI::Performance::Cases outside the timed code.
#
# Records are hash references.  Opaque pointers are Affix pointer objects.
#
# Callbacks are plain code references.  On the first call Affix creates a
# reverse trampoline and caches it in a registry keyed by the code
# reference's address; the correctness check makes that first call before
# timing starts, so the timed calls measure steady-state callback
# invocation plus the per-call registry lookup, not trampoline creation.
#
# Variadic values are coerced to SInt64 (see test_varargs above).  The
# coercion is attached to copies of the values once, here, so the timed
# call does not include it; Affix still reads the coercion and rebuilds the
# variadic signature on every call, which the timed call does include.
sub make_point     { +{ x => $_[0], y => $_[1] } }
sub point_xy       { @{ $_[0] }{qw( x y )} }
sub make_callback  { $_[0] }
sub opaque_address { Affix::address($_[0]) }
sub make_varargs   { my @values = @_; Affix::coerce(Affix::SInt64(), $_) for @values; \@values }

sub install_helpers
{
  my($class, $pkg) = @_;
  no strict 'refs';
  *{"${pkg}::$_"} = \&{$_} for @HELPERS;
}

1;
