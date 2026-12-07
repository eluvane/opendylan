use strict;
use warnings;

use File::Spec::Functions qw(catfile);
use File::Temp qw(tempdir);
use FindBin qw($Bin);
use Test::More;

my $dir = tempdir(CLEANUP => 1);

sub timing_data {
    my ($name, @libraries) = @_;
    my $log = catfile($dir, "$name.log");
    my $data = catfile($dir, "$name.out");
    open my $log_file, '>', $log or die "Cannot open $log: $!";
    foreach my $library (@libraries) {
        my ($lib, $seconds, $lines, $allocation, $linking, $phases) = @$library;
        $linking //= ["Linking object files for library: $lib in $dir"];
        $phases //= ["  Updating sources - 100% $seconds 100% $allocation"];
        my $lpm = $seconds ? $lines * 60 / $seconds : 0;
        print {$log_file} map { "$_\n" } @$linking;
        print {$log_file} "Time taken per phase:\n",
            (map { "$_\n" } @$phases),
            "  Sum - 100% $seconds 100% $allocation\n",
            "  Compiled $lines lines at a rate of $lpm lines per minute.\n",
            " Heap Allocated 1 Total 2 Free 1\n";
    }
    close $log_file or die "Cannot close $log: $!";
    open my $output, '-|', $^X, "$Bin/compiler-timings.pl", '-o', $data, $log
        or die "Cannot run compiler-timings.pl: $!";
    my $messages = do { local $/; <$output> } || '';
    close $output or die "Cannot generate $data (status $?): $messages";
    return $data;
}

sub compare_reports {
    my ($name, @args) = @_;
    open my $output, '-|', $^X, "$Bin/compare-timings.pl", '-w', @args
        or die "Cannot run compare-timings.pl: $!";
    my $report = do { local $/; <$output> };
    ok(close($output), "$name exits successfully");
    return $report;
}

sub summary_rows {
    my ($report, $name) = @_;
    my @rows = grep { /^\Q$name\E[ \t]/ } split /\n/, $report;
    return [map { [ (split ' ', $_)[1..4] ] } @rows];
}

my $old = timing_data('old', ['shared-lib', 10, 600, 90],
    ['old-only', 50, 1000, 300, ['Linking object files of library: old-only in build']]);
my $new = timing_data('new', ['shared-lib', 20, 900, 180],
    ['new-only', 100, 2100, 600]);
my $other = timing_data('other', ['other-lib', 0, 0, 0]);

my $overlap = compare_reports('comparison with one common library', '-ep', $old, $new);
my ($summary, $phases) = split /^Summary of Phase data /m, $overlap, 2;
my @library_counts = ($summary =~ /\((\d+) libraries\)$/mg);
is_deeply(\@library_counts, [2, 2], 'each input counts its two libraries');
like($summary, qr/^Number of libraries in common: 1$/m,
    'the comparison counts one common library');
my $expected = [[10, 600, 3600, 90], [20, 900, 2700, 180], [100, 50, -25, 100]];
is_deeply(summary_rows($summary, 'CommonTotals'), $expected, 'common totals');
is_deeply(summary_rows($summary, 'CommonAverages'), $expected, 'common averages');
my @phase_averages = ($phases =~ /^CommonAverages\s+(\S+)/mg);
is_deeply(\@phase_averages, [10, 90, 20, 180, 100, 100], 'common phase averages');

my $identical = compare_reports('comparison with two common libraries', $old, $old);
like($identical, qr/^Number of libraries in common: 2$/m,
    'the comparison counts two common libraries');
is_deeply(summary_rows($identical, 'CommonAverages'),
    [[30, 800, 2400, 195], [30, 800, 2400, 195], [0, 0, 0, 0]],
    'averages divide by the number of common libraries');

my $disjoint = compare_reports('comparison with no common libraries', $old, $other);
like($disjoint, qr/^Number of libraries in common: 0$/m,
    'the comparison reports no common libraries');
unlike($disjoint, qr/^Common(?:Totals|Averages)[ \t]/m,
    'no common summary is printed for disjoint inputs');

my $zero = compare_reports('comparison with zero total time', $other, $other);
is_deeply(summary_rows($zero, 'CommonTotals'), [[(0) x 4], [(0) x 4], [(0) x 4]],
    'zero elapsed time gives zero aggregate LPM');

my $single = compare_reports('single-file report', $old);
like($single, qr/^  Number of libraries: 2$/m, 'single-file library count');
is_deeply(summary_rows($single, 'Totals'), [[60, 1600, 1600, 390]], 'single-file totals');
is_deeply(summary_rows($single, 'Averages'), [[30, 800, 2400, 195]], 'single-file averages');

subtest 'current compiler log library names' => sub {
    my $modern = timing_data('modern',
        ['new-only', 30, 1350, 30, ['Linking object files for library new-only']],
        ['shared-lib', 20, 900, 180, ['Linking object files for shared-lib']],
        ['shared-lib', 15, 675, 45, ['Linking object files for library shared-lib',
            'Linking object files for shared-lib']]);
    open my $data, '<', $modern or die "Cannot open $modern: $!";
    my $report = do { local $/; <$data> };
    close $data or die "Cannot close $modern: $!";
    my ($library_summary) = split /^per library per phase timing data:/m, $report;
    is_deeply(summary_rows($library_summary, 'new-only'), [[30, 1350, 2700, 30]],
        'library from the progress heading');
    is_deeply(summary_rows($library_summary, 'shared-lib'), [[20, 900, 2700, 180]],
        'library from the verbose progress line');
    is_deeply(summary_rows($library_summary, 'shared-lib#2'), [[15, 675, 2700, 45]],
        'both progress lines identify one duplicate record');
    is_deeply(summary_rows($library_summary, 'Totals'), [[65, 2925, 2700, 255]],
        'all current-format records contribute to the totals');

    my $mixed = compare_reports('current and historical comparison', '-a', $old, $modern);
    like($mixed, qr/^Number of libraries in common: 1$/m,
        'current and historical logs identify the same common library');
    is_deeply(summary_rows($mixed, 'CommonAverages'), $expected,
        'compare reports the correct averages across log formats');
    my (undef, $changes) = split /^Summary of changes:/m, $mixed, 2;
    my @extra_rows = ($changes =~ /^(Averages|Totals|shared-lib)[ \t]/mg);
    is_deeply(\@extra_rows, ['Averages', 'Totals', 'shared-lib'],
        'the all-libraries comparison includes the input aggregate rows');
};

subtest 'database saving phase in historical and current logs' => sub {
    my $legacy = timing_data('legacy-db', ['shared-lib', 2, 600, 6, undef,
        ['  Saving Database - 100% 2.000000 100% 6.000000']]);
    my $modern = timing_data('current-db', ['shared-lib', 5, 600, 15,
        ['Linking object files for library shared-lib'],
        ['  Saving database - 100% 5.000000 100% 15.000000']]);
    my $report = compare_reports('database phase comparison', '-p', $legacy, $modern);
    my (undef, $phases) = split /^Summary of Phase data /m, $report, 2;
    my @database_values = map { (split ' ', $_)[-1] }
        $phases =~ /^(CommonTotals[ \t]+.*)$/mg;
    is_deeply(\@database_values, [2, 6, 5, 15, 150, 150],
        'common database time, allocation, and percent changes');
};

done_testing();
