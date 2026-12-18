use strict;
use warnings;
use Test::More;
use FFI::Performance::Cases;
use Storable qw( nfreeze thaw );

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

my %expected = (
  XS          => [ @all ],
  Platypus    => [ @all ],
  PlatypusSl  => [ @all ],
  Affix       => [ @all ],
  AffixNoFast => [ @all ],
  # methods on the XS object: only the original cases
  OO          => [ @original ],
  # Inline's automatic wrappers: scalars and opaque pointers
  Inline      => [ qw( 01 02 03 ), @scalar, @opaque ],
  # FFI::Raw: no pointers to scalars, arrays, records or variadic functions
  Raw         => [ qw( 01 02 03 ), @scalar, @opaque, @callback ],
);

my %optional = (
  Affix       => '_affix/plain',
  AffixNoFast => '_affix/nofast',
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
