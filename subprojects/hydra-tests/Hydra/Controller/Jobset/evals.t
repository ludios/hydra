use strict;
use warnings;
use Setup;
use Data::Dumper;
my %ctx = test_init();

use Test2::V0;
use HTTP::Request::Common;
setup_catalyst_test($ctx{context});

require Hydra::Schema;
require Hydra::Helper::Nix;

my $db = $ctx{context}->db();

my $project = $db->resultset('Projects')->create({name => "tests", displayname => "", owner => "root"});

my $jobset = createBaseJobset($db, "basic", "basic.nix", $ctx{jobsdir});

ok(evalSucceeds($ctx{context}, $jobset), "Evaluating jobs/basic.nix should exit with return code 0");

subtest "/jobset/PROJECT/JOBSET" => sub {
    my $jobset = request(GET '/jobset/' . $project->name . '/' . $jobset->name);
    ok($jobset->is_success, "The page showing the jobset returns 200.");
};

subtest "/jobset/PROJECT/JOBSET/evals" => sub {
    my $jobsetevals = request(GET '/jobset/' . $project->name . '/' . $jobset->name . '/evals');
    ok($jobsetevals->is_success, "The page showing the jobset evals returns 200.");
};

subtest "/jobset/PROJECT/JOBSET/errors" => sub {
    my $jobsetevals = request(GET '/jobset/' . $project->name . '/' . $jobset->name . '/errors');
    ok($jobsetevals->is_success, "The page showing the jobset eval errors returns 200.");
};

subtest "/jobset/PROJECT/JOBSET/jobs-tab" => sub {
    # Give each build a different status, so that a build showing another
    # build's icon would fail the test.
    my ($succeeded, $failed, $queued) = $jobset->builds->search({}, { order_by => "id" });
    $succeeded->update({ finished => 1, buildstatus => 0, starttime => 1, stoptime => 1 });
    $failed->update({ finished => 1, buildstatus => 1, starttime => 1, stoptime => 1 });

    my $jobsTab = request(GET '/jobset/' . $project->name . '/' . $jobset->name . '/jobs-tab');
    ok($jobsTab->is_success, "The jobs tab of the jobset returns 200.");
    for my $case ([$succeeded, "Succeeded"], [$failed, "Failed"], [$queued, "Queued"]) {
        my ($build, $title) = @$case;
        my $id = $build->id;
        like($jobsTab->content, qr{<a href="[^"]*/build/$id">\s*<img [^>]*title="$title"},
            "Build $id links to its page and shows the \"$title\" icon.");
    }
};

done_testing;
