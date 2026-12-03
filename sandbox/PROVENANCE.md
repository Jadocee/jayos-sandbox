# The image's base

`sandbox/Containerfile` builds on the image below, named by its digest, so a
build takes these bytes or fails rather than whatever the tag names that day.
The image is bytes this repository did not author, so it is pinned as the VM
tier's is (`vm/PROVENANCE.md`): a source, a version and a hash.

| field | value |
|---|---|
| image | `docker.io/library/archlinux:base-devel` |
| digest | `sha256:25f10772416c8021a1a6bbdc2598c76b71645cc405335b52c02d13bdf37059a3` |
| created | `2026-11-30T20:17:41Z` |

Arch's official image on Docker Hub. The digest is the one Docker Hub's
registry answered for the tag `base-devel` on 2026-12-03, a token from
`auth.docker.io` and the tag's manifest from `registry-1.docker.io`, and the
sha256 of the index it served is that digest. The index names one image,
linux/amd64, with an attestation beside it. Its annotations say it was
created as above, from
`https://gitlab.archlinux.org/archlinux/archlinux-docker` at
`b07eb0e261bdf720dac4eead179188919a13db82`, and its manifest is
`sha256:149aff45a4d11214cf7be8fb6d5ec9ff85403acf1302b0cdd4f733cd58599eee`.
The dated tag `base-devel-20261129.0.632636` answered the same digest that
day, and JayOS's CI pinned its `CI_IMAGE` to that tag and digest the same
day, so at those pins the box and CI's jobs start from the same image.
Nothing was pulled that day: the digest is what a pull checks the bytes
against, and no build has used it yet.

`SANDBOX_BASE` names another registry's copy where docker.io refuses a pull
(`sandbox.sh`, `build`). A digest names the bytes rather than the registry,
so `mirror.gcr.io/library/archlinux:base-devel@<the digest above>` asks a
mirror of the same official image for the same ones.

To move to a newer base: read the tag's digest from the registry, change the
rows above and the `ARG BASE` line in `Containerfile`, which
`tests/test-sandbox.sh` holds to them, and run `sandbox.sh build`.
