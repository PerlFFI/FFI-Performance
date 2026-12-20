package TestCapture;

# Test helper: run a command in list form (no shell, so no shell quoting)
# with its output captured in files, without fork.

use strict;
use warnings;
use Cwd qw( getcwd );
use File::Spec;
use File::Temp qw( tempdir );
use IO::Handle;
use base qw( Exporter );

our @EXPORT_OK = qw( capture );

# Binary data the noisy fixtures print: a Storable-like header, NUL, high
# bytes, CRLF, and Ctrl-Z (end of file for a text-mode read on Windows).
use constant BINARY_JUNK => "pst0\x04\x0b\x00\xff\xfe\r\n\x1a binary junk\n";

# capture(\@cmd, %opt) returns ($status, $stdout, $stderr): $status is $?,
# the output is read raw.  Standard error is mixed into $stdout (and
# $stderr is undef) unless separate is set; dir runs the command there.
sub capture
{
  my($cmd, %opt) = @_;
  my $tmp = tempdir( CLEANUP => 1 );
  my($out_file, $err_file) = map { File::Spec->catfile($tmp, $_) } qw( stdout stderr );

  $_->flush for \*STDOUT, \*STDERR;
  open my $save_out, '>&', \*STDOUT or die "dup STDOUT: $!";
  open my $save_err, '>&', \*STDERR or die "dup STDERR: $!";
  open STDOUT, '>', $out_file or die "$out_file: $!";
  if($opt{separate}) { open STDERR, '>', $err_file or die "$err_file: $!" }
  else               { open STDERR, '>&', \*STDOUT or die "dup STDOUT: $!" }
  my $cwd = getcwd;
  if(defined $opt{dir}) { chdir $opt{dir} or die "chdir $opt{dir}: $!" }
  system { $cmd->[0] } @$cmd;
  my $status = $?;
  chdir $cwd or die "chdir $cwd: $!";
  open STDOUT, '>&', $save_out or die "restore STDOUT: $!";
  open STDERR, '>&', $save_err or die "restore STDERR: $!";

  my $slurp = sub { open my $fh, '<:raw', $_[0] or die "$_[0]: $!"; local $/; my $d = <$fh>; $d // '' };
  ($status, $slurp->($out_file), ($opt{separate} ? $slurp->($err_file) : undef));
}

1;
