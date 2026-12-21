use strict;
use warnings;
use Test::More;
use Cwd qw( abs_path );
use FFI::Performance::Worker;
use FFI::Performance::AffixCommon;

# FFI::Performance::Worker runs each implementation in a fresh Perl process.
# The failure and output handling are tested through the benchmark script
# in t/benchmark.t; this tests the processes themselves.

use lib 't/lib';
use TestCapture qw( capture );

# a path with / separators, for patterns
sub slashes { (my $p = $_[0]) =~ s{\\}{/}g; $p }

subtest 'each worker is a separate process' => sub {
  my %pid;
  foreach my $type (qw( FakeGood XS PlatypusAttach ))
  {
    my $r = FFI::Performance::Worker->run( type => $type, mode => 'check', cases => [ 1 ] );
    is $r->{failed}, undef, "$type: no failure";
    is_deeply $r->{supported}, { 1 => 1 }, "$type: case 01 checked";
    ok $r->{pid}, "$type: reports its process id";
    isnt $r->{pid}, $$, "$type: not this process";
    $pid{$r->{pid}}++;
  }
  is scalar(keys %pid), 3, 'three workers, three processes';
};

subtest 'time mode' => sub {
  my $r = FFI::Performance::Worker->run( type => 'FakeGood', mode => 'time', iterations => 10, cases => [ 1, 7 ] );
  is $r->{failed}, undef, 'no failure';
  is_deeply [ sort { $a <=> $b } keys %{ $r->{results} } ], [ 1, 7 ], 'only the selected cases are timed';
  isa_ok $r->{results}->{1}, 'Benchmark';
  is $r->{results}->{1}->iters, 10, 'for the given number of iterations';
};

subtest 'loaded XS libraries are reported' => sub {
  my $r = FFI::Performance::Worker->run( type => 'PlatypusAttach', mode => 'check', cases => [ 1 ] );
  ok( (grep { slashes($_) =~ m{auto/FFI/Platypus/Platypus\.[^/]+$} } @{ $r->{xs} }), 'the Platypus XS library' );
  like slashes($r->{versions}->[0]), qr{^FFI::Platypus \S+ \(.*; XS .*auto/FFI/Platypus/Platypus\.[^/]+\)$}, 'and in its version line';
};

subtest 'the libffi a worker loaded' => sub {
  my $platypus = FFI::Performance::Worker->run( type => 'PlatypusAttach', mode => 'check', cases => [ 1 ] );
  my $xs       = FFI::Performance::Worker->run( type => 'XS',             mode => 'check', cases => [ 1 ] );
  if(-r '/proc/self/maps')
  {
    is scalar @{ $platypus->{libffi} }, 1, 'Platypus: one libffi';
    like slashes($platypus->{libffi}->[0]), qr{^libffi (?:\d\S*|unknown version) \((?:/\S*libffi\S*|linked into \S+)\)$},
      'Platypus: with its version and path';
    is_deeply $xs->{libffi}, [], 'XS: none';
  }
  else
  {
    is $platypus->{libffi}, undef, 'not ascertainable without /proc/self/maps';
  }
};

subtest 'a worker that fails to load' => sub {
  my $r = FFI::Performance::Worker->run( type => 'FakeBroken', mode => 'check' );
  like $r->{failed}, qr/unable to load FFI::Performance::FakeBroken: FakeBroken refuses to load/, 'reported as a failure';
  ok $r->{pid}, 'from the worker';
};

# The two Affix builds provide the same package and XS library, so each
# must load its own build, in its own process, and never the other.
my %affix = ( Affix => 'plain', AffixNoFast => 'nofast' );
subtest 'Affix builds' => sub {
  plan skip_all => 'Affix not built (run ./Build affix)'
    unless -d '_affix/plain' && -d '_affix/nofast';

  my %pid;
  foreach my $type (sort keys %affix)
  {
    my $variant = $affix{$type};
    my $dir = abs_path("_affix/$variant");
    my $other = abs_path("_affix/" . ($variant eq 'plain' ? 'nofast' : 'plain'));
    my $r = FFI::Performance::Worker->run( type => $type, mode => 'check', cases => [ 1 ] );
    is $r->{failed}, undef, "$type: no failure";
    my @xs = grep { slashes($_) =~ m{auto/Affix/Affix\.[^/]+$} } @{ $r->{xs} };
    is scalar(@xs), 1, "$type: one Affix XS library loaded";
    ok +FFI::Performance::AffixCommon->path_within($xs[0], $dir), "$type: from _affix/$variant";
    ok !FFI::Performance::AffixCommon->path_within($xs[0], $other), "$type: not from the other build";
    my @fast = grep { $r->{dispatch}->{$_} eq 'fast' } keys %{ $r->{dispatch} };
    if($variant eq 'plain') { ok scalar(@fast), "$type: uses specialized XSUBs" }
    else                    { is scalar(@fast), 0, "$type: uses no specialized XSUBs" }
    $pid{$r->{pid}}++;
  }
  is scalar(keys %pid), 2, 'in two processes';

  # and one process refuses to load both
  my($status, $out) = capture([ $^X, (map { "-I$_" } grep { !ref } @INC), '-e',
                                 'require FFI::Performance::Affix; require FFI::Performance::AffixNoFast' ]);
  isnt $status, 0, 'loading both builds in one process fails';
  like $out, qr/Affix variant plain is already loaded in this process, cannot also load nofast/, 'with the reason';
};

done_testing;
