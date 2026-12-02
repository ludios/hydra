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

subtest "a page for a client that accepts gzip in other words" => sub {
    foreach my $acceptEncoding ('gzip;q=0.001', 'br, gzip;q=0.5, deflate', 'x-gzip') {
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

subtest "the ETags of a static file" => sub {
    my $url = '/static/css/hydra.css';
    my $etag = request(GET $url)->header('ETag');
    like($etag, qr{^"}, "The uncompressed stylesheet has a strong ETag");

    my $gzipped = request(GET $url, 'Accept-Encoding' => 'gzip');
    is($gzipped->header('Content-Encoding'), 'gzip', "The stylesheet is gzip-compressed");
    my $gzippedEtag = $gzipped->header('ETag');
    like($gzippedEtag, qr{^W/"}, "The gzipped stylesheet's ETag is weak, as its bytes change");
    isnt($gzippedEtag =~ s{^W/}{}r, $etag, "The gzipped stylesheet's ETag differs from the uncompressed one's");

    my $notModified = request(GET $url, 'Accept-Encoding' => 'gzip', 'If-None-Match' => $gzippedEtag);
    is($notModified->code, 304, "A client that sends the gzipped stylesheet's ETag back is told that it is unchanged");
    is($notModified->header('ETag'), $gzippedEtag, "The 304 response has the gzipped stylesheet's ETag");
    like($notModified->header('Vary'), qr/(?:^|,)\s*Accept-Encoding\s*(?:,|$)/, "The 304 response varies by Accept-Encoding, as the 200 does");

    $notModified = request(GET $url, 'If-None-Match' => $etag);
    is($notModified->code, 304, "So is a client that sends the uncompressed stylesheet's ETag back");
    is($notModified->header('ETag'), $etag, "The 304 response has the uncompressed stylesheet's ETag");
    like($notModified->header('Vary'), qr/(?:^|,)\s*Accept-Encoding\s*(?:,|$)/, "The 304 response varies by Accept-Encoding, as the 200 does");

    my $refused = request(GET $url, 'Accept-Encoding' => 'gzip;q=0', 'If-None-Match' => $gzippedEtag);
    is($refused->code, 200, "A client that refuses gzip and sends the gzipped stylesheet's ETag gets the stylesheet");
    is($refused->header('Content-Encoding'), undef, "The stylesheet is not compressed");

    is(request(GET $url, 'If-None-Match' => 'W/"0-0-0-gzip"', 'Accept-Encoding' => 'gzip')->code, 200, "A client that has another ETag gets the stylesheet");

    like(request(GET '/static/images/cancelled_16.png', 'Accept-Encoding' => 'gzip')->header('ETag'), qr{^"}, "An image, which isn't compressed, keeps its strong ETag");
};

done_testing;
