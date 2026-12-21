package FFI::Performance::Cases;

use strict;
use warnings;

# The benchmark cases, shared by bin/ffi-performance-benchmark and t/cases.t.
#
# name:   heading; starts with a two-digit number that orders the cases
# needs:  functions the implementation must provide, including helpers
# setup:  code run once, outside the timed code; its lexicals are visible to
#         code and check
# code:   timed code
# check:  code returning undef if the result is right, an error string if it
#         is wrong, or { unsupported => $reason } if the implementation
#         lacks the semantics the case needs.  A check that dies is a failure.
# capability: name of the package variable (e.g. $FFI::Performance::XS::WRITEBACK)
#         by which an implementation declares that it has those semantics.
#         For an implementation that declares it, an unsupported result or a
#         missing function is a failure (a regression), not an unsupported case.
#
# setup, code and check are compiled in the implementation's package, so
# they call its exported functions.  Records, callbacks and opaque pointers
# are represented however each implementation naturally represents them, so
# implementations that support those cases export helpers used in setup and
# check only, never in the timed code:
#
#   make_point($x, $y)     a record in the implementation's representation
#   point_xy($point)       ($x, $y) of such a record
#   make_callback($code)   a callback in the implementation's representation
#   opaque_address($ptr)   the address of an opaque pointer, as an integer
#   make_varargs(@values)  an array reference of the values to pass as int64_t
#                          variadic arguments, prepared however the
#                          implementation needs (Affix must coerce them, see
#                          FFI::Performance::AffixCommon).  An array
#                          reference, so the prepared scalars themselves are
#                          passed, not copies.
#
# Integer results are compared as exact decimal strings, not with ==, which
# would accept a 64-bit integer rounded to a double.

# scalar identity cases: [ number, label, function, argument, kind ]
# The 64-bit values cannot be represented exactly as doubles.
my @identity = (
  [ '09', 'signed 8-bit integer',    test_sint8  => '-100',                 'int'   ],
  [ '10', 'unsigned 8-bit integer',  test_uint8  => '200',                  'int'   ],
  [ '11', 'signed 16-bit integer',   test_sint16 => '-30000',               'int'   ],
  [ '12', 'unsigned 16-bit integer', test_uint16 => '60000',                'int'   ],
  [ '13', 'signed 32-bit integer',   test_sint32 => '-2000000000',          'int'   ],
  [ '14', 'unsigned 32-bit integer', test_uint32 => '4000000000',           'int'   ],
  [ '15', 'signed 64-bit integer',   test_sint64 => '-9223372036854775807', 'int'   ],
  [ '16', 'unsigned 64-bit integer', test_uint64 => '18446744073709551615', 'int'   ],
  [ '17', 'float',                   test_float  => '1.5',                  'float' ],
  [ '18', 'double',                  test_double => '1.5',                  'float' ],
);

# Native handle cases (28-36): the object(Class) type of FFI::Platypus, and
# raw opaque baselines that call the same native functions.  The fixture
# (test_handle_* in foo/foo.c) has two long-lived handles, A (value 11) and
# B (value 22), that point at each other; nothing allocates or frees.
#
# Implementations bind each native function twice, in their handle class
# (e.g. FFI::Performance::XS::Handle):
#
#   value  value_opaque    int32_t test_handle_value(handle)
#   first  first_opaque    handle  test_handle_first(void)     returns A
#   peer   peer_opaque     handle  test_handle_peer(handle)    A <-> B
#   mixed  mixed_opaque    int32_t test_handle_mixed(handle, string, int32_t, int32_t *out)
#
# The object functions take and return objects blessed into the handle
# class; the _opaque ones take and return the implementation's opaque
# pointer.  Both are exported as test_handle_<name>, the same functions, not
# wrappers, so case 29 (a direct call) and case 30 (a method call) run the
# same code and differ only by Perl method dispatch.
#
# Handles are borrowed, not owned: the handle class has no DESTROY.  The
# return cases free each returned object when the next iteration replaces
# $result, so the timing includes Perl's normal destruction of the object,
# but no native free.
#
# Implementations that support these cases export one more helper, used in
# setup and check only:
#
#   handle_address($obj)   the address of a handle object, or undef unless
#                          $obj is blessed into the handle class

