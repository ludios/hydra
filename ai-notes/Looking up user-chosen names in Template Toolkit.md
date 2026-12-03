# Looking up user-chosen names in Template Toolkit

Hydra's templates run on Template::Stash::XS,
where `hash.$name` is unsafe for a job, channel, or other user-chosen name:

- A key that starts with `_` or `.` (as nixpkgs' `_7zz` does) is private,
  so the lookup finds nothing.
- A missing key that names a hash method calls the method:
  `hash` returns the hash itself, `size` its size.
- A present key hides the method of that name,
  so `h.exists(x)` breaks if `h` has a key `exists`.
- `c.uri_for('/build' r.id)` takes a hashref `r.id` for query parameters,
  so a wrong lookup quietly links to `/build?id=...`.

Instead, give the template a row per name, with the name and its data,
and look up within a row only by numeric IDs (of evaluations or builds),
which are always safe.
See 4690e9226e47 and 4a12d33e1220.
