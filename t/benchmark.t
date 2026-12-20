use strict;
use warnings;
use Test::More;
use Cwd qw( abs_path );
use File::Temp qw( tempdir );

# Runs bin/ffi-performance-benchmark against the fake implementations in
# t/lib, to check how it reports unavailable, unsupported and failed
# implementations.  It runs in an empty directory, so Affix is never built
# there.

my $script = abs_path('bin/ffi-performance-benchmark');
my @inc    = map { '-I' . abs_path($_) } qw( t/lib lib );
my $empty  = tempdir( CLEANUP => 1 );

sub bench
{
  my(@types) = @_;
  local $ENV{FFI_PERFORMANCE_IMPLEMENTATIONS} = join ',', @types;
  local $ENV{FFI_PERFORMANCE_ITERATIONS} = 10;
  my $pid = open my $fh, '-|';
  die "fork: $!" unless defined $pid;
  if($pid == 0)
  {
    open STDERR, '>&', \*STDOUT;
    chdir $empty or die;
    exec $^X, @inc, $script;
    die "exec: $!";
  }
  my $out = do { local $/; <$fh> };
  close $fh;
  ($? >> 8, $out);
}

subtest 'all good' => sub {
  my($exit, $out) = bench('FakeGood');
  is $exit, 0, 'exit 0';
  like $out, qr/^## 06 writable pointer to integer test/m, 'writable pointer case ran';
  like $out, qr/^## 30 object handle argument, method call ##/m, 'method call case ran';
  like $out, qr/^## Differences ##\n\n  CPU time per call: case - baseline\n\n  29 - 28: object argument conversion\n    FakeGood: +[-\d.]+ ns - +[-\d.]+ ns = +[-+\d.]+ ns\n +\(unreliable: too few iterations for a reliable count of 29 and 28\)$/m,
    'difference from the baseline reported, and marked unreliable';
  like $out, qr/^  30 - 29: method dispatch$/m, 'method dispatch difference reported';
  unlike $out, qr/INCOMPLETE|Unsupported|Not available/, 'nothing to report';
};

subtest 'optional implementation not built' => sub {
  my($exit, $out) = bench('FakeGood', 'Affix');
  is $exit, 0, 'exit 0';
  like $out, qr/^## Not available ##\n\n  Affix: not built \(run \.\/Build affix\)$/m, 'reported as not available';
  unlike $out, qr/INCOMPLETE/, 'not a failure';
};

subtest 'unsupported cases' => sub {
  my($exit, $out) = bench('FakeGood', 'FakeNoWriteBack');
  is $exit, 0, 'exit 0';
  like $out, qr/^  FakeNoWriteBack: 05 array of integer test: no test5$/m, 'missing function reported';
  like $out, qr/^  FakeNoWriteBack: 06 writable pointer to integer test: no write-back: test4 on scalars 3 and 4 returned 9 and left them unchanged$/m,
    'missing write-back reported';
  like $out, qr/^Benchmark: timing 10 iterations of FakeGood, FakeNoWriteBack\.\.\.$/m, 'still timed for the cases it supports';
  my($writable) = $out =~ /^## 06 writable.*?\n\nBenchmark: [^\n]*/ms;
  unlike $writable, qr/FakeNoWriteBack/, 'not timed for the writable case';
  unlike $out, qr/INCOMPLETE/, 'not a failure';
};

foreach my $case (
  [ FakeBroken => qr/unable to load FFI::Performance::FakeBroken: FakeBroken refuses to load/ ],
  [ FakeWrong  => qr/01 single integer argument and return: test1\(22\) returned 23/ ],
  [ FakeCrash  => qr/killed by signal 9 \(SIGKILL\)/ ],
  [ FakeLostWriteBack        => qr/06 writable pointer to integer test: no write-back: .*, but WRITEBACK is declared/ ],
  [ FakePartialWriteBack     => qr/06 writable pointer to integer test: wrong result: .* returned 9, scalars became 4 and 4 \(expected 9, 4 and 5\)/ ],
  [ FakeWriteBackWrongReturn => qr/06 writable pointer to integer test: wrong result: .* returned 10, scalars became 4 and 5 \(expected 9, 4 and 5\)/ ],
  [ FakeWriteBackDies        => qr/06 writable pointer to integer test: died: FakeWriteBackDies: cannot write back/ ],
  [ FakeVoidNoop             => qr/08 no arguments, void return: test_void call count went from 0 to 0 \(expected one more\)/ ],
  [ FakeRoundedSint64        => qr/15 signed 64-bit integer argument and return: test_sint64\(-9223372036854775807\) returned -9\.22337203685478e\+18/ ],
  [ FakeRoundedUint64        => qr/16 unsigned 64-bit integer argument and return: test_uint64\(18446744073709551615\) returned 1\.84467440737096e\+19/ ],
  [ FakeSwappedRecord        => qr/23 record passed by pointer: test_point_ptr\(\{3, 4\}\) returned 403 \(expected 304\)/ ],
  [ FakeAliasedRecord        => qr/25 record returned by value: test_point_ret\(5, 6\) then \(7, 8\) gave \{7 8\} and \{7 8\}/ ],
  [ FakeTruncatedVarargs     => qr/26 variadic function: .* returned 1705032704 \(expected 6000000000\)/ ],
  [ FakeUncheckedHandle      => qr/29 object handle argument: test_handle_value accepted the unblessed address of a handle \(returned 11\); object\(Class\) must refuse it/ ],
  [ FakeHandleMethodWrapper  => qr/30 object handle argument, method call: the value method is not the same function as test_handle_value/ ],
  [ FakeSharedHandleObject   => qr/32 object handle return: test_handle_first returned the same object twice/ ],
  [ FakeUncheckedPeer        => qr/34 object handle round trip: test_handle_peer accepted the unblessed address of a handle \(returned FFI::Performance::FakeGood::Handle=SCALAR\(0x[0-9a-f]+\)\); object\(Class\) must refuse it/ ],
  [ FakeCachedPeerObject     => qr/34 object handle round trip: test_handle_peer\(A\) returned the same object twice/ ],
  [ FakeMutatedPeerObjects   => qr/34 object handle round trip: an object test_handle_peer\(A\) returned changed to address \d+ after later calls \(expected \d+\)/ ],
  [ FakeMixedAnyObject       => qr/36 object handle in a mixed signature: test_handle_mixed accepted an object of another class of a handle \(returned 5\); object\(Class\) must refuse it/ ],
  [ FakeHandleLostOutput     => qr/36 object handle in a mixed signature: test_handle_mixed\(A, 'hello', 7\) returned 5 and wrote 0 \(expected 5 and 1107\)/ ],
)
{
  my($type, $reason) = @$case;
  subtest "failure: $type" => sub {
    my($exit, $out) = bench('FakeGood', $type);
    is $exit, 2, 'exit 2';
    like $out, qr/^## FAILED: BENCHMARK INCOMPLETE ##\n\n  $type: $reason$/m, 'failure and reason reported';
    like $out, qr/^## 01 single integer argument and return ##/m, 'other implementations still ran';
  };
}

done_testing;
