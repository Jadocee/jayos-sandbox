# The VM tier's base image

`sandbox.sh vm-fetch` downloads the file below and refuses it unless its
sha256 is the one pinned here. The image is bytes this tree did not author, so
it is pinned as JayOS pins the fixtures under its `tools/fixtures/`: a source,
a version and a hash, with the hash checked, so that drift fails a fetch
rather than becoming a silent fork. The qcow2 itself is never committed: it
lives in `~/.cache/jayos-sandbox/vm/`, and this repository's `.gitignore`
keeps a stray copy out.

| field | value |
|---|---|
| file | `Arch-Linux-x86_64-cloudimg-20261101.620452.qcow2` |
| url | `https://geo.mirror.pkgbuild.com/images/v20261101.620452/Arch-Linux-x86_64-cloudimg-20261101.620452.qcow2` |
| sha256 | `794eb4889b39e1f0ed7d5ae998b2a1ed2137db8cf8c3476cf2962c7437ecb003` |
| size | `576697856` |

Arch's official cloud image, built by arch-boxes, with cloud-init installed and
a UEFI boot path as well as BIOS. The hash is the one the mirror publishes
beside the image (`.SHA256`), read on 2026-11-03, and the download was checked
against it here that day. The mirror also publishes a GPG signature (`.sig`);
it is not checked, since checking it needs the arch-boxes signing key in a
keyring this tree does not ship, and the pinned hash already fixes the bytes.

To move to a newer image: read the new version's `.SHA256` from
`https://geo.mirror.pkgbuild.com/images/`, change the three rows above, and
run `sandbox.sh vm-fetch`.
