use strict;
use warnings;
use utf8;
use Test::More;
use File::Temp qw(tempdir);
use CSS::Sass qw(sass_compile SASS_STYLE_EXPANDED SASS_STYLE_COMPACT SASS_STYLE_COMPRESSED);

sub css_is {
	my ($source, $expected, $name, %options) = @_;
	my ($css, $error) = sass_compile(
		$source, output_style => SASS_STYLE_EXPANDED, precision => 10, %options
	);
	is($error, undef, "$name compiles");
	is($css, $expected, $name);
}

my ($import_css, $import_error) = sass_compile(
	'@import "virtual";',
	importer => sub { return [['virtual.scss', '', '', 'importer declined the source']] }
);
is($import_css, undef, 'custom import error does not produce CSS');
like($import_error, qr/importer declined the source/, 'custom import error survives ownership transfer');

my ($fn_css, $fn_error) = sass_compile('a { b: boom(); }',
	functions => { 'boom()' => sub { die "kaboom\n" } });
is($fn_css, undef, 'dying custom function does not produce CSS');
like($fn_error, qr/Perl sub died with message: kaboom/, 'dying custom function reports its message');

my $number_css = sass_compile('a { b: fiver(); }',
	functions => { 'fiver()' => sub { return CSS::Sass::Value::Number->new(5, 'px') } });
like($number_css, qr/b: 5px;/, 'number with unit is returned from custom function');

my $list_css = sass_compile('a { b: pair(); c: nested(); }', functions => {
	'pair()' => sub { return [ 1, 'x', 3 ] },
	'nested()' => sub { return bless([ [ 1, 2 ], 'y' ], 'CSS::Sass::Value::List::Space') },
});
like($list_css, qr/b: 1, "x", 3;/, 'perl array returned from custom function becomes a comma list');
like($list_css, qr/c: 1, 2 "y";/, 'blessed perl array becomes a space list with nested items');

my (undef, undef, $failed) = sass_compile('a { b: ; }');
like($failed->{error_css}, qr/Error/, 'error css survives releasing the native copy');
like($failed->{error_json}, qr/"formatted"/, 'error json survives releasing the native copy');

my $scheduled_output = 'a, b { x: 1; y: 2; } c { z: 3; }';
css_is($scheduled_output, <<'CSS', 'expanded output flushes pending whitespace and delimiters');
a, b {
  x: 1;
  y: 2;
}

c {
  z: 3;
}
CSS
css_is($scheduled_output, <<'CSS', 'compact output flushes pending whitespace and delimiters', output_style => SASS_STYLE_COMPACT);
a, b { x: 1; y: 2; }

c { z: 3; }
CSS
css_is($scheduled_output, "a,b{x:1;y:2}c{z:3}\n",
	'compressed output flushes pending delimiters without optional whitespace',
	output_style => SASS_STYLE_COMPRESSED);

css_is(<<'SCSS', <<'CSS', 'identifier scanning preserves Unicode, escapes and unit subtraction');
$long-name_123: 2;
$naïve: 3;
$escape\64-name: 5;
.mixed-α\62 eta {
  long-property_123: $long-name_123;
  nonascii: $naïve;
  escaped: $escape\64-name;
  subtract: 12px-3px;
  custom: --long-name_123;
}
SCSS
@charset "UTF-8";
.mixed-αbeta {
  long-property_123: 2;
  nonascii: 3;
  escaped: 5;
  subtract: 9px;
  custom: --long-name_123;
}
CSS