# Check code that the timed binding refuses anything but a handle object:
# both an unblessed address and an object of another class must make
# $call die.  In $call, ARG stands for the handle argument; $name is the
# function named in the error.
sub refuses_non_objects
{
  my($name, $call) = @_;
  $call =~ s/\bARG\b/\$arg/;
  qq{
    foreach my \$bad ([ 'the unblessed address' => handle_address(\$handle) ],
                      [ 'an object of another class' => bless(\\(my \$x = handle_address(\$handle)), 'FFI::Performance::NotAHandle') ])
    {
      my(\$what, \$arg) = \@\$bad;
      my \$r = eval { $call };
      return "$name accepted \$what of a handle (returned \@{[ defined \$r ? \$r : 'undef' ]}); object(Class) must refuse it"
        unless \$@;
    }
  };
}

my @handle_cases = (
  {
    name  => '28 opaque handle argument (baseline for 29)',
    needs => [qw( test_handle_first_opaque test_handle_value_opaque )],
    setup => 'my $ptr = test_handle_first_opaque();',
    code  => 'my $result = test_handle_value_opaque($ptr);',
    check => 'my $r = test_handle_value_opaque($ptr); $r == 11 ? undef : "test_handle_value_opaque(A) returned $r (expected 11)"',
  },
  {
    name  => '29 object handle argument',
    needs => [qw( test_handle_first test_handle_value handle_address )],
    setup => 'my $handle = test_handle_first();',
    code  => 'my $result = test_handle_value($handle);',
    check => qq{
      return "test_handle_first did not return a handle object" unless defined handle_address(\$handle);
      my \$r = test_handle_value(\$handle);
      return "test_handle_value(A) returned \$r (expected 11)" unless \$r == 11;
      @{[ refuses_non_objects(test_handle_value => 'test_handle_value(ARG)') ]}
      undef;
    },
  },
  {
    # the same function as case 29, called as a method: compare the two for
    # the cost of Perl method dispatch
    name  => '30 object handle argument, method call',
    needs => [qw( test_handle_first test_handle_value handle_address )],
    setup => 'my $handle = test_handle_first();',
    code  => 'my $result = $handle->value;',
    check => qq{
      my \$method = \$handle->can('value')
        or return { unsupported => 'the handle class has no value method' };
      return "the value method is not the same function as test_handle_value"
        unless \$method == \\&test_handle_value;
      my \$r = \$handle->value;
      return "A->value returned \$r (expected 11)" unless \$r == 11;
      @{[ refuses_non_objects(test_handle_value => 'test_handle_value(ARG)') ]}
      undef;
    },
  },
  {
    name  => '31 opaque handle return (baseline for 32)',
    needs => [qw( test_handle_first_opaque test_handle_value_opaque opaque_address )],
    code  => 'my $result = test_handle_first_opaque();',
    check => q{
      my $r = test_handle_first_opaque();
      my $address = opaque_address($r);
      return "test_handle_first_opaque returned a null pointer" unless $address;
      my $value = test_handle_value_opaque($r);
      $value == 11 ? undef : "test_handle_first_opaque returned a handle with value $value (expected 11)";
    },
  },
  {
    # two objects are kept and checked, so an object reused between calls is
    # caught
    name  => '32 object handle return',
    needs => [qw( test_handle_first test_handle_value test_handle_first_opaque opaque_address handle_address )],
    code  => 'my $result = test_handle_first();',
    check => q{
      my $first  = test_handle_first();
      my $second = test_handle_first();
      my $want   = opaque_address(test_handle_first_opaque());
      foreach my $r ($first, $second)
      {
        my $got = handle_address($r);
        return "test_handle_first returned @{[ defined $r ? $r : 'undef' ]}, not a handle object" unless defined $got;
        return "test_handle_first returned a handle object with address $got (expected $want)" unless $got == $want;
      }
      return "test_handle_first returned the same object twice" if $first == $second;
      my $value = test_handle_value($first);
      $value == 11 ? undef : "test_handle_first returned a handle with value $value (expected 11)";
    },
  },
  {
    name  => '33 opaque handle round trip (baseline for 34)',
    needs => [qw( test_handle_first_opaque test_handle_peer_opaque test_handle_value_opaque opaque_address )],
    setup => 'my $ptr = test_handle_first_opaque();',
    code  => 'my $result = test_handle_peer_opaque($ptr);',
    check => q{
      my $r = test_handle_peer_opaque($ptr);
      my($from, $to) = (opaque_address($ptr), opaque_address($r));
      return "test_handle_peer_opaque(A) returned address $to (expected another handle than $from)" if !$to || $from == $to;
      my $value = test_handle_value_opaque($r);
      $value == 22 ? undef : "test_handle_peer_opaque(A) returned a handle with value $value (expected 22)";
    },
  },
  {
    # two results are kept and checked after a call in the other direction,
    # so an object that is cached or reused between calls is caught
    name  => '34 object handle round trip',
    needs => [qw( test_handle_first test_handle_peer test_handle_value
                  test_handle_first_opaque test_handle_peer_opaque opaque_address handle_address )],
    setup => 'my $handle = test_handle_first();',
    code  => 'my $result = test_handle_peer($handle);',
    check => qq{
      my \$a_address = opaque_address(test_handle_first_opaque());
      my \$b_address = opaque_address(test_handle_peer_opaque(test_handle_first_opaque()));
      my \$first  = test_handle_peer(\$handle);
      my \$second = test_handle_peer(\$handle);
      foreach my \$r (\$first, \$second)
      {
        my \$got = handle_address(\$r);
        return "test_handle_peer(A) returned \@{[ defined \$r ? \$r : 'undef' ]}, not a handle object" unless defined \$got;
        return "test_handle_peer(A) returned address \$got (expected \$b_address)" unless \$got == \$b_address;
      }
      return "test_handle_peer(A) returned the same object twice" if \$first == \$second;
      my \$value = test_handle_value(\$first);
      return "test_handle_peer(A) returned a handle with value \$value (expected 22)" unless \$value == 22;
      my \$back = test_handle_peer(\$first);
      my \$back_address = handle_address(\$back);
      return "test_handle_peer(B) did not return A" unless defined \$back_address && \$back_address == \$a_address;
      return "test_handle_peer(B) returned one of the objects test_handle_peer(A) returned" if \$back == \$first || \$back == \$second;
      foreach my \$r (\$first, \$second)
      {
        my \$got = handle_address(\$r);
        my \$now = defined \$got ? "address \$got" : "\$r";
        return "an object test_handle_peer(A) returned changed to \$now after later calls (expected \$b_address)"
          unless defined \$got && \$got == \$b_address;
      }
      @{[ refuses_non_objects(test_handle_peer => 'test_handle_peer(ARG)') ]}
      undef;
    },
  },
  {
    # a handle with a string, an integer and an output pointer, so changes to
    # general marshalling are measured, not only trivial signatures; $out is
    # reset every iteration, as in case 06
    name  => '35 opaque handle in a mixed signature (baseline for 36)',
    needs => [qw( test_handle_first_opaque test_handle_mixed_opaque )],
    setup => 'my $ptr = test_handle_first_opaque();',
    code  => 'my $out = 0; my $result = test_handle_mixed_opaque($ptr, "hello", 7, \$out);',
    check => q{
      my $out = 0;
      my $r = test_handle_mixed_opaque($ptr, "hello", 7, \$out);
      return undef if $r == 5 && $out == 1107;
      "test_handle_mixed_opaque(A, 'hello', 7) returned $r and wrote $out (expected 5 and 1107)";
    },
  },
  {
    name  => '36 object handle in a mixed signature',
    needs => [qw( test_handle_first test_handle_mixed test_handle_value handle_address )],
    setup => 'my $handle = test_handle_first();',
    code  => 'my $out = 0; my $result = test_handle_mixed($handle, "hello", 7, \$out);',
    check => qq{
      my \$out = 0;
      my \$r = test_handle_mixed(\$handle, "hello", 7, \\\$out);
      return "test_handle_mixed(A, 'hello', 7) returned \$r and wrote \$out (expected 5 and 1107)"
        unless \$r == 5 && \$out == 1107;
      @{[ refuses_non_objects(test_handle_mixed => 'test_handle_mixed(ARG, "hello", 7, \\(my $o = 0))') ]}
      undef;
    },
  },
);

