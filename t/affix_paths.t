use strict;
use warnings;
use Test::More;
use File::Spec;
use File::Path qw( make_path );
use File::Temp qw( tempdir );
use FFI::Performance::AffixCommon;

# FFI::Performance::AffixCommon->path_within, which checks that each Affix
# variant loads its own build: whole directory names, not string prefixes.

my $root = tempdir( CLEANUP => 1 );
my $cat  = sub { File::Spec->catfile($root, @_) };
make_path($cat->(qw( plain lib perl5 auto Affix )), $cat->(qw( plain lib perl5-other )), $cat->(qw( nofast lib perl5 )));
foreach my $file ([qw( plain lib perl5 Affix.pm )], [qw( plain lib perl5 auto Affix Affix.so )],
                  [qw( plain lib perl5-other Affix.pm )], [qw( nofast lib perl5 Affix.pm )])
{
  open my $fh, '>', $cat->(@$file) or die "$!";
}

my $dir = File::Spec->catdir($root, qw( plain lib perl5 ));
my $within = sub { FFI::Performance::AffixCommon->path_within(@_) };

ok  $within->($cat->(qw( plain lib perl5 Affix.pm )), $dir), 'a file in the directory';
ok  $within->($cat->(qw( plain lib perl5 auto Affix Affix.so )), $dir), 'a file below it';
ok  $within->($dir, $dir), 'the directory itself';
ok  $within->($cat->(qw( plain lib perl5 Affix.pm )), "$dir/"), 'with a trailing separator';
ok  $within->($cat->(qw( plain lib perl5 auto .. Affix.pm )), $dir), 'with .. in the path';
ok  $within->($cat->(qw( plain lib . perl5 Affix.pm )), $dir), 'with . in the path';
ok !$within->($cat->(qw( plain lib perl5-other Affix.pm )), $dir), 'not a sibling whose name starts with the same name';
ok !$within->($cat->(qw( nofast lib perl5 Affix.pm )), $dir), "not the other variant's build";
ok !$within->($cat->(qw( plain lib Affix.pm )), $dir), 'not the parent directory';
ok !$within->($cat->(qw( plain lib perl5 missing nested Affix.pm )), $dir), 'not a path that cannot be resolved';
ok !$within->(undef, $dir), 'not undef';

SKIP: {
  my $link = $cat->('link-to-plain');
  skip 'no symbolic links here', 2 unless eval { symlink(File::Spec->catdir($root, 'plain'), $link) };
  ok  $within->(File::Spec->catfile($link, qw( lib perl5 Affix.pm )), $dir), 'through a symbolic link to the directory';
  ok  $within->($cat->(qw( plain lib perl5 Affix.pm )), File::Spec->catdir($link, qw( lib perl5 ))), 'or to a directory given through one';
}

SKIP: {
  skip 'file names are case-sensitive here', 1 unless File::Spec->case_tolerant;
  ok $within->($cat->(qw( PLAIN LIB PERL5 Affix.pm )), $dir), 'case-insensitively where file names are';
}

done_testing;
