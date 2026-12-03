use strict;
use warnings;
use Setup;
use Test2::V0;
use HTTP::Request::Common;
use JSON::MaybeXS qw(decode_json);

my $ctx = test_context();

setup_catalyst_test($ctx);

my $builds = $ctx->makeAndEvaluateJobset(
    expression => "basic.nix",
    build => 1
);

my $build = $builds->{"empty_dir"};
my $jobset = $build->jobset;
my $project = $build->project;

subtest "/job/PROJECT/JOBSET/JOB" => sub {
    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/' . $build->job);
    ok($response->is_success, "The page showing the job's overview data returns 200.");
};

subtest "/job/PROJECT/JOBSET/JOB/all" => sub {
    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/' . $build->job . '/all');
    ok($response->is_success, "The page showing the job's builds returns 200.");
};

subtest "/job/PROJECT/JOBSET/JOB/channel/latest" => sub {
    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/' . $build->job . '/channel/latest');
    ok($response->is_success, "The page showing the job's channel returns 200.");
};

subtest "/job/PROJECT/JOBSET/JOB/shield" => sub {
    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/' . $build->job . '/shield');
    ok($response->is_success, "The page showing the job's shield returns 200.");

    my $data;
    my $valid_json = lives { $data = decode_json($response->content); };
    ok($valid_json, "We get back valid JSON.");
    if (!$valid_json) {
        use Data::Dumper;
        print STDERR Dumper $response->content;
    }

    is($data->{"color"}, "green");
    is($data->{"label"}, "hydra build");
    is($data->{"message"}, "passing");
    is($data->{"schemaVersion"}, 1);
};

subtest "/job/PROJECT/JOBSET/JOB/prometheus" => sub {
    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/' . $build->job . '/prometheus');

    ok($response->is_success, "The page showing the job's prometheus data returns 200.");

    my $metrics = $response->content;
    like($metrics, qr/hydra_job_failed\{.*\} 0/);
    like($metrics, qr/hydra_job_completion_time\{.*\} [\d]+/);
    like($metrics, qr/hydra_build_closure_size\{.*\} 96/);
    like($metrics, qr/hydra_build_output_size\{.*\} 96/);
};

subtest "/job/PROJECT/JOBSET/JOB with constituents that Template Toolkit looks up specially" => sub {
    # Template Toolkit hides a hash key that starts with "_" or ".". For a
    # key "hash" that is missing, it returns the hash itself, whose key "id"
    # holds the build of the constituent "id"; so "hash" and "id" are
    # constituents of different builds of the aggregate.
    my %columns = $build->get_columns;
    delete $columns{id};
    my $create = sub { my ($job, %more) = @_; $jobset->builds->create({ %columns, job => $job, %more }) };
    # Only the newer build of the aggregate is current.
    my $older = $create->("aggregate", iscurrent => 0);
    my $newer = $create->("aggregate");
    my @jobs = ("_7zz", ".dot", "hash", "id");
    my %aggregateOf = map { ($_ => $_ eq "hash" ? $older : $newer) } @jobs;
    my %constituents;
    for my $job (@jobs) {
        $constituents{$job} = $create->($job);
        $ctx->db->resultset('AggregateConstituents')->create({
            aggregate => $aggregateOf{$job}->id,
            constituent => $constituents{$job}->id,
        });
    }

    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/aggregate');
    is($response->code, 200, "The page showing the aggregate job returns 200.");
    # The constituents table has a column per build of the aggregate, newest
    # first, and a row per constituent job with a cell per build of the
    # aggregate, which links to the job's build in it.
    my @aggregateIds = ($newer->id, $older->id);
    for my $job (@jobs) {
        my ($row) = $response->content =~ m{>\Q$job\E</a>\s*</th>(.*?)</tr>}s;
        my @links = map { m{href="([^"]*)"} ? $1 : undef } ($row // "") =~ m{<td>(.*?)</td>}gs;
        my $id = $constituents{$job}->id;
        is(\@links, [ map { $_ == $aggregateOf{$job}->id ? match(qr{/build/$id$}) : undef } @aggregateIds ],
           "The page links the row of \"$job\" only to its build, in the column of its aggregate build.");
    }
};

done_testing;