# Pairs of cases whose difference the benchmark reports per call:
# [ case, baseline, what the difference measures ]
# Array marshalling cases (37-55): the array microbenchmarks of
# FFI-Platypus#447.  The native functions (test_array_* in foo/array.c)
# return an order-sensitive checksum of their input, which array_checksum
# computes in Perl; the input data comes from array_data.  Both are
# deterministic, so every implementation gets the same input.
#
# Implementations that support these cases export (the size is a size_t):
#
#   test_array_sint32($aref, $n)      sint32[] (variable length)
#   test_array_sint32_ptr($aref, $n)  the same native function, sint32*
#   test_array_uint32, test_array_uint8, test_array_sint64,
#   test_array_double, test_array_string   (string[])
#   test_array_flip_sint32($aref, $n) sint32[], written back: each element
#                                     becomes its bitwise complement
#   test_array_mixed($i, $pair, $str, $quad, $ptr, $bytes, $n)
#     (sint32, double[2], string, sint32[4], opaque, uint8[], size_t)
#
# The arrays are made once, in setup.  An implementation may copy the
# elements back after the call (FFI::Platypus does, for every array
# argument), so the checks also require the array to be unchanged.  Copying
# back turns integer elements of a double[] into doubles, so the integer
# case (50) and its baseline (49) copy the array in the timed code, the
# same way, every call.  The write-back cases flip the elements, so calls
# alternate between the input and its complement and never accumulate.

