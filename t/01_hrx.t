use strict;
use warnings;
use Test::More;
use CSS::Sass;

my $entries = CSS::Sass::parse_hrx("<===> dir/\n<===> dir/a\nhello\n\n<===> empty\n<===> b\nlast\n");
is_deeply($entries, { 'dir/a' => "hello\n", empty => '', b => "last\n" }, 'files and exact newlines');
$entries = CSS::Sass::parse_hrx("<=> data\na\0b");
is($entries->{data}, "a\0b", 'content length preserves embedded NUL');
$entries = CSS::Sass::parse_hrx('');
is_deeply($entries, {}, 'empty archive');
{
  my @warnings;
  local $SIG{__WARN__} = sub { push @warnings, @_ };
  $entries = CSS::Sass::parse_hrx("<=> a\nx\n<=> a\ny\n<=> a\nz");
  is_deeply($entries, { a => 'z' }, 'last duplicate wins');
  is(scalar @warnings, 2, 'each duplicate emits a warning');
  like($warnings[0], qr/HRX duplicate path 'a' at byte \d+; last entry wins/, 'warning names path and offset');
}
for my $invalid ("<=> ../escape\nx", "<=> a\nx\n<=> a/b\ny", "<=> a\n\xff") {
  my $ok = eval { CSS::Sass::parse_hrx($invalid); 1 };
  ok(!$ok, 'rejects invalid archive');
  like($@, qr/HRX parse error at byte \d+:/, 'reports error and offset');
}
my $files = { 'dir/a' => "<===> collision\n\0bytes\n", 'empty' => '' };
is_deeply(CSS::Sass::parse_hrx(CSS::Sass::serialize_hrx($files)), $files, 'serialize and parse file bytes');
is_deeply(CSS::Sass::parse_hrx(CSS::Sass::serialize_hrx({ dir => undef, 'dir/a' => 'x' })),
  { 'dir/a' => 'x' }, 'directory entries are accepted');
for my $invalid ({ '../escape' => 'x' }, { "nul\0name" => 'x' }, { bad => "\xff" }, { a => 'x', 'a/b' => 'y' }) {
  ok(!eval { CSS::Sass::serialize_hrx($invalid); 1 }, 'serialize rejects invalid entries');
}
done_testing;
