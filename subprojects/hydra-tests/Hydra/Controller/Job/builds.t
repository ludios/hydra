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
    # Template Toolkit hides a hash key that starts with "_" or ".", and for a
    # key "hash" that is missing, returns the hash itself, in which "id" would
    # be the build of the constituent "id".
    my %columns = $build->get_columns;
    delete $columns{id};
    my $create = sub { my ($job) = @_; $jobset->builds->create({ %columns, job => $job }) };
    my ($first, $second) = map { $create->("aggregate") } 1 .. 2;
    my %constituents;
    for my $job ("_7zz", ".dot", "hash", "id") {
        $constituents{$job} = $create->($job);
        $ctx->db->resultset('AggregateConstituents')->create({
            aggregate => ($job eq "id" ? $second : $first)->id,
            constituent => $constituents{$job}->id,
        });
    }

    my $response = request(GET '/job/' . $project->name . '/' . $jobset->name . '/aggregate');
    is($response->code, 200, "The page showing the aggregate job returns 200.");
    for my $job ("_7zz", ".dot", "hash") {
        my $id = $constituents{$job}->id;
        like($response->content, qr{href="[^"]*/build/$id"}, "The page links to the build of the constituent \"$job\".");
    }
    my ($hashCells) = $response->content =~ m{>hash</a>\s*</th>(.*?)</tr>}s;
    my @hashLinks = ($hashCells // "") =~ m{<a [^>]*href="([^"]*)"}g;
    my $hashId = $constituents{hash}->id;
    is(\@hashLinks, [ match(qr{/build/$hashId$}) ], "The page links the constituent \"hash\" only to its own build.");
};

done_testing;
