package FFI::Performance::FakeNoisy;

# Fixture for t/benchmark.t: like FakeGood, but prints text and binary data
# (TestCapture::BINARY_JUNK) to standard output and standard error while
# loading and from test1, as a noisy implementation or toolchain might.

use strict;
use warnings;
use TestCapture ();
use FFI::Performance::FakeGood ();

sub noise
{
  my($when) = @_;
  binmode $_ for \*STDOUT, \*STDERR;
  print STDOUT "FakeNoisy: noise on stdout $when\n", TestCapture::BINARY_JUNK;
  print STDERR "FakeNoisy: noise on stderr $when\n", TestCapture::BINARY_JUNK;
}

BEGIN {
  noise('while loading');
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test1 => sub { noise('from test1'); $_[0] },
  );
}

1;
