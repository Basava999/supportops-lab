# CoreDNS with the zone baked in (not bind-mounted).
# Why: scenario 02 swaps the zone with `docker cp`. A baked-in file can be
# changed at runtime and is reset to known-good by recreating the container,
# and nothing tracked in git is ever modified by fault injection.
FROM coredns/coredns:1.11.3
COPY Corefile /Corefile
COPY zones/ /zones/
CMD ["-conf", "/Corefile"]
