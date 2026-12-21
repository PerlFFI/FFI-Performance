package FFI::Performance::Affix;

use strict;
use warnings;
use FFI::Performance::AffixCommon;
use base qw( Exporter );

# Unmodified Affix release from CPAN (version pinned in inc/My/Affix.pm).
# Signatures that qualify for Affix's specialized XSUBs use them.

our @EXPORT = ( @FFI::Performance::AffixCommon::FUNCTIONS, @FFI::Performance::AffixCommon::HELPERS );

# test4 writes back through its pointers: the benchmark treats losing this
# as a failure (see case 06 in FFI::Performance::Cases).
our $WRITEBACK = 1;

# array arguments are written back: losing this is a failure (cases 52-54)
our $ARRAY_WRITEBACK = 1;

# which dispatch path each binding uses, for the benchmark report
sub dispatch { FFI::Performance::AffixCommon->dispatch }

BEGIN {
  FFI::Performance::AffixCommon->load('plain');
  FFI::Performance::AffixCommon->bind(__PACKAGE__);
  FFI::Performance::AffixCommon->install_helpers(__PACKAGE__);
}

1;
