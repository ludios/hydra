# Looking up user-chosen names in Template Toolkit

Hydra's templates run on Template::Stash::XS,
where a dotted lookup such as `hash.$name` is unsafe
for a job, channel, or other user-chosen name:

- A key that starts with `_` or `.` (as nixpkgs' `_7zz.x86_64-linux` does) is private,
  so the lookup doesn't find it.
- For a key that is missing or has an undefined value,
  the lookup calls the hash or list method of that name, if there is one.
  `hash`, `first`, and `last` return the hash itself.
  `size` returns its number of keys.
- A key with a defined value hides the method of that name,
  so `h.exists('x')` returns the value of `h`'s key `exists` if `h` has one.
- `c.uri_for('/build' r.id)` takes a hashref `r.id` for query parameters,
  so a wrong lookup quietly links to `/build` with another build's fields in the query string.

Instead, give the template a row per name, with the name and its data,
and within a row, look up dynamic keys only by numeric IDs (of evaluations or builds),
which are always safe.
See 5e682312c0b6 and f82c34c6bfd0.