# the checksum of foo/array.c, in exact arithmetic
my $two32 = 4294967296;
sub _mix { ($_[0] * 31 + ($_[1] % $two32)) % $two32 }
sub _mix_sint64
{
  my($h, $x) = @_;
  require POSIX;
  my $low  = $x % $two32;
  my $high = POSIX::floor($x / $two32) % $two32;
  _mix($h, $low ^ $high);
}
sub _mix_string
{
  my($h, $s) = @_;
  return _mix($h, 0xffffffff) unless defined $s;
  $h = _mix($h, $_) for unpack 'C*', $s;
  _mix($h, 0x100);
}

# array_checksum($kind, @values): what test_array_$kind returns for @values
sub array_checksum
{
  my($kind, @values) = @_;
  my $h = 0;
  foreach my $v (@values)
  {
    $h = $kind eq 'sint64' ? _mix_sint64($h, $v)
       : $kind eq 'double' ? _mix_sint64($h, int($v * 2))
       : $kind eq 'string' ? _mix_string($h, $v)
       :                     _mix($h, $v);
  }
  $h;
}

# array_data($kind, $n): an array reference of $n deterministic elements,
# covering each type's range (negative values, values above 2**31 for
# uint32, above 2**32 for sint64, ...).  double are multiples of 0.5;
# integral are integers stored as IVs and integral_nv the same integers
# stored as NVs (for a double[]).
sub array_data
{
  my($kind, $n) = @_;
  my @data = map {
    my $i = $_;
      $kind eq 'sint32'     ? (($i * 2654435761 + 12345) % $two32) - 2147483648
    : $kind eq 'uint32'     ? ($i * 2654435761 + 7) % $two32
    : $kind eq 'uint8'      ? ($i * 151 + 17) % 256
    : $kind eq 'sint64'     ? ($i % 2 ? -1 : 1) * (2199023255552 + ($i * 1000003 + 1) * 4099)
    : $kind eq 'double'     ? ($i - $n / 2) * 1.5 + 0.5
    : $kind eq 'integral'   ? $i * 7 - $n
    : $kind eq 'integral_nv'? unpack('d', pack('d', $i * 7 - $n))
    : $kind eq 'string'     ? "item-$i-" . ('x' x ($i % 5))
    : die "unknown array kind $kind";
  } 0 .. $n - 1;
  \@data;
}

# array_representation($aref): IV if every element is a plain integer
# (IOK only), NV if every element is a plain double (NOK only), mixed
# otherwise.  This reads the flags without converting the elements, which
# would cache the other representation.
sub array_representation
{
  require B;
  my($aref) = @_;
  my %seen;
  foreach my $flags (map { B::svref_2object(\$_)->FLAGS } @$aref)
  {
    my $iv = $flags & B::SVp_IOK();
    my $nv = $flags & B::SVp_NOK();
    my $pv = $flags & B::SVp_POK();
    $seen{ $iv && !$nv && !$pv ? 'IV' : $nv && !$iv && !$pv ? 'NV' : 'mixed' }++;
  }
  my @kinds = sort keys %seen;
  @kinds == 1 ? $kinds[0] : 'mixed';
}

