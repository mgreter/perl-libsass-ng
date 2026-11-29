use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use CSS::Sass qw(sass_compile SASS_STYLE_EXPANDED);

sub css_is {
	my ($source, $expected, $name, %options) = @_;
	my ($css, $error) = sass_compile(
		$source, output_style => SASS_STYLE_EXPANDED, precision => 10, %options
	);
	is($error, undef, "$name compiles");
	is($css, $expected, $name);
}

css_is(<<'SCSS', <<'CSS', 'metadata only sees initialized declarations');
@use "sass:meta";
$outer: 1;
$null-var: null;
a {
  before: meta.variable-exists(outer);
  $outer: 2;
  after: meta.variable-exists(outer);
  null-value: meta.variable-exists(null-var);
  missing: meta.variable-exists(missing);
  f-before: meta.function-exists(later);
  m-before: meta.mixin-exists(later);
}
@function later() {@return 1}
@mixin later() {}
b {
  f-after: meta.function-exists(later);
  m-after: meta.mixin-exists(later);
}
SCSS
a {
  before: true;
  after: true;
  null-value: true;
  missing: false;
  f-before: false;
  m-before: false;
}

b {
  f-after: true;
  m-after: true;
}
CSS

css_is(<<'SCSS', <<'CSS', 'uninitialized callable slots do not hide outer definitions');
@use "sass:meta";
@mixin foo {}
@function foo() {@return 1}
a {
  mixin: meta.mixin-exists(foo);
  function: meta.function-exists(foo);
  @mixin foo {}
  @function foo() {@return 2}
}
SCSS
a {
  mixin: true;
  function: true;
}
CSS

css_is(<<'SCSS', <<'CSS', 'compatible units cancel in numerator order');
@use "sass:math";
@use "sass:meta";
a {
  a: math.div(1cm * 1in, 1in);
  b: math.div(3px * 4in, 1in);
  c: meta.inspect(math.div(1foo * 2bar, 1foo));
  d: meta.inspect(math.div(1in, 1cm * 1px));
}
SCSS
a {
  a: 0.3937007874in;
  b: 0.125in;
  c: 2bar;
  d: calc(2.54 / 1px);
}
CSS

css_is(<<'SCSS', <<'CSS', 'inspect preserves shortest full-precision values');
@use "sass:meta";
@use "sass:math";
a {
  one: meta.inspect(math.div(1, 3));
  complex: meta.inspect(math.div(1px * 1rad, 1in * 1ms * 1Hz));
  small: meta.inspect(0.000000000123);
  fuzzy: meta.inspect(0.000000000001);
  near: meta.inspect(1.00000000001);
  negzero: meta.inspect(-0);
  huge: meta.inspect(100000000000000000000);
  negative: meta.inspect(-0.25);
  integer: meta.inspect(123456789);
}
SCSS
a {
  one: 0.3333333333333333;
  complex: calc(0.010416666666666666rad / 1ms / 1Hz);
  small: 0.000000000123;
  fuzzy: 0;
  near: 1.00000000001;
  negzero: -0;
  huge: 100000000000000000000.0;
  negative: -0.25;
  integer: 123456789;
}
CSS

css_is(<<'SCSS', <<'CSS', 'extension preserves selector linebreaks through unification');
h1:lang(en) {foo: bar}
.bar {
  &:hover h3,
  h3 {@extend h1}
}
SCSS
h1:lang(en),
.bar h3:lang(en) {
  foo: bar;
}
CSS

css_is(<<'SCSS', <<'CSS', 'first selector inside pseudo has no leading linebreak');
.a:not(.thing) {x: y}
.b,
.c {&:not(.thing) {@extend .thing}}
SCSS
.a:not(.thing):not(.b:not(.thing)):not(.c:not(.thing)) {
  x: y;
}
CSS

my $dir = tempdir(CLEANUP => 1);
open my $import, '>', "$dir/_comment.scss" or die "open import: $!";
print {$import} "/* imported comment */\n" or die "write import: $!";
close $import or die "close import: $!";

css_is('@import "comment"; @import "example.css"; a {b: c}', <<'CSS', 'imported comment remains before a subsequent CSS import', include_paths => [$dir]);
/* imported comment */
@import "example.css";
a {
  b: c;
}
CSS

css_is('x {a: b} @import "comment"; @import "example.css";', <<'CSS', 'out-of-order imports still precede later comments', include_paths => [$dir]);
@import "example.css";
x {
  a: b;
}

/* imported comment */
CSS

done_testing();
