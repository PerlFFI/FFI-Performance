package FFI::Performance::FakeLostArrayWriteBack;

# Fixture for t/benchmark.t: like FakeGood, but test_array_flip_sint32 does not write its array back, though ARRAY_WRITEBACK is declared.

use strict;
use warnings;
use FFI::Performance::FakeGood ();

BEGIN {
  FFI::Performance::FakeGood->derive(__PACKAGE__,
    test_array_flip_sint32 => sub { FFI::Performance::FakeGood::_checksum('sint32', @_) },
  );
}

our $ARRAY_WRITEBACK = 1;

1;
