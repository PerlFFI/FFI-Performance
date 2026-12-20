use strict;
use warnings;
use Test::More;
use FFI::Performance::Cases;
use Storable qw( nfreeze thaw );
use Config;

# For each implementation, check every case in FFI::Performance::Cases
# (without timing it) and compare which cases it supports with the
# expected support matrix below, so that an implementation that stops
# supporting a case, or fails one, is caught.  Each implementation is
# checked in its own process, as in bin/ffi-performance-benchmark.

my @all       = map { /^(\d+)/ } map { $_->{name} } @FFI::Performance::Cases::CASES;
my @original  = qw( 01 02 03 04 05 06 );
my @scalar    = qw( 07 08 09 10 11 12 13 14 15 16 17 18 19 20 21 );
my @opaque    = qw( 22 );
my @records   = qw( 23 24 25 );
my @variadic  = qw( 26 );
my @callback  = qw( 27 );
# native handles: raw opaque baselines and object(Class) conversions
my @handle_opaque = qw( 28 31 33 35 );
my @handle_object = qw( 29 30 32 34 36 );
my %handle_object = map { $_ => 1 } @handle_object;

my %expected = (
  XS             => [ @all ],
  PlatypusAttach => [ @all ],
  PlatypusCall   => [ @all ],
  # no equivalent of object(Class)
  Affix          => [ grep { !$handle_object{$_} } @all ],
  AffixNoFast    => [ grep { !$handle_object{$_} } @all ],
  # methods on the XS object: only the original cases
  OO             => [ @original ],
  # Inline's automatic wrappers: scalars and opaque pointers
  Inline         => [ qw( 01 02 03 ), @scalar, @opaque ],
  # FFI::Raw: no pointers to scalars, arrays, records or variadic functions
  # and no object(Class); the mixed handle signature needs an output pointer
  Raw            => [ qw( 01 02 03 ), @scalar, @opaque, @callback, grep { $_ ne '35' } @handle_opaque ],
);

# With 32-bit Perl integers, XS and Inline cannot represent int64_t and
# uint64_t, so they leave out the cases that need them.
# FFI_PERFORMANCE_TEST_IVSIZE overrides the IV size, to check this matrix
# against a build with the 64-bit functions compiled out.
my $ivsize = $ENV{FFI_PERFORMANCE_TEST_IVSIZE} || $Config{ivsize};
if($ivsize < 8)
{
  my %needs_64bit = map { $_ => 1 } qw( 15 16 20 );
  $expected{Inline} = [ grep { !$needs_64bit{$_} } @{ $expected{Inline} } ];
  $needs_64bit{26} = 1;
  $expected{XS}     = [ grep { !$needs_64bit{$_} } @{ $expected{XS} } ];
}

my %optional = (
  Affix          => '_affix/plain',
  AffixNoFast    => '_affix/nofast',
);

foreach my $type (sort keys %expected)
{
  subtest $type => sub {
    plan skip_all => "$type not built (run ./Build affix)"
      if $optional{$type} && !-d $optional{$type};

    my $got = check_in_child($type);
    is $got->{failed}, undef, 'no failures';
    is_deeply [ sort keys %{ $got->{supported} } ], [ sort @{ $expected{$type} } ], 'supported cases'
      or diag map { "  $_: $got->{unsupported}->{$_}\n" } sort keys %{ $got->{unsupported} };
  };
}

sub check_in_child
{
  my($type) = @_;

  pipe(my $reader, my $writer) or die "pipe: $!";
  my $pid = fork // die "fork: $!";

  if($pid == 0)
  {
    close $reader;
    my %result;
    eval {
      my $package = FFI::Performance::Cases->load($type);
      foreach my $case (@FFI::Performance::Cases::CASES)
      {
        my($num) = $case->{name} =~ /^(\d+)/;
        my $prepared = FFI::Performance::Cases->prepare($type, $package, $case);
        if(defined $prepared->{unsupported})
        { $result{unsupported}->{$num} = $prepared->{unsupported} }
        else
        { $result{supported}->{$num} = 1 }
      }
      1;
    } or $result{failed} = $@;
    print {$writer} nfreeze(\%result);
    close $writer;
    require POSIX;
    POSIX::_exit(0);
  }

  close $writer;
  my $frozen = do { local $/; <$reader> };
  waitpid $pid, 0;
  return { failed => "child exited with status $?" } if $? || !length $frozen;
  thaw($frozen);
}

done_testing;