my ($identifier_css, $identifier_error) = sass_compile(
	".mixed-α\\62 eta {\n  long-property_123: (1px + );\n}\n"
);
like($identifier_error, qr{stream://stdin 2:29\s+root stylesheet}, 'identifier scanning preserves later error positions');

css_is(<<'SCSS', <<'CSS', 'string index borrows inputs and counts Unicode code points');
@use "sass:string";
a {
  found: string.index("long-αβγ-string-with-a-long-suffix", "string-with-a-long-suffix");
  absent: inspect(string.index("long-αβγ-string-with-a-long-suffix", "missing"));
  empty: string.index("αβ", "");
}
SCSS
a {
  found: 10;
  absent: null;
  empty: 1;
}
CSS

css_is(<<'SCSS', <<'CSS', 'selector buffers preserve sigils, initial escapes and custom identifiers');
%\31 long-placeholder-name { from: placeholder; }
.\31 long-class-name, #\31 long-id-name, .--long-custom-name {
  text: "escaped\000041";
  url: url(long-directory-name/long-file-name.png);
}
.target { @extend %\31 long-placeholder-name; }
SCSS
.target {
  from: placeholder;
}

.\31 long-class-name, #\31 long-id-name, .--long-custom-name {
  text: "escapedA";
  url: url(long-directory-name/long-file-name.png);
}
CSS

my (undef, $missing_identifier_error) = sass_compile('. { value: x; }');
like($missing_identifier_error, qr{stream://stdin 1:2\s+root stylesheet},
	'prefilled selector buffer preserves missing-identifier error position');

my $parser_edges = <<'SCSS';
$part: xyz;
.test-#{$part}-after {
  custom-#{$part}-naïve\62 eta: "before text #{$part} after α \26  end";
  text: "one # two\\three\"four #{$part} five";
  // comment with tabs and Unicode café
  // another comment
  after: true;
}
SCSS
my $parser_edges_css = <<'CSS';
@charset "UTF-8";
.test-xyz-after {
  custom-xyz-naïvebeta: "before text xyz after α & end";
  text: 'one # two\\three"four xyz five';
  after: true;
}
CSS
$parser_edges =~ s/comment with tabs/comment\twith tabs/;
css_is($parser_edges, $parser_edges_css, 'interpolated identifiers and strings preserve escapes and Unicode');
$parser_edges =~ s/\n/\r\n/g;
css_is($parser_edges, $parser_edges_css, 'comments and interpolation preserve CRLF handling');
$parser_edges =~ s/\r\n/\r/g;
css_is($parser_edges, $parser_edges_css, 'comments and interpolation preserve CR handling');

