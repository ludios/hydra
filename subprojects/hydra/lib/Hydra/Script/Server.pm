package Hydra::Script::Server;
use Moose;
use namespace::autoclean;

extends 'CatalystX::Script::Server::Starman';

# Starman's default is to close a connection that has been idle for 1
# second, which makes most clicks on a link pay for a new TCP handshake.
# A worker serves nothing else while it waits on an idle connection,
# though, so a busy instance may need a shorter timeout than ours.
has keepalive_timeout => (
    isa => 'Int',
    is => 'ro',
    default => 10,
    documentation => 'Seconds to keep an idle connection open (defaults to 10)',
);

around _plack_loader_args => sub {
    my ($orig, $self, @args) = @_;
    return ($self->$orig(@args), keepalive_timeout => $self->keepalive_timeout);
};

# When systemd socket activation is in use, swap Starman's Net::Server
# personality to one that adopts the passed-in file descriptors.
# This is equivalent to https://github.com/miyagawa/Starman/pull/156;
# once that is merged and released, this block can be removed.
before 'run' => sub {
    if ($ENV{LISTEN_FDS}) {
        require Net::Server::Systemd::PreFork;
        @Starman::Server::ISA = qw(Net::Server::Systemd::PreFork);
    }
};

1;
