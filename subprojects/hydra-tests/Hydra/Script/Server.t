use strict;
use warnings;
use Setup;
use Test2::V0;

require Hydra::Script::Server;

# The options that hydra-server passes to Starman for the given arguments.
sub starmanOptions {
    local @ARGV = @_;
    return { Hydra::Script::Server->new_with_options(application_name => 'Hydra')->_plack_loader_args };
}

is(starmanOptions()->{keepalive_timeout}, 10, "An idle connection stays open for 10 seconds by default");
is(starmanOptions('--keepalive_timeout', '2')->{keepalive_timeout}, 2, "--keepalive_timeout sets the timeout");

done_testing;
