# Model-output: Claude Opus 5.5
use strict;
use warnings;
use Setup;
use File::Temp;
use Test2::V0;
use Hydra::StorePath;

# A builder with useSubstitutes substitutes a step's inputs from its own
# substituters and fetches only the rest from the queue runner. `dependent`
# has two inputs, both deleted from the builder's store before it is built:
# `cached` is in a signed binary cache, so it has to be substituted (and
# carry the cache's signature); `uncached` is not, so it has to come from the
# queue runner even though substituting it fails.

my $binarycachedir = File::Temp->newdir();
my $keydir = File::Temp->newdir();
my @nix = ('nix', '--extra-experimental-features', 'nix-command');
system("@nix key generate-secret --key-name test-cache-1 > $keydir/secret") == 0
    or die "Generating the binary cache's signing key failed\n";
chomp(my $pubkey = `@nix key convert-secret-to-public < $keydir/secret`);
$? == 0 or die "Deriving the binary cache's public key failed\n";

my $ctx = test_context(
    nix_config => qq|
    substituters = file://${binarycachedir}
    trusted-public-keys = $pubkey
    narinfo-cache-negative-ttl = 0
    |,
    builder_config => "useSubstitutes = true\n",
);

my $store_uri = $ctx->{builder}{nix_store_uri};
my $builds = $ctx->makeAndEvaluateJobset(expression => "builder-substitutes.nix");
my %out = map {
    $_ => printStorePath($ctx->db->storeDir,
        $builds->{$_}->buildoutputs->find({ name => "out" })->path)
} qw(cached uncached);

subtest "Build both inputs, cache one, and delete both from the builder" => sub {
    ok(runBuilds($ctx, $builds->{cached}, $builds->{uncached}), "Building both inputs succeeds");
    my ($res) = $ctx->capture_cmd(60, @nix, '--store', $store_uri, 'copy',
        '--to', "file://${binarycachedir}?secret-key=$keydir/secret", $out{cached});
    is($res, 0, "Copying cached to the binary cache succeeds");
    ($res) = $ctx->capture_cmd(15, 'nix-store', '--store', $store_uri,
        '--delete', '--ignore-liveness', $out{cached}, $out{uncached});
    is($res, 0, "Deleting both inputs from the builder's store succeeds");
};

subtest "Build the dependent job" => sub {
    ok(runBuild($ctx, $builds->{dependent}), "Building dependent succeeds");
    my ($res, $stdout) = $ctx->capture_cmd(15, @nix, '--store', $store_uri,
        'path-info', '--sigs', $out{cached}, $out{uncached});
    is($res, 0, "Both inputs are back in the builder's store");
    like($stdout, qr/^\Q$out{cached}\E\s.*\btest-cache-1:/m, "cached was substituted");
    unlike($stdout, qr/^\Q$out{uncached}\E\s.*\btest-cache-1:/m, "uncached came from the queue runner");
};

done_testing;
