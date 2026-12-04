use strict;
use warnings;
use Test::More;
use CSS::Sass;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Path qw(make_path);
use File::Spec::Functions qw(catdir catfile);
use File::Temp qw(tempdir tempfile);
use IPC::Open3;
use TAP::Parser;

my $root = tempdir(CLEANUP => 1);
my $spec_root = catdir($root, 'spec');
make_path($spec_root);
my $runner = abs_path(catfile(dirname(__FILE__), '99_sass_specs.t'));

sub write_file {
	my ($path, $contents) = @_;
	open my $fh, '>:raw', $path or die "Cannot create $path: $!";
	print {$fh} $contents or die "Cannot write $path: $!";
	close $fh or die "Cannot close $path: $!";
}

sub fixture {
	my ($name, $source) = @_;
	my $dir = catdir($spec_root, $name);
	make_path($dir);
	write_file(catfile($dir, 'input.scss'), $source);
	my $compiler = CSS::Sass->new(
		working_directory => abs_path($dir),
		include_paths => [abs_path($spec_root)],
		logger_unicode => 0, logger_color => 0, dont_die => 1,
	);
	my ($css, $stats) = $compiler->compile_file('input.scss');
	return ($dir, $stats->{stderr_string} // '', $stats->{error_formatted} // '');
}

my ($dir, $warnings, $error) = fixture('multiline',
	'@use "sass:color"; $value: color.alpha(red); @warn "message includes Error: text"; @warn "second warning"; @error "failure";');
like($warnings, qr/Suggestion:\n\n.*color.channel/s, 'control emits a multiline warning with blank lines');
like($warnings, qr/message includes Error: text/, 'control warning contains an embedded Error:');
like($warnings, qr/WARNING: second warning/, 'control emits another warning');
like($error, qr/^Error:/, 'control exposes a separate formatted error');
my $complete = $warnings . $error;
$complete =~ s/\n/\r\n/g;
write_file(catfile($dir, 'error'), $complete);

($dir, $warnings, $error) = fixture('no_warning', '@error "failure";');
write_file(catfile($dir, 'error'), $error);

($dir, $warnings, $error) = fixture('missing_warning', '@error "failure";');
write_file(catfile($dir, 'error'), "WARNING: expected but absent\n\n" . $error);

($dir, $warnings, $error) = fixture('unexpected_warning', '@warn "unexpected"; @error "failure";');
write_file(catfile($dir, 'error'), $error);

($dir, $warnings, $error) = fixture('changed_warning', '@warn "actual warning"; @error "failure";');
$warnings =~ s/actual warning/expected warning/ or die 'Missing control warning';
write_file(catfile($dir, 'error'), $warnings . $error);

($dir, $warnings, $error) = fixture('warning_todo', '@warn "unexpected"; @error "failure";');
write_file(catfile($dir, 'error'), $error);
write_file(catfile($dir, 'options.yml'), ":warning_todo: [libsass]\n");

($dir, $warnings, $error) = fixture('todo_wrong_error', '@warn "unexpected"; @error "actual failure";');
$error =~ s/actual failure/expected failure/g or die 'Missing control error';
write_file(catfile($dir, 'error'), $error);
write_file(catfile($dir, 'options.yml'), ":warning_todo: [libsass]\n");

($dir, $warnings, $error) = fixture('empty_error_success', '');
write_file(catfile($dir, 'error'), '');
write_file(catfile($dir, 'options.yml'), ":warning_todo: [libsass]\n");

($dir, $warnings, $error) = fixture('unexpected_success', '@error "failure";');
write_file(catfile($dir, 'error'), $error);
write_file(catfile($dir, 'input.scss'), '');

($dir, $warnings, $error) = fixture('empty_error_failure', '@error "failure";');
write_file(catfile($dir, 'error'), '');

($dir, $warnings, $error) = fixture('unexpected_failure', '@error "failure";');
write_file(catfile($dir, 'output.css'), '');

($dir, $warnings, $error) = fixture('error_override', '@error "failure";');
write_file(catfile($dir, 'output.css'), '');
write_file(catfile($dir, 'error-libsass'), $error);

($dir, $warnings, $error) = fixture('output_override', '');
write_file(catfile($dir, 'output-libsass.css'), '');
write_file(catfile($dir, 'error'), '');

($dir, $warnings, $error) = fixture('success_warning', '@warn "expected warning";');
write_file(catfile($dir, 'output.css'), '');
write_file(catfile($dir, 'warning'), $warnings);

sub run_runner {
	my ($filter) = @_;
	local $ENV{SASS_SPEC_PATH} = $root;
	local $ENV{SASS_SPEC_UNPACK} = 'every-run';
	my ($stderr) = tempfile(DIR => $root);
	my $pid = open3(undef, my $stdout, '>&' . fileno($stderr),
		$^X, (map { "-I$_" } grep { !ref($_) } @INC), $runner,
		defined($filter) ? ($filter) : ());
	my $output = do { local $/; <$stdout> };
	close $stdout;
	waitpid($pid, 0);
	my $status = $?;
	seek($stderr, 0, 0) or die "Cannot rewind diagnostics: $!";
	my $diagnostics = do { local $/; <$stderr> };
	return ($status, $output, $diagnostics);
}

my ($status, $output, $diagnostics) = run_runner();
isnt($status, 0, 'runner rejects intentionally mismatched fixtures');
my $tap = TAP::Parser->new({tap => $output});
my @failed;
while (my $result = $tap->next) {
	push @failed, $result->description if $result->is_test && !$result->is_ok;
}
is($tap->tests_run, 56, 'four assertions run for each of fourteen fixtures');
is_deeply([sort @failed], [sort map {
	my ($kind, $name) = @$_;
	'- ' . $kind . ': ' . catfile($spec_root, $name, 'input.scss')
} (
	['Warnings', 'missing_warning'],
	['Warnings', 'unexpected_warning'],
	['Warnings', 'changed_warning'],
	['Errors', 'todo_wrong_error'],
	['Status', 'empty_error_success'],
	['Status', 'unexpected_success'],
	['Errors', 'unexpected_success'],
	['Errors', 'empty_error_failure'],
	['Status', 'unexpected_failure'],
	['Errors', 'unexpected_failure'],
)], 'only intended warning, error, and status mismatches fail') or diag($diagnostics, $output);

($dir, $warnings, $error) = fixture('malformed', '@error "failure";');
write_file(catfile($dir, 'error'), "WARNING: no error header\n");
($status, $output, $diagnostics) = run_runner('malformed');
isnt($status, 0, 'nonempty malformed error fixture fails');
like($diagnostics, qr/Expected error fixture has no column-zero Error: line:/,
	'malformed fixture reports an explicit diagnostic');

done_testing;
