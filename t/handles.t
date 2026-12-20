use strict;
use warnings;
use Test::More;
use Scalar::Util qw( weaken );
use FFI::Performance::Cases;

# The native handle fixture (test_handle_* in foo/foo.c) and the object(Class)
# conversions of the implementations that support them (cases 28-36 in
# FFI::Performance::Cases).  These can all be loaded in one process.

my @types = qw( PlatypusAttach PlatypusCall XS );
my %package = map { $_ => FFI::Performance::Cases->load($_) } @types;

foreach my $type (@types)
{
  subtest $type => sub {
    my $pkg   = $package{$type};
    my $class = "FFI::Performance::${type}::Handle";
    my %f = map { $_ => $pkg->can("test_handle_$_") } map { ($_, "${_}_opaque") } qw( value first peer mixed );
    my $address = $pkg->can('handle_address');

    foreach my $name (sort keys %f)
    {
      ok $f{$name}, "test_handle_$name is exported";
      is $f{$name}, $class->can($name), "test_handle_$name is the ${class}::$name method itself, not a wrapper";
    }
    ok !$class->can('DESTROY'), 'handles are borrowed: the class has no DESTROY';

    my $ptr = $f{first_opaque}->();
    ok $ptr, 'first_opaque returns a non-null address';
    is $f{value_opaque}->($ptr), 11, 'value_opaque(A) = 11';
    my $peer = $f{peer_opaque}->($ptr);
    isnt $peer, $ptr, 'peer_opaque(A) is another handle';
    is $f{value_opaque}->($peer), 22, 'value_opaque(B) = 22';
    is $f{peer_opaque}->($peer), $ptr, 'peer_opaque(B) = A';

    my $first  = $f{first}->();
    my $second = $f{first}->();
    is ref $first, $class, "first returns an object of class $class";
    is $address->($first), $ptr, 'that wraps A';
    is $$first, $ptr, 'as a reference to the address';
    isnt "$first", "$second", 'each call returns a new object';
    is $address->($second), $ptr, 'wrapping the same handle';

    is $f{value}->($first), 11, 'value(A) = 11';
    is $first->value, 11, 'A->value = 11';
    my $handle_b = $f{peer}->($first);
    is ref $handle_b, $class, "peer returns an object of class $class";
    is $address->($handle_b), $peer, 'that wraps B';
    is $handle_b->value, 22, 'B->value = 22';
    is $address->($handle_b->peer), $ptr, 'B->peer is A';

    {
      my $out = 0;
      is $f{mixed}->($first, 'hello', 7, \$out), 5, 'mixed(A, "hello", 7) = 5';
      is $out, 1107, 'and writes 1107';
      $out = 0;
      is $f{mixed_opaque}->($ptr, 'hello', 7, \$out), 5, 'mixed_opaque(A, "hello", 7) = 5';
      is $out, 1107, 'and writes 1107';
      $out = 0;
      is $first->mixed('hi', 3, \$out), 2, 'A->mixed("hi", 3) = 2';
      is $out, 1103, 'and writes 1103';
    }

    {
      package FFI::Performance::Test::SubclassedHandle;
      our @ISA = ($class);
    }
    my $sub = bless \(my $x = $ptr), 'FFI::Performance::Test::SubclassedHandle';
    is $f{value}->($sub), 11, 'an object of a subclass is accepted';

    my @refused = (
      [ 'an unblessed address'     => $ptr ],
      [ 'an unblessed reference'   => \(my $y = $ptr) ],
      [ 'undef'                    => undef ],
      [ 'an object of another class' => bless(\(my $z = $ptr), 'FFI::Performance::NotAHandle') ],
      map {
        my $other = $_;
        [ "a $other handle object" => $package{$other}->can('test_handle_first')->() ];
      } grep { $_ ne $type } @types,
    );
    foreach my $refused (@refused)
    {
      my($what, $arg) = @$refused;
      ok !eval { $f{value}->($arg); 1 }, "value refuses $what";
      ok !eval { my $out = 0; $f{mixed}->($arg, 'hello', 7, \$out); 1 }, "mixed refuses $what";
      ok !eval { $f{peer}->($arg); 1 }, "peer refuses $what";
    }

    {
      # the returned objects are freed normally, and freeing them does not
      # free or change the handle
      my $weak;
      {
        my $h = $f{first}->();
        $weak = $h;
        weaken $weak;
      }
      ok !defined $weak, 'a returned object is freed when it goes out of scope';
      my $r;
      $r = $f{peer}->($f{first}->()) for 1..1000;
      is $address->($r), $peer, 'after 1000 calls peer(first()) still returns B';
      is $f{value}->($f{first}->()), 11, 'and A is unchanged';
    }
  };
}

done_testing;
