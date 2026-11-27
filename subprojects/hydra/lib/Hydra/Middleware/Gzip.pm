package Hydra::Middleware::Gzip;

# Plack::Middleware::Deflater, compressing only for a client that accepts
# gzip, and with weak ETags. Deflater compresses whenever Accept-Encoding has
# the word gzip or deflate in it, even "gzip;q=0", which refuses gzip, and it
# keeps a strong ETag on the compressed body.

use strict;
use warnings;
use parent 'Plack::Middleware::Deflater';
use Plack::Util;

sub call {
    my ($self, $env) = @_;
    $env->{'psgix.no-compress'} = 1 unless acceptsGzip($env->{HTTP_ACCEPT_ENCODING});

    # A strong ETag promises the same bytes, but a gzipped body differs from
    # the file, and from the next one, as the gzip header holds the time. A
    # 304 doesn't say whether its body would have been gzipped, so every ETag
    # goes out weak. If-None-Match compares ETags weakly, so the W/ that a
    # client sends back is dropped for Static::Simple, which compares exactly.
    $env->{HTTP_IF_NONE_MATCH} =~ s{^W/}{} if defined $env->{HTTP_IF_NONE_MATCH};

    return $self->response_cb($self->SUPER::call($env), sub {
        my $headers = Plack::Util::headers($_[0][1]);
        my $etag = $headers->get('ETag');
        $headers->set('ETag' => "W/$etag") if defined $etag && $etag !~ m{^W/};
    });
}

# Whether an Accept-Encoding field value lists gzip, or x-gzip, its old name,
# without a weight of zero (RFC 9110, sections 8.4.1.3 and 12.5.3). Deflater
# then picks gzip, as it looks for gzip before deflate, and with the same case.
sub acceptsGzip {
    my ($acceptEncoding) = @_;
    (my $codings = $acceptEncoding // '') =~ s/\s//g;
    return grep { /^(?:x-)?gzip(?:;|$)/ && !/;q=0(?:\.0{0,3})?(?:;|$)/i } split /,/, $codings;
}

1;
