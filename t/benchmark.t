use strict;
use warnings;
use Test::More;
use Cwd qw( abs_path );
use File::Temp qw( tempdir );
use Config;
use lib 't/lib';
use TestCapture qw( capture );

# Runs bin/ffi-performance-benchmark against the fake implementations in
# t/lib, to check how it reports unavailable, unsupported and failed
# implementations.  It runs in an empty directory, so Affix is never built
# there.

my $script = abs_path('bin/ffi-performance-benchmark');
my @inc    = map { '-I' . abs_path($_) } qw( t/lib lib );
my $empty  = tempdir( CLEANUP => 1 );

# Run the benchmark script in the empty directory, in list form and with
# output captured in files (no shell and no fork, so this also works on
# native Windows).  Returns the exit status, the text of standard output
# (with standard error mixed in unless separate is set) with CRLF line
# endings made LF, and with separate, standard error as raw bytes.
sub run_script
{
  my($types, %opt) = @_;
  local $ENV{FFI_PERFORMANCE_IMPLEMENTATIONS} = join ',', @$types;
  local $ENV{FFI_PERFORMANCE_ITERATIONS} = 10;
  my($status, $out, $err) = capture([ $^X, @inc, $script ], dir => $empty, separate => $opt{separate});
  $out =~ s/\r\n/\n/g;
  ($status >> 8, $out, ($opt{separate} ? $err : ()));
}

sub bench { run_script([ @_ ]) }

subtest 'all good' => sub {
  local $ENV{FFI_PLATYPUS_DEBUG_NO_CALL_PLAN} = 1;
  my($exit, $out) = bench('FakeGood');
  is $exit, 0, 'exit 0';
  like $out, qr/^## 06 writable pointer to integer test/m, 'writable pointer case ran';
  like $out, qr/^## 30 object handle argument, method call ##/m, 'method call case ran';
  like $out, qr/^## 55 array mixed signature/m, 'array cases ran';
  like $out, qr/^## Array scaling ##\n\n  Estimated from a line through the CPU time per call at each size:\n.*\n.*\n.*\n\n  sint32\[\] \(8, 64, 256, 1024 elements\)\n    FakeGood: +[-\d.]+ ns per element \(marginal\) +[-\d.]+ ns per call \(fixed, extrapolated\)\n +between sizes: 8-64 [-\d.]+, 64-256 [-\d.]+, 256-1024 [-\d.]+ ns per element$/m,
    'array scaling estimated, with adjacent slopes';
  like $out, qr/^  uint32\[\] \(64, 256 elements\)\n    FakeGood: +[-\d.]+ ns per element \(marginal\) +[-\d.]+ ns per call \(fixed, extrapolated\)\n(?! +between)/m,
    'without adjacent slopes for two sizes';
  like $out, qr/^## Environment ##\n\n  perl v\S+ \(.+\), ivsize \d+, nvsize \d+$/m, 'environment reported';
  like $out, qr/^  iterations: 10$/m, 'with the iterations';
  like $out, qr/^  fixture built with: unknown \(no build notes; run in the directory \.\/Build ran in\)$/m, 'build notes unknown outside the distribution';
  like $out, qr/^  Alien::FFI now, in this process \(not necessarily any implementation's libffi\): /m, 'Alien::FFI qualified'
    if eval { require Alien::FFI; 1 };
  like $out, qr/^  CC, CFLAGS, LD, LDFLAGS now \(used only by a build, which may have had others\): /m, 'build variables qualified';
  like $out, qr/^  FFI_PLATYPUS_DEBUG_NO_CALL_PLAN: 1$/m, 'call plan setting reported';
  like $out, qr/^  FakeGood: .*\n    libffi(?: mapped into its process: .+|: not ascertainable on \S+)$/m, 'mapped libffi reported';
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

my $junk = TestCapture::BINARY_JUNK;

# what a noisy worker leaves in the report and on standard error
sub check_noise
{
  my($out, $err, $fixture, @when) = @_;
  # the report's line endings were normalized, so normalize the data too
  (my $junk_text = $junk) =~ s/\r\n/\n/g;
  unlike $out, qr/noise on/, 'no text the worker printed is in the report';
  is index($out, $junk_text), -1, 'no binary data the worker printed is in the report';
  unlike $out, qr/[\x00\xff\x1a]/, 'the report has no binary bytes at all';
  foreach my $when (@when)
  {
    for my $stream (qw( stdout stderr ))
    {
      ok index($err, "$fixture: noise on $stream $when\n$junk") >= 0,
        "what the worker printed on $stream $when reaches standard error, binary bytes intact";
    }
  }
}

subtest 'worker output is kept out of the results and the report' => sub {
  my($exit, $out, $err) = run_script([ 'FakeNoisy' ], separate => 1);
  is $exit, 0, 'exit 0';
  like $out, qr/^## 01 single integer argument and return ##/m, 'results reported';
  check_noise($out, $err, 'FakeNoisy', 'while loading', 'from test1');
};

subtest 'output from worker startup is kept out of the report' => sub {
  # loaded by perl before any of the worker's own code runs
  local $ENV{PERL5OPT} = join ' ', grep { defined && length } $ENV{PERL5OPT}, '-MFakeStartupNoise';
  local $ENV{PERL5LIB} = join $Config::Config{path_sep}, abs_path('t/lib'), grep { defined && length } $ENV{PERL5LIB};
  my($exit, $out, $err) = run_script([ 'FakeGood' ], separate => 1);
  is $exit, 0, 'exit 0';
  like $out, qr/^## 01 single integer argument and return ##/m, 'results reported';
  check_noise($out, $err, 'FakeStartupNoise', 'at worker startup');
};

subtest 'dispatch paths' => sub {
  my($exit, $out) = bench('FakeDispatch');
  is $exit, 0, 'exit 0';
  like $out, qr/^## Dispatch ##\n\n  FakeDispatch: specialized XSUBs: test1; generic dispatch: 2 bindings$/m,
    'dispatch paths reported';
};

foreach my $case (
  [ FakeBroken => qr/unable to load FFI::Performance::FakeBroken: FakeBroken refuses to load/ ],
  [ FakeWrong  => qr/01 single integer argument and return: test1\(22\) returned 23/ ],
  # native Windows has no signals: kill KILL terminates the process with
  # an exit status
  [ FakeCrash  => $^O eq 'MSWin32' ? qr/worker exited with status \d+/ : qr/killed by signal 9 \(SIGKILL\)/ ],
  [ FakeExitStatus => qr/worker exited with status 3/ ],
  [ FakeExitZero   => qr/worker exited without writing results/ ],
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
  [ FakeArrayChangesInput    => qr/42 array uint32\[\], 64 elements: test_array_uint32\(uint32 x 64\) changed the array/ ],
  [ FakeDoubleCopyChanged    => qr/49 array double\[\] of integral doubles \(NV\), 64 elements, copied every call: test_array_double\(integral doubles \(NV\) x 64\) changed the array: element 0 is -63.5 \(expected -64\)/ ],
  [ FakeMixedChangesInput    => qr/55 array mixed signature .*: test_array_mixed with the pointer returned \d+ \(expected \d+\)/ ],
  [ FakeMixedChangesInputAfter => qr/55 array mixed signature .*: test_array_mixed with the pointer changed its uint8\[\]: element 3 is \d+ \(expected \d+\)/ ],
  [ FakeLostArrayWriteBack   => qr/52 array sint32\[\] written back, 8 elements: no array write-back: test_array_flip_sint32 left the array unchanged, but ARRAY_WRITEBACK is declared/ ],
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