# array_values_differ($got, $want): a description of the first difference
# in length or numeric value between two arrays, or undef if they are
# equal.  A different representation of the same value (3 and 3.0) is not
# a difference.
sub array_values_differ
{
  my($got, $want) = @_;
  return "has @{[ scalar @$got ]} elements (expected @{[ scalar @$want ]})" unless @$got == @$want;
  foreach my $i (0 .. $#$want)
  {
    my($g, $w) = ($got->[$i], $want->[$i]);
    return "element $i is @{[ $g // 'undef' ]} (expected $w)" unless defined $g && $g == $w;
  }
  undef;
}

# the complement of each sint32 element, as test_array_flip_sint32 writes
sub array_flipped { [ map { -$_ - 1 } @{ $_[0] } ] }

# check code: the result, and the array left as it was
sub _array_read_check
{
  my($call, $kind, $label) = @_;
  qq{
    my \@before = \@\$data;
    my \$r = $call;
    my \$want = FFI::Performance::Cases::array_checksum('$kind', \@before);
    return "$label returned \$r (expected \$want)" unless defined \$r && \$r == \$want;
    return "$label changed the array" unless "\@\$data" eq "\@before";
    undef;
  };
}

my @array_read = (
  # number, label, function, data kind, n
  [ 37, 'sint32[]', 'test_array_sint32', 'sint32',   8 ],
  [ 38, 'sint32[]', 'test_array_sint32', 'sint32',  64 ],
  [ 39, 'sint32[]', 'test_array_sint32', 'sint32', 256 ],
  [ 40, 'sint32[]', 'test_array_sint32', 'sint32', 1024 ],
  [ 41, 'sint32*',  'test_array_sint32_ptr', 'sint32', 64 ],
  [ 42, 'uint32[]', 'test_array_uint32', 'uint32',  64 ],
  [ 43, 'uint32[]', 'test_array_uint32', 'uint32', 256 ],
  [ 44, 'uint8[]',  'test_array_uint8',  'uint8',  256 ],
  [ 45, 'uint8[]',  'test_array_uint8',  'uint8', 1024 ],
  [ 46, 'sint64[]', 'test_array_sint64', 'sint64', 256 ],
  [ 47, 'double[]', 'test_array_double', 'double',  64 ],
  [ 48, 'double[]', 'test_array_double', 'double', 256 ],
);

my @array_cases = (
  (map {
    my($num, $label, $f, $kind, $n) = @$_;
    {
      name  => "$num array $label, $n elements",
      needs => [$f],
      setup => "my \$data = FFI::Performance::Cases::array_data('$kind', $n);",
      code  => "my \$result = $f(\$data, $n);",
      check => _array_read_check("$f(\$data, $n)", $kind, "$f($kind x $n)"),
    };
  } @array_read),
  # The same integers, as doubles (NVs) in 49 and as integers (IVs) in 50,
  # so 50 - 49 is the cost of converting an integer element to a double.
  # The template's representation is checked before and after the calls;
  # the expected values are separate scalars, so the checks never convert
  # (and so warm) the template's elements.  Each call gets a fresh copy,
  # made the same way in both cases.
  (map {
    my($num, $label, $kind, $rep) = @$_;
    {
      name  => "$num array double[] of $label, 64 elements, copied every call",
      needs => ['test_array_double'],
      setup => qq{
        my \$template = FFI::Performance::Cases::array_data('$kind', 64);
        my \$values   = FFI::Performance::Cases::array_data('integral', 64);
        my \$want     = FFI::Performance::Cases::array_checksum('double', \@{ FFI::Performance::Cases::array_data('integral', 64) });
      },
      code  => 'my @data = @$template; my $result = test_array_double(\@data, 64);',
      check => qq{
        my \$rep = FFI::Performance::Cases::array_representation(\$template);
        return "the template elements are \$rep, not $rep" unless \$rep eq '$rep';
        my \@data = \@\$template;
        my \$r = test_array_double(\\\@data, 64);
        return "test_array_double($label x 64) returned \$r (expected \$want)" unless \$r == \$want;
        my \$differ = FFI::Performance::Cases::array_values_differ(\\\@data, \$values);
        return "test_array_double($label x 64) changed the array: \$differ" if defined \$differ;
        \$rep = FFI::Performance::Cases::array_representation(\$template);
        return "the template elements became \$rep, not $rep" unless \$rep eq '$rep';
        undef;
      },
    };
  } ([ 49, 'integral doubles (NV)', 'integral_nv', 'NV' ], [ 50, 'integers (IV)', 'integral', 'IV' ])),
  {
    name  => '51 array string[], 16 elements',
    needs => ['test_array_string'],
    setup => "my \$data = FFI::Performance::Cases::array_data('string', 16);",
    code  => 'my $result = test_array_string($data, 16);',
    check => _array_read_check('test_array_string($data, 16)', 'string', 'test_array_string(string x 16)'),
  },
  (map {
    my($num, $n) = @$_;
    {
      name  => "$num array sint32[] written back, $n elements",
      needs => ['test_array_flip_sint32'],
      setup => "my \$data = FFI::Performance::Cases::array_data('sint32', $n);",
      code  => "my \$result = test_array_flip_sint32(\$data, $n);",
      check => qq{
        my \@in   = \@\$data;
        my \@copy = \@in;
        my \$flipped = FFI::Performance::Cases::array_flipped(\\\@in);
        my \$r = test_array_flip_sint32(\\\@copy, $n);
        my \$want = FFI::Performance::Cases::array_checksum('sint32', \@in);
        return "test_array_flip_sint32(sint32 x $n) returned \$r (expected \$want)" unless \$r == \$want;
        return { unsupported => 'no array write-back: test_array_flip_sint32 left the array unchanged' }
          if "\@copy" eq "\@in";
        return "test_array_flip_sint32(sint32 x $n) did not write the complement of each element back"
          unless "\@copy" eq "\@\$flipped";
        \$r = test_array_flip_sint32(\\\@copy, $n);
        \$want = FFI::Performance::Cases::array_checksum('sint32', \@\$flipped);
        return "test_array_flip_sint32 on the complement returned \$r (expected \$want)" unless \$r == \$want;
        return "test_array_flip_sint32 on the complement did not restore the input" unless "\@copy" eq "\@in";
        undef;
      },
      capability => 'ARRAY_WRITEBACK',
    };
  } ([ 52, 8 ], [ 53, 64 ], [ 54, 256 ])),
  {
    # like the mixed case of FFI-Platypus#447.  The expected results are
    # computed in setup, from separate copies of the inputs, before any
    # call; the check requires the inputs unchanged after both calls.
    name  => '55 array mixed signature (sint32, double[2], string, sint32[4], opaque, uint8[], size_t)',
    needs => [qw( test_array_mixed test_opaque_new )],
    setup => q{
      my @input = ( [ 1.5, -2.5 ], [ 1, -2, 3, -4 ], FFI::Performance::Cases::array_data('uint8', 16) );
      my($pair, $quad, $bytes) = map { [ @$_ ] } @input;
      my $ptr = test_opaque_new();
      my %want = map {
        my $opaque = $_;
        my $h = FFI::Performance::Cases::array_checksum('sint32', -12345);
        $h = FFI::Performance::Cases::_mix_sint64($h, int($_ * 2)) for @{ $input[0] };
        $h = FFI::Performance::Cases::_mix_string($h, "hello mixed");
        $h = FFI::Performance::Cases::_mix($h, $_) for @{ $input[1] }, $opaque, @{ $input[2] }, 16;
        ($opaque => $h);
      } 1, 2;   # 1: the pointer test_opaque_new returns; 2: any other, here NULL
    },
    code  => 'my $result = test_array_mixed(-12345, $pair, "hello mixed", $quad, $ptr, $bytes, 16);',
    check => q{
      my %args = (pointer => $ptr, NULL => undef);
      foreach my $which (qw( pointer NULL ))
      {
        my $r = test_array_mixed(-12345, $pair, "hello mixed", $quad, $args{$which}, $bytes, 16);
        my $want = $want{ $which eq 'pointer' ? 1 : 2 };
        return "test_array_mixed with the $which returned $r (expected $want)" unless $r == $want;
        foreach my $i (0 .. 2)
        {
          my $differ = FFI::Performance::Cases::array_values_differ(($pair, $quad, $bytes)[$i], $input[$i]);
          return "test_array_mixed with the $which changed its @{[ (qw( double[2] sint32[4] uint8[] ))[$i] ]}: $differ" if defined $differ;
        }
      }
      undef;
    },
  },
);

# Series of the same array case at several sizes: the benchmark reports
# the CPU time per element (the slope between the smallest and largest
# size) and per call (the time left at no elements), which separates
# changes to element access and conversion from fixed per-call costs such
# as allocating the native buffer.  [ label, case numbers ]
our @ARRAY_SERIES = (
  [ 'sint32[]',             [ 37, 38, 39, 40 ] ],
  [ 'uint32[]',             [ 42, 43 ] ],
  [ 'uint8[]',              [ 44, 45 ] ],
  [ 'double[]',             [ 47, 48 ] ],
  [ 'sint32[] written back', [ 52, 53, 54 ] ],
);

our @DIFFERENCES = (
  [ '29', '28', 'object argument conversion' ],
  [ '30', '29', 'method dispatch' ],
  [ '32', '31', 'object return conversion and destruction' ],
  [ '34', '33', 'object round trip conversion' ],
  [ '36', '35', 'object conversion in a mixed signature' ],
  [ '41', '38', 'sint32* instead of sint32[] (64 elements)' ],
  [ '50', '49', 'integer (IV) instead of double (NV) elements of a double[] (64 elements)' ],
);

our @CASES = (
  {
    name  => '01 single integer argument and return',
    needs => ['test1'],
    code  => 'my $result = test1(22);',
    check => 'my $r = test1(22); $r == 22 ? undef : "test1(22) returned $r"',
  },
  {
    name  => '02 single string argument and return',
    needs => ['test2'],
    code  => 'my $result = test2("hello there" x 512);',
    check => 'my $r = test2("hello there" x 512); $r eq "hello there" x 512 ? undef : "test2 returned the wrong string"',
  },
  {
    # ten ints: on x86-64 System V the last four are passed on the stack
    name  => '03 many integer arguments',
    needs => ['test3'],
    code  => 'my $result = test3(1,2,3,4,5,6,7,8,9,10);',
    check => 'my $r = test3(1..10); $r == 55 ? undef : "test3(1..10) returned $r"',
  },
  {
    # historical case: read-only referents, so nothing is written back
    name  => '04 pointer to integer test',
    needs => ['test4'],
    code  => 'my $result = test4(\1,\2);',
    check => 'my $r = test4(\1,\2); $r == 5 ? undef : "test4 on read-only 1 and 2 returned $r"',
  },
  {
    name  => '05 array of integer test',
    needs => ['test5'],
    code  => 'my $result = test5(2, [1,2]);',
    check => 'my $r = test5(2, [1,2]); $r == 3 ? undef : "test5(2, [1,2]) returned $r"',
  },
  {
    # writable in/out pointers: inputs are reset to 3 and 4 every iteration
    name  => '06 writable pointer to integer test',
    needs => ['test4'],
    code  => 'my($x, $y) = (3, 4); my $result = test4(\$x, \$y);',
    check => q{
      my($x, $y) = (3, 4);
      my $r = test4(\$x, \$y);
      return undef if $r == 9 && $x == 4 && $y == 5;
      # right return and both scalars untouched: no write-back at all
      return { unsupported => 'no write-back: test4 on scalars 3 and 4 returned 9 and left them unchanged' }
        if $r == 9 && $x == 3 && $y == 4;
      "wrong result: test4 on scalars 3 and 4 returned $r, scalars became $x and $y (expected 9, 4 and 5)";
    },
    capability => 'WRITEBACK',
  },
  {
    name  => '07 no arguments, integer return',
    needs => ['test_zero'],
    code  => 'my $result = test_zero();',
    check => 'my $r = test_zero(); $r == 42 ? undef : "test_zero() returned $r"',
  },
  {
    # test_void_count reads the counter test_void increments; it is only
    # used in the check, never in the timed code
    name  => '08 no arguments, void return',
    needs => [qw( test_void test_void_count )],
    code  => 'test_void();',
    check => q{
      my $before = test_void_count();
      test_void();
      my $after = test_void_count();
      $after == $before + 1 ? undef : "test_void call count went from $before to $after (expected one more)";
    },
  },
  (map {
    my($num, $label, $f, $arg, $kind) = @$_;
    my $same = $kind eq 'int' ? "\"\$r\" eq '$arg'" : "\$r == $arg";
    {
      name  => "$num $label argument and return",
      needs => [$f],
      code  => "my \$result = $f($arg);",
      check => "my \$r = $f($arg); $same ? undef : \"$f($arg) returned \$r\"",
    };
  } @identity),
  {
    name  => '19 two double arguments',
    needs => ['test_double_pair'],
    code  => 'my $result = test_double_pair(1.25, 2.5);',
    check => 'my $r = test_double_pair(1.25, 2.5); $r == 3.75 ? undef : "test_double_pair(1.25, 2.5) returned $r"',
  },
  {
    # sint8, uint16, sint32, sint64, float, double: all exactly representable
    name  => '20 mixed scalar arguments',
    needs => ['test_mixed'],
    code  => 'my $result = test_mixed(-1, 60000, -2000000000, -9000000000, 1.5, 2.25);',
    check => 'my $r = test_mixed(-1, 60000, -2000000000, -9000000000, 1.5, 2.25);'
           . ' $r == -10999939997.25 ? undef : "test_mixed returned $r (expected -10999939997.25)"',
  },
  {
    # six ints: all passed in registers on x86-64 System V (compare case 03)
    name  => '21 six integer arguments',
    needs => ['test_int6'],
    code  => 'my $result = test_int6(1,2,3,4,5,6);',
    check => 'my $r = test_int6(1..6); $r == 21 ? undef : "test_int6(1..6) returned $r"',
  },
  {
    name  => '22 opaque pointer argument and return',
    needs => [qw( test_opaque_new test_opaque opaque_address )],
    setup => 'my $ptr = test_opaque_new();',
    code  => 'my $result = test_opaque($ptr);',
    check => q{
      my $r = test_opaque($ptr);
      my($want, $got) = (opaque_address($ptr), opaque_address($r));
      ($want && $got == $want) ? undef : "test_opaque returned address $got (expected $want)";
    },
  },
  {
    # the native function returns x * 100 + y, so swapped members are caught
    name  => '23 record passed by pointer',
    needs => [qw( test_point_ptr make_point )],
    setup => 'my $point = make_point(3, 4);',
    code  => 'my $result = test_point_ptr($point);',
    check => 'my $r = test_point_ptr($point); $r == 304 ? undef : "test_point_ptr({3, 4}) returned $r (expected 304)"',
  },
  {
    name  => '24 record passed by value',
    needs => [qw( test_point_val make_point )],
    setup => 'my $point = make_point(3, 4);',
    code  => 'my $result = test_point_val($point);',
    check => 'my $r = test_point_val($point); $r == 304 ? undef : "test_point_val({3, 4}) returned $r (expected 304)"',
  },
  {
    # two records are kept and checked after both calls, so a record that is
    # reused or aliased between calls is caught
    name  => '25 record returned by value',
    needs => [qw( test_point_ret point_xy )],
    code  => 'my $result = test_point_ret(5, 6);',
    check => q{
      my $first  = test_point_ret(5, 6);
      my $second = test_point_ret(7, 8);
      my @first  = point_xy($first);
      my @second = point_xy($second);
      return undef if "@first" eq "5 6" && "@second" eq "7 8";
      "test_point_ret(5, 6) then (7, 8) gave {@first} and {@second}";
    },
  },
  {
    # int64_t values outside the 32-bit range, positive and negative, whose
    # sum differs from the sum of their 32-bit truncations (1705032704).
    # Passing them as 32-bit integers is undefined behavior in C, so the
    # result is not guaranteed, but it is very unlikely to be exactly right.
    name  => '26 variadic function',
    needs => [qw( test_varargs make_varargs )],
    setup => 'my $values = make_varargs(5000000000, -3000000000, 4000000000);',
    code  => 'my $result = test_varargs(3, @$values);',
    check => q{
      my $r = test_varargs(3, @$values);
      "$r" eq '6000000000' ? undef : "test_varargs(3, 5000000000, -3000000000, 4000000000) returned $r (expected 6000000000)";
    },
  },
  {
    # one Perl callback per call; the callback is created once, in setup
    name  => '27 native function calling a Perl callback',
    needs => [qw( test_callback make_callback )],
    setup => 'my $callback = make_callback(sub { $_[0] * 2 });',
    code  => 'my $result = test_callback($callback, 20);',
    check => 'my $r = test_callback($callback, 20); $r == 41 ? undef : "test_callback(x2, 20) returned $r"',
  },
  @handle_cases,
  @array_cases,
);

# Load FFI::Performance::$type into its own package and return that package.
sub load
{
  my($class, $type) = @_;

  my $package = "test::$type";

  eval qq{
    package
      $package;
    use FFI::Performance::$type;
    1;
  } or die "unable to load FFI::Performance::$type: $@";

  # avoid warning.  ignore fatal
  eval q{ Inline->init } if $type eq 'Inline';

  $package;
}

# Prepare one case for an implementation loaded with load().  Returns
#   { code => $coderef }         the case is supported and its check passed
#   { unsupported => $reason }   the implementation cannot run the case
# and dies with the reason if the case fails.
sub prepare
{
  my($class, $type, $package, $case) = @_;

  (my $name = $case->{name}) =~ s/\s+$//;

  my $declared = $case->{capability} && do {
    no strict 'refs';
    ${"FFI::Performance::${type}::$case->{capability}"};
  };

  foreach my $need (@{ $case->{needs} })
  {
    next if $package->can($need);
    die "$name: no $need, but $case->{capability} is declared\n" if $declared;
    return { unsupported => "no $need" };
  }

  my $setup = $case->{setup} // '';
  my($code, $check) = do {
    my @subs = eval "package\n  $package;\n $setup; (sub { $case->{code} }, sub { $case->{check} })";
    die "$name: unable to set up: $@" unless @subs == 2;
    @subs;
  };

  my $outcome;
  unless(eval { $outcome = $check->(); 1 })
  {
    my $error = $@ || 'unknown error';
    chomp $error;
    die "$name: died: $error\n";
  }

  if(ref $outcome eq 'HASH')
  {
    die "$name: $outcome->{unsupported}, but $case->{capability} is declared\n" if $declared;
    return { unsupported => $outcome->{unsupported} };
  }

  die "$name: $outcome\n" if defined $outcome;

  { code => $code };
}

1;
