#!/usr/bin/perl
# -*- perl -*-

use strict;
use warnings;
use File::Basename;
use File::Spec::Functions;
use File::Path qw(make_path);
use YAML::XS;

our $spath;

BEGIN { $spath = "t/sass-spec"; }

################################################################################
package Archive::HRX;
################################################################################

sub new {
	my $path = $_[1];
	my $hrx = bless {}, $_[0];
	my $data = main::read_file($path);
	if ($data =~ m/^[^<]*?(<=+>)/) {
		my $boundary = $1;
		while ($data =~ s/^\s*$boundary[ \f\t]*//s) {
			if ($data =~ s/^([^\r\n]+)\r?\n(.*?)(?=$boundary|\z)//s) {
				my $fname = main::catfile($1);
				if (exists $hrx->{$fname}) {
					warn "Overwriting ", $path, " => ", $fname, "\n";
				}
				$hrx->{$fname} = $2;
			}
			elsif ($data =~ s/^\r?\n(.*?)(?=$boundary|\z)//s) {}
			else { die "No HRX file block found\n"; }
		}
		# Error if data has not been parsed completely (be strict)
		die "HRX file not completely parsed '$data'\n" if ($data ne "");
	} else {
		die "HRX must start with boundary '$data'\n";
	}
	return $hrx;
}

################################################################################
package DIR;
################################################################################

sub new
{
	my $pkg = $_[0];
	my $root = $_[1];
	my $parent = $_[2];
	my $opt = $_[3] || {};
	return bless {
		root => $root,
		parent => $parent,
		wtodo => $opt->{wtodo},
		todo => $opt->{todo},
		style => $opt->{style},
		prec => $opt->{prec},
		start => $opt->{start},
		end => $opt->{end},
	}, $pkg;
}

sub query
{
	# check if we found the option
	if (defined $_[0]->{$_[1]}) {
		return $_[0]->{$_[1]};
	}
	# otherwise dispatch to parent
	if (defined $_[0]->{parent}) {
		return $_[0]->{parent}->query($_[1]);
	}
	# or not found
	return undef;
}

################################################################################
package SPEC;
################################################################################

use CSS::Sass;
use Cwd qw(getcwd);
use Cwd qw(abs_path);
use Carp qw(croak);
use File::Basename;
use File::Spec::Functions;

my $cwd = getcwd;
my $cwd_win = $cwd;
my $cwd_nix = $cwd;
$cwd_win =~ s/[\/\\]/\\/g;
$cwd_nix =~ s/[\/\\]/\//g;

# everything is normalized
sub normalize_output {
	my ($data) = @_;
	eval { # Ignore invalid UTF-8 fixtures.
		$data =~ s/\r\n/\n/g;
		$data =~ s/\n+\z//;
		$data =~ s/[^\n]+(\d+) DEBUG: /$1: DEBUG: /g;
		$data =~ s/\/libsass-todo-issues\//\/libsass-issues\//g;
		$data =~ s/\/libsass-closed-issues\//\/libsass-issues\//g;
		$data =~ s/\Q$cwd_win\E[\/\\]t[\/\\]sass-spec[\/\\]/\/sass\//g;
		$data =~ s/\Q$cwd_nix\E[\/\\]t[\/\\]sass-spec[\/\\]/\/sass\//g;
	};
	return $data;
}

sub new
{
	my $pkg = $_[0];
	my $root = $_[1];
	my $file = $_[2];
	my $test = $_[3];
	return bless {
		root => $root,
		file => $file,
		test => $test,
	}, $pkg;
}

sub read_spec_file {
	my ($spec, @names) = @_;
	for my $name (@names) {
		my $path = catfile($spec->{root}->{root}, $name);
		next unless -f $path;
		open my $fh, "<:raw:utf8", $path or croak "Error opening <$path>: $!";
		binmode $fh;
		local $/ = undef;
		return join "", <$fh>;
	}
	return "";
}

sub stderr {
	my ($spec) = @_;
	my $stderr = read_spec_file($spec, "error-libsass", "error");
	$stderr =~ s/[^\n]+(\d+) DEBUG: [^\n]*//g;
	$stderr = normalize_output($stderr);
	$stderr =~ s/^(?:DEPRECATION )?WARNING(?:(?!Error)[^\n]+\n)*\n*//gm;
	utf8::decode($stderr);
	return $stderr;
}

sub stdmsg {
	my ($spec) = @_;
	my $warning = read_spec_file($spec, "warning-libsass", "warning");
	$warning = normalize_output($warning);
	if ($spec->{test}->{wtodo}) {
		$warning =~ s/^(?:DEPRECATION )?WARNING(?:[^\n]+\n)*\n*//gm;
	}
	utf8::decode($warning);
	return $warning;
}

sub expects_error {
	my ($spec) = @_;
	my $root = $spec->{root}->{root};
	# Implementation-specific expectations override generic expectations:
	# an expected LibSass error means output.css is for another compiler.
	return 0 if -f catfile($root, "output-libsass.css");
	return 1 if -f catfile($root, "error-libsass");
	return 0 if -f catfile($root, "output.css");
	return 1 if -f catfile($root, "error");
	return 0;
}

sub expected {
	my ($spec) = @_;
	return "" if expects_error($spec);
	return read_spec_file(
		$spec,
		"expected_output-libsass.css",
		"expected_output.css",
		"output-libsass.css",
		"output.css",
	);
}

sub normalize_result {
	my ($data) = @_;
	return "" unless defined $data;
	utf8::decode($data);
	return normalize_output($data);
}

sub expect { normalize_result($_[0]->expected) }
sub css { $_[0]->execute; normalize_result($_[0]->{css}) }
sub err { $_[0]->execute; normalize_result($_[0]->{err}) }
sub success { $_[0]->execute; return !$_[0]->{status}; }

sub msg {
	my ($spec) = @_;
	$spec->execute;
	my $message = normalize_result($spec->{msg});
	$message =~ s/^(?:DEPRECATION )?WARNING(?:[^\n]+\n)*\n*//gm
		if $spec->{test}->{wtodo};
	$message =~ s/^Error(?:[^\n]+\n)*\n*//gm;
	return $message;
}

sub execute
{

	my ($spec) = @_;

	# only execute each test once
	return if defined $spec->{css};
	return if defined $spec->{err};
	return if defined $spec->{status};

	# CSS::Sass options
	my %options = (
		'precision',
		$spec->query('prec'),
		'output_style',
		$spec->style,
		'logger_unicode', 0,
		'logger_color', 0,
		'include_paths',
		[abs_path("$spath/spec")],
		'working_directory',
		dirname($spec->{file}),
		'dont_die', 1
	);

	my $comp = CSS::Sass->new(%options);

	# call out to libsass to do the rendering
	my ($css, $stats) = $comp->compile_file(basename($spec->{file}));

	# store the results
	$spec->{css} = $css;
	$spec->{msg} = $stats->{"stderr_string"};
	$spec->{err} = $stats->{"error_formatted"};
	$spec->{status} = $stats->{"error_status"};

	# return the results
	return $css;

}

sub style
{
	my $style = $_[0]->query('style');
	$style = "expanded" unless defined $style;
	return SASS_STYLE_EXPANDED if $style =~ m/\Aexpanded\z/i;
	return SASS_STYLE_COMPRESSED if $style =~ m/\Acompressed\z/i;
	return SASS_STYLE_COMPACT if $style =~ m/\Acompact\z/i;
	return SASS_STYLE_NESTED if $style =~ m/\Anested\z/i;
	die "Invalid :output_style '$style'; expected expanded, compressed, nested, or compact\n";
}

sub file { shift->{file}; }
sub query { shift->{root}->query(@_); }

################################################################################
package main;
################################################################################
our $unpackOnce;

BEGIN {
	my $mode = $ENV{SASS_SPEC_UNPACK} // "every-run";
	$unpackOnce = $mode eq "once";
	$mode = "every-run" if $mode eq "";
	die "Invalid SASS_SPEC_UNPACK mode '$mode'; expected 'once' or 'every-run'\n"
		unless $mode eq "once" || $mode eq "every-run";
	my @args;
	for my $arg (@ARGV) {
		if ($arg eq "--unpack-once") {
			$unpackOnce = 1;
		}
		elsif ($arg eq "--unpack-every-run") {
			$unpackOnce = 0;
		}
		elsif ($arg eq "-h" || $arg eq "--help") {
			print "Usage: $0 [--unpack-once|--unpack-every-run] [spec-filter]\n";
			exit 0;
		}
		else {
			push @args, $arg;
		}
	}
	@ARGV = @args;
}
################################################################################

use Carp qw(croak);

use File::Spec::Functions qw(abs2rel);

# ********************************************************************
sub read_file($)
{
	local $/ = undef;
	open my $fh, "<:raw:utf8", $_[0] or
		croak "Error opening <", $_[0], ">: $!";
	binmode $fh; return join "", <$fh>;
}

# ********************************************************************
sub write_file($$)
{
	local $/ = undef;
	open my $fh, ">:raw:utf8", $_[0] or
		croak "Error opening <", $_[0], ">: $!";
	binmode $fh; return print $fh $_[1];
}

my %hrxfiles;

# ********************************************************************
sub unpack_hrx()
{
	return if $unpackOnce && -f "$spath/.unpacked";
	my @dirs = (["$spath/spec", new DIR]);
	# walk through all directories
	# no recursion for performance
	while (my $entry = shift(@dirs))
	{
		my ($dir, $parent) = @{$entry};
		my $test = new DIR($dir, $parent);
		opendir(my $dh, $dir) or die $!;
		while (my $ent = readdir($dh))
		{
			next if $ent eq ".";
			next if $ent eq "..";
			next if $ent =~ m/^\./;
			# create combined path
			my $path = catfile($dir, $ent);
			# go into subfolders
			if (-d $path) {
				push @dirs, [$path, $test];
			}
			elsif (-f $path && $path =~ m/\.hrx$/) {
				my $hrx = new Archive::HRX($path);
				foreach my $file (keys %{$hrx}) {
					next if $file eq ".";
					my $path = substr($path, 0, -4);
					my $fname = catfile($path, $file);
					my $root = dirname($fname);
					# warn "extracting $fname\n";
					$hrxfiles{$fname} = [$path, $hrx];
					make_path($root) unless -d $root;
					write_file($fname, $hrx->{$file}) unless -f $fname;
				}
			}
		}
		# close anyway
		closedir($dh);

	}
	# Mark that it was unpacked
	if ($unpackOnce) {
		write_file("$spath/.unpacked", '');
	}
}
# ********************************************************************
sub revert_hrx()
{
	return if $unpackOnce && -f "$spath/.unpacked";
	unlink "$spath/.unpacked" if -f "$spath/.unpacked";
	# use index to remove everything we created
	# first remove all files we created in one go
	foreach my $fname (keys %hrxfiles) {
		next unless -f $fname;
		next unless unlink $fname;
		# warn "removed $fname\n";
	}
	# then try to cleanup all empty directories
	foreach my $fname (keys %hrxfiles) {
		my ($hrxpath, $hrx) = @{$hrxfiles{$fname}};
		my $root = dirname($hrxpath);
		my $path = dirname($fname);
		while (-d $path) {
			last if $path eq ".";
			last if $path eq "..";
			last if $path eq $root;
			last unless rmdir($path);
			# warn "removed $path\n";
			$path = dirname($path);
		}
	}
}

# ********************************************************************
sub load_tests()
{
	my @specs; my $ignore = qr/huge|unicode\/report/;
	my $filter = qr/\Q$ARGV[0]\E/ if defined $ARGV[0];
	# initial spec test directory entry
	my $root = new DIR;
	$root->{start} = 0;
	$root->{end} = 999;
	$root->{prec} = 10;
	my @dirs = (["$spath/spec", $root]);
	# walk through all directories
	# no recursion for performance
	while (my $entry = shift(@dirs))
	{
		my ($dir, $parent) = @{$entry};
		my $test = new DIR($dir, $parent);
		if (-f catfile($dir, "options.yml")) {
			my $file = catfile($dir, "options.yml");
			my $yaml = YAML::XS::Load(read_file($file));
			$test->{prec} = $yaml->{':precision'};
			$test->{style} = $yaml->{':output_style'};
			$test->{start} = $yaml->{':start_version'};
			$test->{end} = $yaml->{':end_version'};
			$test->{ignore} = grep /libsass/i,
				@{$yaml->{':ignore_for'} || []};
			$test->{wtodo} = grep /libsass/i,
				@{$yaml->{':warning_todo'} || []};
			$test->{todo} = grep /libsass/i,
				@{$yaml->{':todo'} || []};
		}

		$test->{prec} = $parent->{prec} unless $test->{prec};
		$test->{style} = $parent->{style} unless $test->{style};
		$test->{start} = $parent->{start} unless $test->{start};
		$test->{end} = $parent->{end} unless $test->{end};
		$test->{ignore} = $parent->{ignore} unless $test->{ignore};
		$test->{wtodo} = $parent->{wtodo} unless $test->{wtodo};
		$test->{todo} = $parent->{todo} unless $test->{todo};

		my $sass = catfile($dir, "input.sass");
		my $scss = catfile($dir, "input.scss");
		# have spec test
		if (-e $scss) {
			if (!$ignore || !($scss =~ m/$ignore/)) {
				if (!$filter || ($scss =~ m/$filter/)) {
					push @specs, new SPEC($test, $scss, $test);
				}
			}
		}
		elsif (-e $sass) {
			if (!$ignore || !($sass =~ m/$ignore/)) {
				if (!$filter || ($sass =~ m/$filter/)) {
					push @specs, new SPEC($test, $sass, $test);
				}
			}
		}

		opendir(my $dh, $dir) or die $!;
		while (my $ent = readdir($dh))
		{
			next if $ent eq ".";
			next if $ent eq "..";
			next if $ent =~ m/^\./;
			# create combined path
			my $path = catfile($dir, $ent);
			# go into subfolders
			if (-d $path) {
				push @dirs, [$path, $test];
			}
		}
		# close anyway
		closedir($dh);
	}
	# unfiltered
	return @specs;
}

use vars qw(@tests @specs);
# specs must be loaded first
# before registering tests
BEGIN {
	unpack_hrx;
	@tests = load_tests;
	@specs = grep {
		! $_->query('todo') &&
		! $_->query('ignore') &&
		$_->query('start') <= 3.4
	} @tests;

}


END {
	revert_hrx;
}

# report todo tests
# die join("\n", map {
# 	$_->{root}->{root}
# } grep {
# 	$_->query('todo') &&
# 	! $_->query('ignore') &&
# 	$_->query('start') <= 3.4
# } @tests);

use Test::More tests => 3 * scalar @specs;
use Test::Differences;

warn "Found ", scalar(@specs), " spec tests (of ", scalar(@tests), ")\n";

# run tests after filtering
foreach my $spec (@specs)
{
	eq_or_diff ($spec->css, $spec->expect, "CSS: " . $spec->file);

	if (!$spec->success) {
		eq_or_diff ($spec->err, $spec->stderr, "Errors: " . $spec->file);
	} else {
		ok('Skip error case since we had css result');
	}

	if ($spec->query('wtodo')) {
		ok('Warning marked as todo for libsass');
	} elsif (!$spec->success) {
		# Error specs assert their complete stderr as the error result, which
		# already includes any warnings emitted before the error.
		ok('Skip warning check for error spec');
	} else {
		eq_or_diff ($spec->msg, $spec->stdmsg, "Warnings: " . $spec->file);
	}
}
