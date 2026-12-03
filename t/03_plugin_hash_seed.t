use strict;
use warnings;
use Test::More;
use CSS::Sass qw(sass_compile);
use CSS::Sass::Plugins qw(%plugins);
use IPC::Open3;
use Symbol qw(gensym);

if (@ARGV && $ARGV[0] eq '--plugin-seed-child') {
	my $initial_seed = $ENV{SASS_HASH_SEED};
	# Initialize the host's hashed state before entering any plugin.
	my ($css, $error) = sass_compile('a { host: map-get((answer: 42), answer) }');
	die $error || 'host lookup failed' unless defined($css) && $css =~ /host: 42/;
	for (1 .. 2) {
		($css, $error) = sass_compile(
			'a { value: sass_string_set_value(hello, world); type: sass_value_is_map((a: b)) }',
			plugin_paths => [$plugins{tests}]);
		die $error || 'plugin functions remained literal'
			unless defined($css) && $css =~ /value: world/ && $css =~ /type: true/;
	}
	($css, $error) = sass_compile('a { random: random(1000000000) }');
	die $error || 'random output missing' unless defined($css) && $css =~ /random: (\d+)/;
	my $random = $1;
	die 'plugin loading changed SASS_HASH_SEED'
		unless defined($initial_seed) ?
			defined($ENV{SASS_HASH_SEED}) && $initial_seed eq $ENV{SASS_HASH_SEED} :
			!defined($ENV{SASS_HASH_SEED});
	print "$random\n";
	exit 0;
}

plan skip_all => 'tests plugin is not installed' unless exists $plugins{tests};

sub run_child {
	my ($seed) = @_;
	local $ENV{SASS_HASH_SEED};
	if (defined $seed) { $ENV{SASS_HASH_SEED} = $seed; }
	else { delete $ENV{SASS_HASH_SEED}; }
	my $stderr = gensym;
	my $pid = open3(undef, my $stdout, $stderr,
		$^X, (map { "-I$_" } grep { !ref($_) } @INC), $0, '--plugin-seed-child');
	my $output = do { local $/; <$stdout> };
	my $errors = do { local $/; <$stderr> };
	waitpid($pid, 0);
	my $label = defined($seed) ? "SASS_HASH_SEED=$seed" : 'no seed override';
	is($?, 0, "host and plugin lookups work with $label") or diag($errors || $output);
	is($errors, '', "no plugin diagnostics with $label");
	like($output, qr/^\d+\r?\n\z/, "random result with $label");
	return $output;
}

run_child(undef);
my $first = run_child('12345');
is(run_child('12345'), $first, 'explicit seed reproduces the random sequence');
isnt(run_child('54321'), $first, 'a different explicit seed changes the random sequence');
run_child('0');
run_child('-1');
done_testing;
