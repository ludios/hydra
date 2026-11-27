package Hydra::Middleware::Gzip;

# Plack::Middleware::Deflater, compressing only for a client that accepts
# gzip. Deflater compresses whenever Accept-Encoding has the word gzip or
# deflate in it, even "gzip;q=0", which refuses gzip.

use strict;
use warnings;
use parent 'Plack::Middleware::Deflater';

sub call {
    my ($self, $env) = @_;
    $env->{'psgix.no-compress'} = 1 unless acceptsGzip($env->{HTTP_ACCEPT_ENCODING});
    return $self->SUPER::call($env);
}

# Whether an Accept-Encoding field value lists gzip without a weight of zero
# (RFC 9110, section 12.5.3). Deflater then picks gzip, as it looks for gzip
# before deflate, and with the same case.
sub acceptsGzip {
    my ($acceptEncoding) = @_;
    (my $codings = $acceptEncoding // '') =~ s/\s//g;
    return grep { /^gzip(?:;|$)/ && !/;q=0(?:\.0{0,3})?(?:;|$)/i } split /,/, $codings;
}

1;
