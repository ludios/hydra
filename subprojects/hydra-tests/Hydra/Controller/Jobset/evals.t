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

subtest "/jobset/PROJECT/JOBSET/jobs-tab?showInactive=1" => sub {
    # Jobs that don't have a build in the evaluations shown are inactive,
    # unless their builds are channels. The inactive job "exists" and the
    # active job "size" have the names of Template Toolkit hash methods.
    my %columns = $jobset->builds->search({}, { order_by => "id" })->first->get_columns;
    delete $columns{id};
    $jobset->builds->create({ %columns, job => $_ }) for ("gone-job", "exists");
    $jobset->builds->create({ %columns, job => "gone-channel", ischannel => 1 });
    my $size = $jobset->builds->create({ %columns, job => "size" });
    my $latestEval = $jobset->jobsetevals->search({}, { order_by => "id DESC" })->first;
    $latestEval->jobsetevalmembers->create({ build => $size->id, isnew => 0 });

    my $muted = sub { my ($job) = @_; qr{<span class="muted override-link">\s*<a [^>]*>\Q$job\E</a>} };
    my $unmuted = sub { my ($job) = @_; qr{<span\s*>\s*<a [^>]*>\Q$job\E</a>} };
    my $url = '/jobset/' . $project->name . '/' . $jobset->name . '/jobs-tab';

    my $activeOnly = request(GET $url);
    is($activeOnly->code, 200, "The jobs tab of the jobset returns 200.");
    unlike($activeOnly->content, qr/gone-job/, "The jobs tab leaves out the inactive job.");

    my $withInactive = request(GET "$url?showInactive=1");
    is($withInactive->code, 200, "The jobs tab with inactive jobs returns 200.");
    like($withInactive->content, $muted->("gone-job"), "The jobs tab with inactive jobs mutes the inactive job.");
    like($withInactive->content, $muted->("exists"), "The jobs tab with inactive jobs mutes the inactive job \"exists\".");
    like($withInactive->content, $unmuted->("size"), "The jobs tab with inactive jobs doesn't mute the active job \"size\".");
    unlike($withInactive->content, qr/gone-channel/, "The jobs tab with inactive jobs leaves out the channel.");

    my $filtered = request(GET "$url?showInactive=1&filter=GONE-J");
    is($filtered->code, 200, "The jobs tab with inactive jobs and a filter returns 200.");
    like($filtered->content, $muted->("gone-job"), "The filter, which ignores case, shows the inactive job that it matches.");
    unlike($filtered->content, qr/>exists</, "The filter leaves out the inactive job that it doesn't match.");
};

subtest "/jobset/PROJECT/JOBSET/{jobs,channels}-tab with job names that Template Toolkit looks up specially" => sub {
    # Template Toolkit hides a hash key that starts with "_" or ".", and for a
    # key "hash" that is missing, returns the hash itself, in which "id" would
    # be the build of the job "id".
    my %columns = $jobset->builds->search({}, { order_by => "id" })->first->get_columns;
    delete $columns{id};
    my ($firstEval, $latestEval) = $jobset->jobsetevals->search({}, { order_by => "id" });
    my %builds;
    for my $job ("_7zz", ".dot", "hash", "id", "_channel") {
        $builds{$job} = $jobset->builds->create({ %columns, job => $job, ischannel => $job eq "_channel" ? 1 : 0 });
        my $eval = $job eq "hash" ? $firstEval : $latestEval;
        $eval->jobsetevalmembers->create({ build => $builds{$job}->id, isnew => 0 });
    }

    my $url = '/jobset/' . $project->name . '/' . $jobset->name;
    my $jobsTab = request(GET "$url/jobs-tab");
    is($jobsTab->code, 200, "The jobs tab of the jobset returns 200.");
    for my $job ("_7zz", ".dot", "hash") {
        my $id = $builds{$job}->id;
        like($jobsTab->content, qr{<a href="[^"]*/build/$id">}, "The jobs tab links to the build of the job \"$job\".");
    }
    unlike($jobsTab->content, qr{/build/HASH\(}, "The jobs tab doesn't link the job \"hash\" to another job's build.");

    my $channelsTab = request(GET "$url/channels-tab");
    is($channelsTab->code, 200, "The channels tab of the jobset returns 200.");
    my $id = $builds{_channel}->id;
    like($channelsTab->content, qr{<a href="[^"]*/build/$id">}, "The channels tab links to the build of the channel \"_channel\".");
};

done_testing;
