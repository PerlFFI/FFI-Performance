use strict;
use warnings;
use Test::More;
use lib 'inc';
use Digest::SHA qw( sha256_hex );
use File::Temp qw( tempdir );
use My::Affix;

# Tests for My::Affix->cached_tarball (no network: the download is faked).

my $good = "the pinned release\n";
my $bad  = "not the pinned release\n";

local $My::Affix::SHA256 = sha256_hex($good);

sub spew  { open my $fh, '>:raw', $_[0] or die; print {$fh} $_[1]; close $fh }
sub slurp { open my $fh, '<:raw', $_[0] or die; local $/; <$fh> }
sub temps { my($dir) = @_; opendir my $dh, $dir or die; grep /\.tmp$/, readdir $dh }

sub cached
{
  my($tarball, $fetch) = @_;
  open my $null, '>', \my $out;
  my $old = select $null;
  my $ret = eval { My::Affix->cached_tarball($tarball, $fetch) };
  my $err = $@;
  select $old;
  die $err if $err;
  $ret;
}

my $calls;
my $fetch_good = sub { $calls++; spew($_[1], $good) };
my $fetch_bad  = sub { $calls++; spew($_[1], $bad) };
my $fetch_fail = sub { $calls++; spew($_[1], substr $good, 0, 5); die "unable to fetch: 500 Internal Server Error\n" };

subtest 'valid cache is used without downloading' => sub {
  my $dir = tempdir( CLEANUP => 1 );
  my $tarball = "$dir/Affix.tar.gz";
  spew($tarball, $good);
  $calls = 0;
  is cached($tarball, $fetch_bad), $tarball, 'returns the cached tarball';
  is $calls, 0, 'did not download';
};

subtest 'corrupt cache is repaired' => sub {
  my $dir = tempdir( CLEANUP => 1 );
  my $tarball = "$dir/Affix.tar.gz";
  spew($tarball, $bad);
  $calls = 0;
  is cached($tarball, $fetch_good), $tarball, 'returns the tarball';
  is $calls, 1, 'downloaded once';
  is slurp($tarball), $good, 'cache now holds the pinned release';
  is_deeply [ temps($dir) ], [], 'no temporary files left';
};

subtest 'download with wrong checksum is not promoted' => sub {
  my $dir = tempdir( CLEANUP => 1 );
  my $tarball = "$dir/Affix.tar.gz";
  spew($tarball, "old corrupt cache\n");
  eval { cached($tarball, $fetch_bad) };
  like $@, qr/checksum mismatch/, 'dies with checksum mismatch';
  is slurp($tarball), "old corrupt cache\n", 'cache not replaced by the bad download';
  is_deeply [ temps($dir) ], [], 'no temporary files left';
};

subtest 'failed download is not promoted' => sub {
  my $dir = tempdir( CLEANUP => 1 );
  my $tarball = "$dir/Affix.tar.gz";
  eval { cached($tarball, $fetch_fail) };
  like $@, qr/unable to fetch/, 'dies with the download error';
  ok !-e $tarball, 'partial download not promoted to the cache';
  is_deeply [ temps($dir) ], [], 'no temporary files left';
};

subtest 'no cache, bad download' => sub {
  my $dir = tempdir( CLEANUP => 1 );
  my $tarball = "$dir/Affix.tar.gz";
  eval { cached($tarball, $fetch_bad) };
  like $@, qr/checksum mismatch/, 'dies with checksum mismatch';
  ok !-e $tarball, 'no cache file created';
};

done_testing;
