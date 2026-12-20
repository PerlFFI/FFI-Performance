package FakeStartupNoise;

# Fixture for t/benchmark.t: loaded through PERL5OPT, so before any code of
# the program runs.  In a benchmark worker (perl -e) it prints text and
# binary data (TestCapture::BINARY_JUNK) to standard output and standard
# error; in the benchmark script itself it prints nothing.

use strict;
use warnings;
use TestCapture ();

if($0 eq '-e')
{
  binmode $_ for \*STDOUT, \*STDERR;
  print STDOUT "FakeStartupNoise: noise on stdout at worker startup\n", TestCapture::BINARY_JUNK;
  print STDERR "FakeStartupNoise: noise on stderr at worker startup\n", TestCapture::BINARY_JUNK;
}

1;
