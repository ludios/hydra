package Hydra::Middleware::Gzip;

# Plack::Middleware::Deflater, compressing only for a client that accepts
# gzip, and giving a gzipped body an ETag of its own. Deflater compresses
# whenever Accept-Encoding has the word gzip or deflate in it, even
# "gzip;q=0", which refuses gzip, it keeps the uncompressed body's ETag, and
# it leaves Vary out of a 304.

use strict;
use warnings;
use parent 'Plack::Middleware::Deflater';
use Plack::Util;

sub call {
    my ($self, $env) = @_;
    my $gzip = acceptsGzip($env->{HTTP_ACCEPT_ENCODING});
    $env->{'psgix.no-compress'} = 1 unless $gzip;

    # A response that Deflater gzips keeps the uncompressed body's ETag "...",
    # so it gets W/"...-gzip" instead: distinct, so that a cache doesn't take
    # one body for the other (RFC 9110, section 8.8.3.3), and weak, as the
    # gzip header holds the time. Static::Simple answers If-None-Match with a
    # 304 only for the file's own ETag, so for a client that accepts gzip, a
    # gzipped body's ETag there becomes the file's, and the 304 gets it back.
    my $sentGzippedEtag = $gzip && defined $env->{HTTP_IF_NONE_MATCH}
        && $env->{HTTP_IF_NONE_MATCH} =~ s{^W/"(.*)-gzip"$}{"$1"};

    return $self->response_cb($self->SUPER::call($env), sub {
        my ($res) = @_;
        my $headers = Plack::Util::headers($res->[1]);
        my $etag = $headers->get('ETag');
        my $gzipped = ($headers->get('Content-Encoding') // '') eq 'gzip'
            || ($res->[0] == 304 && $sentGzippedEtag);
        if (defined $etag && $gzipped) {
            $headers->set('ETag' => $etag =~ s{^(?:W/)?"(.*)"$}{W/"$1-gzip"}r);
        }

        # A 304 has the Vary of the 200 that it stands for (RFC 9110, section
        # 15.4.5), so that a cache keeps choosing between the bodies by it.
        if ($res->[0] == 304 && $self->variesByEncoding($env, $headers)) {
            my @vary = map { split /\s*,\s*/ } $headers->get('Vary');
            foreach my $field ('Accept-Encoding', $self->vary_user_agent ? 'User-Agent' : ()) {
                push @vary, $field unless grep { lc($_) eq lc($field) } @vary;
            }
            $headers->set('Vary' => join ',', @vary);
        }
        return;
    });
}

# Whether Deflater adds Vary to a response with these headers, when the
# response's status allows a body: Deflater skips a 1xx, 204 or 304.
sub variesByEncoding {
    my ($self, $env, $headers) = @_;
    return 0 if $env->{HTTP_CONTENT_RANGE} || $env->{'plack.skip-deflater'};
    return 0 if ($headers->get('Cache-Control') // '') =~ /\bno-transform\b/;
    my $type = ($headers->get('Content-Type') // '') =~ s/;.*//r;
    return !$self->content_type || grep { $_ eq $type } @{$self->content_type};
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
