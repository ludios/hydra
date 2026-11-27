use strict;
use warnings;
use Setup;

my %ctx = test_init();

use Test2::V0;
use HTTP::Request::Common;
setup_catalyst_test($ctx{context});

subtest "a page for a client that accepts gzip" => sub {
    my $plain = request(GET '/');
    ok($plain->is_success, "Getting / without Accept-Encoding");
    is($plain->header('Content-Encoding'), undef, "The page is not compressed unasked");

    my $gzipped = request(GET '/', 'Accept-Encoding' => 'gzip');
    ok($gzipped->is_success, "Getting / with Accept-Encoding: gzip");
    is($gzipped->header('Content-Encoding'), 'gzip', "The page is gzip-compressed");
    like($gzipped->header('Vary'), qr/\bAccept-Encoding\b/, "Caches are told that the page varies by Accept-Encoding");
    isnt($gzipped->content, $plain->content, "The body is not sent as is");
    is($gzipped->decoded_content, $plain->decoded_content, "The body decompresses to the page");
};

subtest "a page for a client that refuses gzip" => sub {
    foreach my $acceptEncoding ('gzip;q=0', 'gzip ; Q=0.000, deflate', 'deflate', 'identity') {
        my $response = request(GET '/', 'Accept-Encoding' => $acceptEncoding);
        ok($response->is_success, "Getting / with Accept-Encoding: $acceptEncoding");
        is($response->header('Content-Encoding'), undef, "The page is not compressed");
        like($response->header('Vary'), qr/\bAccept-Encoding\b/, "Caches are told that the page varies by Accept-Encoding");
    }
};

subtest "a page for a client that gives gzip a low weight" => sub {
    foreach my $acceptEncoding ('gzip;q=0.001', 'br, gzip;q=0.5, deflate') {
        my $response = request(GET '/', 'Accept-Encoding' => $acceptEncoding);
        ok($response->is_success, "Getting / with Accept-Encoding: $acceptEncoding");
        is($response->header('Content-Encoding'), 'gzip', "The page is gzip-compressed");
    }
};

subtest "a HEAD request from a client that accepts gzip" => sub {
    my $head = request(HEAD '/', 'Accept-Encoding' => 'gzip');
    ok($head->is_success, "HEAD / with Accept-Encoding: gzip");
    is($head->header('Content-Encoding'), 'gzip', "The headers are those of the compressed page");
    is($head->content, '', "No body follows the headers");
};

subtest "static files" => sub {
    my $css = request(GET '/static/css/hydra.css', 'Accept-Encoding' => 'gzip');
    ok($css->is_success, "Getting a stylesheet");
    is($css->header('Content-Encoding'), 'gzip', "A stylesheet is gzip-compressed");

    my $js = request(GET '/static/js/common.js', 'Accept-Encoding' => 'gzip');
    ok($js->is_success, "Getting a script");
    is($js->header('Content-Encoding'), 'gzip', "A script is gzip-compressed");

    my $png = request(GET '/static/images/cancelled_16.png', 'Accept-Encoding' => 'gzip');
    ok($png->is_success, "Getting an image");
    is($png->header('Content-Encoding'), undef, "An image, which is compressed already, is left alone");
};

done_testing;
