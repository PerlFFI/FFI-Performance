package FFI::Performance::FakeNoisy;

# Fixture for t/benchmark.t and t/worker.t: like FakeGood, but prints text
# and binary data to standard output and standard error while loading and
# from test1, as a noisy implementation or toolchain might.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

my $junk = "pst0\x04\x0b\x00\xff\xfe binary junk\n";

BEGIN {
  binmode STDOUT;
  binmode STDERR;
  print STDOUT "FakeNoisy: noise on stdout while loading\n", $junk;
  print STDERR "FakeNoisy: noise on stderr while loading\n";
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test1 => sub { print STDOUT "FakeNoisy: noise on stdout from test1\n", $junk; $_[0] },
  );
}

1;
