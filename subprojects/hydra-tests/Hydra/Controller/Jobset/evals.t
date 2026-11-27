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
    # The tab renders each icon once per pair of finished and buildstatus.
    # Give the builds pairs that differ in only one of the two: restarting a
    # build keeps its buildstatus.
    my ($succeeded, $failed, $restarted) = $jobset->builds->search({}, { order_by => "id" });
    $succeeded->update({ finished => 1, buildstatus => 0, starttime => 1, stoptime => 1 });
    $failed->update({ finished => 1, buildstatus => 1, starttime => 1, stoptime => 1 });
    $restarted->update({ finished => 0, buildstatus => 0 });

    # Put the builds in a second evaluation too, so that each icon is also
    # rendered from the cache.
    my $eval = $jobset->jobsetevals->create({
        timestamp => time, checkouttime => 0, evaltime => 0, hasnewbuilds => 1, hash => "second",
    });
    $eval->jobsetevalmembers->create({ build => $_->id, isnew => 0 }) for ($succeeded, $failed, $restarted);

    my $jobsTab = request(GET '/jobset/' . $project->name . '/' . $jobset->name . '/jobs-tab');
    is($jobsTab->code, 200, "The jobs tab of the jobset returns 200.");
    for my $case ([$succeeded, "Succeeded", "emojione-check-2714.svg"],
                  [$failed, "Failed", "emojione-red-x-274c.svg"],
                  [$restarted, "Queued", "emojione-question-2754.svg"]) {
        my ($build, $title, $image) = @$case;
        my $id = $build->id;
        my @cells = $jobsTab->content =~ m{<a href="[^"]*/build/$id">\s*<img src="[^"]*/static/images/\Q$image\E"[^>]*title="$title"}g;
        is(scalar @cells, 2, "Build $id shows the \"$title\" icon in both evaluations.");
    }
};

done_testing;