my (undef, $comment_error) = sass_compile(
	"// long comment text   \r\n// another comment\r\na { long-property: (1px + ); }\n"
);
like($comment_error, qr{stream://stdin 3:27\s+root stylesheet}, 'comment scanning preserves later error positions');

my (undef, $string_error) = sass_compile('a {x: "long text # item"; y: (1px + );}');
like($string_error, qr{stream://stdin 1:37\s+root stylesheet}, 'string scanning preserves later error positions');

my $string_serialization = <<'SCSS';
@use "sass:string";
a {
  unquoted: string.unquote("ascii PUA_BMPa PUA_SUPPLEMENTARYf α end");
  quoted: "ascii PUA_BMPa PUA_SUPPLEMENTARYf α end";
  escaped: "a\22 b\5c c";
}
SCSS
my $bmp = chr(0xe000);
my $supplementary = chr(0xf0000);
$string_serialization =~ s/PUA_BMP/$bmp/g;
$string_serialization =~ s/PUA_SUPPLEMENTARY/$supplementary/g;
css_is($string_serialization, <<'CSS', 'string serialization preserves private-use escaping');
@charset "UTF-8";
a {
  unquoted: ascii \e000 a \f0000 f α end;
  quoted: "ascii \e000 a \f0000 f α end";
  escaped: 'a"b\\c';
}
CSS
my ($compressed_strings, $compressed_error) = sass_compile(
	$string_serialization, output_style => SASS_STYLE_COMPRESSED, precision => 10
);
is($compressed_error, undef, 'compressed strings compile');
is($compressed_strings,
	"\x{feff}a{unquoted:ascii ${bmp}a ${supplementary}f α end;quoted:\"ascii ${bmp}a ${supplementary}f α end\";escaped:'a\"b\\\\c'}\n",
	'compressed strings preserve private-use characters and ASCII escapes');

my $unquoted_expected = <<'CSS';
@charset "UTF-8";
a {
  plain: alpha   beta;
  tab: alphaTABbeta;
  newline: alpha beta;
  carriage: alphaCRbeta;
  unicode: café;
}
CSS
$unquoted_expected =~ s/TAB/\t/;
$unquoted_expected =~ s/CR/\r/;
css_is(<<'SCSS', $unquoted_expected, 'unquoted strings preserve ASCII whitespace and Unicode');
@use "sass:string";
a {
  plain: string.unquote("alpha   beta");
  empty: string.unquote("");
  tab: string.unquote("alpha\9 beta");
  newline: string.unquote("alpha\a    beta");
  carriage: string.unquote("alpha\d beta");
  unicode: string.unquote("café");
}
SCSS

css_is("  \t\r\n/* comment */\r\n\t  a  { \t\r\n b: c;\r\n }\n", <<'CSS', 'whitespace runs preserve comments and CRLF');
/* comment */
a {
  b: c;
}
CSS

css_is(<<'SCSS', <<'CSS', 'lookbehind distinguishes negative list items from subtraction');
a {
  negative-list: 0 -2px;
  fractional-list: 1em -.125em;
  string-list: inset -2px;
  subtraction: 12px-3px;
  spaced-subtraction: 12px - 3px;
}
SCSS
a {
  negative-list: 0 -2px;
  fractional-list: 1em -0.125em;
  string-list: inset -2px;
  subtraction: 9px;
  spaced-subtraction: 9px;
}
CSS

my (undef, $whitespace_error) = sass_compile(" \t\r\n  a {\t foo: (1px + ); }");
like($whitespace_error, qr{stream://stdin 2:20\s+root stylesheet}, 'whitespace runs preserve later error positions');

css_is(<<'SCSS', <<'CSS', 'each iteration snapshots maps and lists before mutation');
@use "sass:map";
@use "sass:list";
$m: (a: 1, b: 2, c: 3);
@each $k, $v in $m {
  .map-#{$k} { v: $v }
  $m: map.remove($m, $k) !global;
}
$items: (a, b, c);
@each $item in $items {
  .list-#{$item} { v: $item }
  $items: list.append($items, x) !global;
}
SCSS
.map-a {
  v: 1;
}

.map-b {
  v: 2;
}

.map-c {
  v: 3;
}

.list-a {
  v: a;
}

.list-b {
  v: b;
}

.list-c {
  v: c;
}
CSS

my (undef, $duplicate_map_error) = sass_compile(
	'@function fail() { @error "value evaluated"; } a { x: (a: 1, a: fail()); }'
);
like($duplicate_map_error, qr/Duplicate key/, 'duplicate map key is detected');
unlike($duplicate_map_error, qr/^Error: value evaluated/m, 'duplicate map value is not evaluated');

css_is(<<'SCSS', <<'CSS', 'map keys retain their values when value evaluation changes a variable');
@use "sass:list";
@use "sass:meta";
$key: (a, b);
@function mutate-key() {
  $key: list.append($key, c) !global;
  @return 1;
}
.out {
  result: meta.inspect(($key: mutate-key()));
  after: meta.inspect($key);
}
SCSS
.out {
  result: ((a, b): 1);
  after: a, b, c;
}
CSS

css_is(<<'SCSS', <<'CSS', 'variable references follow changing loop scope');
$b: 10;
@for $i from 1 through 3 {
  .step-#{$i} { value: $b; }
  $b: $i;
}
.after { value: $b; }
SCSS
.step-1 {
  value: 10;
}

.step-2 {
  value: 1;
}

.step-3 {
  value: 2;
}

.after {
  value: 3;
}
CSS

css_is(<<'SCSS', <<'CSS', 'empty calls preserve defaults and nonempty arguments are evaluated');
@use "sass:list";
$trace: "";
@function next() {
  $trace: $trace + x !global;
  @return 7;
}
@function zero() { @return ok; }
@function capture($first: fallback, $rest...) {
  @return $first list.length($rest);
}
@mixin defaults($value: mixed) { mixin: $value; }
.test {
  plain: zero();
  defaults: capture();
  named: capture($first: next());
  spread: capture((one, two, three)...);
  trace: $trace;
  @include defaults();
}
SCSS
.test {
  plain: ok;
  defaults: fallback 0;
  named: 7 0;
  spread: one 2;
  trace: "x";
  mixin: mixed;
}
CSS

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

css_is(<<'SCSS', <<'CSS', 'number operations preserve units and slash values');
@use "sass:math";
@use "sass:meta";
$slash: 12px / 4;
.number {
  unitless: 2 + 3;
  unit: 4px * 2;
  convert: 1in + 2.54cm;
  quotient: math.div(4px, 2px);
  complex: meta.inspect(math.div(4px, 2s));
  modulo: 7px % 4px;
  slash: $slash;
  calculated: $slash + 2px;
}
SCSS
.number {
  unitless: 5;
  unit: 8px;
  convert: 2in;
  quotient: 2;
  complex: calc(2px / 1s);
  modulo: 3px;
  slash: 3px;
  calculated: 5px;
}
CSS

my (undef, $unit_error) = sass_compile('a { value: 1px + 1s; }');
like($unit_error, qr/1px and 1s have incompatible units/, 'number operations preserve incompatible-unit errors');
like($unit_error, qr{stream://stdin 1:18\s+root stylesheet}, 'unit errors preserve operand positions');

css_is(<<'SCSS', <<'CSS', 'numeric scanning preserves whole-token rounding and unit boundaries');
@use "sass:meta";
a {
  integer: meta.inspect(123456789012345678);
  fraction: meta.inspect(1.23456789012345678);
  exponent: meta.inspect(1.23456789012345678e17);
  negative-exponent: meta.inspect(1.23456789012345678e-4);
  leading-dot: .125e+2px;
  percent: -1.25e1%;
  exponent-like-unit: 1em;
  subtraction: 1px-2px;
}
SCSS
a {
  integer: 123456789012345680;
  fraction: 1.2345678901234567;
  exponent: 123456789012345680;
  negative-exponent: 0.00012345678901234567;
  leading-dot: 12.5px;
  percent: -12.5%;
  exponent-like-unit: 1em;
  subtraction: -1px;
}
CSS

for my $case (['1e+', 15], ['.e2', 13], ['12345e+', 19]) {
	my ($literal, $column) = @$case;
	my (undef, $error) = sass_compile("a { value: $literal; }");
	like($error, qr/Expected digit\./, "malformed number $literal preserves its diagnostic");
	like($error, qr{stream://stdin 1:$column\s+root stylesheet}, "malformed number $literal preserves its position");
}

my (undef, $numeric_crlf_error) = sass_compile("a {\r\n  value: 12345.6789e+;\r\n}");
like($numeric_crlf_error, qr/Expected digit\./, 'multi-digit number preserves its CRLF diagnostic');
like($numeric_crlf_error, qr{stream://stdin 2:22\s+root stylesheet}, 'multi-digit number preserves its CRLF position');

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

css_is(<<'SCSS', <<'CSS', 'multiline extender line breaks survive unification');
%control {
  &:focus, &:hover { x: y; }
}
.a, .b,
.c, .d { @extend %control; }
.e { @extend %control; }
SCSS
.e:focus, .a:focus, .b:focus,
.c:focus, .d:focus, .e:hover, .a:hover, .b:hover,
.c:hover, .d:hover {
  x: y;
}
CSS

css_is(<<'SCSS', <<'CSS', 'line breaks do not leak through a reused extender');
h2,
h1 { x: y; }
h1 { z: w; }
.h1 { @extend h1; }
SCSS
h2,
h1,
.h1 {
  x: y;
}

h1, .h1 {
  z: w;
}
CSS

css_is(<<'SCSS', <<'CSS', 'selector extension keeps distinct pseudo arguments and removes duplicates');
@use "sass:selector";
.test {
  result: selector.extend(".one .one", ".one", ".a:not(.x), .a:not(.y), .a:not(.x), .c");
}
SCSS
.test {
  result: .one .one, .a:not(.x) .one, .a:not(.y) .one, .c .one, .one .a:not(.x), .a:not(.x) .a:not(.x), .a:not(.y) .a:not(.x), .c .a:not(.x), .one .a:not(.y), .a:not(.x) .a:not(.y), .a:not(.y) .a:not(.y), .c .a:not(.y), .one .c, .a:not(.x) .c, .a:not(.y) .c, .c .c;
}
CSS

my $large_extension = <<'SCSS';
.target { color: red; }
.target:not(.blocked) { color: blue; }
@for $i from 1 through 260 {
  .extension-#{$i} { @extend .target; }
}
.after { @extend .extension-1; }
SCSS
my @large_selectors = ('.target', (map { ".extension-$_" } reverse 1 .. 260), '.after');
my $large_plain = join(', ', @large_selectors);
my $large_pseudo = join(', ', map { "$_:not(.blocked)" } @large_selectors);
css_is($large_extension,
	"$large_plain {\n  color: red;\n}\n\n$large_pseudo {\n  color: blue;\n}\n",
	'large extension lists preserve order, pseudos and late targets');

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

sub fixture {
	my ($name, $contents) = @_;
	open my $fh, '>', "$dir/_$name.scss" or die "open $name: $!";
	print {$fh} $contents or die "write $name: $!";
	close $fh or die "close $name: $!";
}

fixture('extend-base', '.target { value: one; } .other { value: two; }');
fixture('extend-first', '@use "extend-base"; .same { @extend .target; } .first { @extend .other; }');
fixture('extend-second', '@use "extend-base"; .same { @extend .target !optional; } .second { @extend .other; }');
css_is('@use "extend-first"; @use "extend-second";', <<'CSS', 'overlapping module extensions merge and retain ordering', include_paths => [$dir]);
.target, .same {
  value: one;
}

.other, .second, .first {
  value: two;
}
CSS

fixture('global', <<'SCSS');
@use "sass:list";
$items: () !default;
@mixin add($name) {
  @if not list.index($items, $name) {
    $items: list.append($items, $name) !global;
  }
}
@mixin create() { $created: module !global; }
@include add(a);
SCSS

css_is(<<'SCSS', <<'CSS', 'global assignment reads and updates its own module', include_paths => [$dir]);
$items: root;
@use "sass:list";
@use "global";
@include global.add(b);
@include global.create();
a { module: list.length(global.$items); root: $items; created: global.$created; }
SCSS
a {
  module: 2;
  root: root;
  created: module;
}
CSS

fixture('target', <<'SCSS');
$hidden: original !default;
$visible: original !default;
.configured { hidden: $hidden; visible: $visible; }
SCSS
fixture('hide-config', '@forward "target" hide $hidden with ($hidden: configured);');
fixture('show-config', '@forward "target" show $visible with ($hidden: configured);');
fixture('guarded-config', '@forward "target" with ($visible: fallback !default);');
fixture('null-config', '@forward "target" hide $hidden with ($hidden: null);');

for my $rule ('hide-config', 'show-config') {
	css_is("\@use \"$rule\";", <<'CSS', "$rule configures an unexposed variable", include_paths => [$dir]);
.configured {
  hidden: configured;
  visible: original;
}
CSS
}

css_is('@use "guarded-config" with ($visible: outer);', <<'CSS', 'outer configuration overrides guarded forward default', include_paths => [$dir]);
.configured {
  hidden: original;
  visible: outer;
}
CSS

css_is('@use "null-config";', <<'CSS', 'null forward configuration uses module default', include_paths => [$dir]);
.configured {
  hidden: original;
  visible: original;
}
CSS

fixture('base', <<'SCSS');
$visible: yes;
$hidden: no;
@function pick() { @return yes; }
@function hidden() { @return no; }
@mixin emit() { selected: yes; }
@mixin hidden() { selected: no; }
SCSS
fixture('middle', '@forward "base";');
fixture('nested', '@forward "middle" as pre-* show $pre-visible, pre-pick, pre-emit;');

fixture('long-forward-base', <<'SCSS');
$long_forwarded_variable_name: shared;
@function long_forwarded_function_name() { @return shared; }
@mixin long_forwarded_mixin_name() { selected: shared; }
SCSS
fixture('long-forward-left', '@forward "long-forward-base";');
fixture('long-forward-right', '@forward "long-forward-base";');
fixture('long-forward-diamond', '@forward "long-forward-left"; @forward "long-forward-right";');
css_is(<<'SCSS', <<'CSS', 'unprefixed diamond forwards retain long normalized member names', include_paths => [$dir]);
@use "long-forward-diamond" as shared;
a {
  variable: shared.$long-forwarded-variable-name;
  function: shared.long-forwarded-function-name();
  @include shared.long-forwarded-mixin-name();
}
SCSS
a {
  variable: shared;
  function: shared;
  selected: shared;
}
CSS

css_is(<<'SCSS', <<'CSS', 'nested forwards apply prefix and filters to inherited members', include_paths => [$dir]);
@use "sass:map";
@use "sass:meta";
@use "nested";
a {
  visible: nested.$pre-visible;
  value: nested.pre-pick();
  @include nested.pre-emit();
  hidden-var: map.has-key(meta.module-variables("nested"), "pre-hidden");
  hidden-fn: map.has-key(meta.module-functions("nested"), "pre-hidden");
  hidden-mixin: map.has-key(meta.module-mixins("nested"), "pre-hidden");
}
SCSS
a {
  visible: yes;
  value: yes;
  selected: yes;
  hidden-var: false;
  hidden-fn: false;
  hidden-mixin: false;
}
CSS

fixture('import-forward', '@forward "base" as pre-*;');
css_is(<<'SCSS', <<'CSS', 'global assignment after a filtered import forward', include_paths => [$dir]);
@import "import-forward";
@mixin set() { $created: 1 !global; }
@include set();
x { value: $created; }
SCSS
x {
  value: 1;
}
CSS

fixture('invalid-config', '@forward "target" hide $hidden with ($missing: value);');
my ($invalid_css, $invalid_error) = sass_compile(
	'@use "invalid-config";', include_paths => [$dir]
);
like($invalid_error, qr/\$missing was not declared with !default/, 'invalid hidden-forward configuration still fails');

fixture('hidden-guarded', '@forward "target" hide $hidden with ($hidden: fallback !default);');
my ($hidden_css, $hidden_error) = sass_compile(
	'@use "hidden-guarded" with ($hidden: outer);', include_paths => [$dir]
);
like($hidden_error, qr/\$hidden was not declared with !default/, 'hidden member does not accept outer configuration');

fixture('other', '@mixin emit() { selected: other; }');
fixture('conflict', '@forward "middle"; @forward "other";');
my ($conflict_css, $conflict_error) = sass_compile(
	'@use "conflict";', include_paths => [$dir]
);
like($conflict_error, qr/Two forwarded modules both define a mixin named emit/, 'nested forward conflicts are not silently ignored');

fixture('star-dep', '$token: 1;');
fixture('star-assign', '@use "star-dep" as *; $token: 2;');
fixture('star-forward', '@forward "star-dep"; @forward "star-assign";');
css_is('@use "star-forward"; x { value: star-forward.$token; }', <<'CSS', 'star-import assignment does not create a conflicting forwarded member', include_paths => [$dir]);
x {
  value: 2;
}
CSS

done_testing();
