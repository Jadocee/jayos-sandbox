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
| file | `Arch-Linux-x86_64-cloudimg-20261201.633489.qcow2` |
| url | `https://geo.mirror.pkgbuild.com/images/v20261201.633489/Arch-Linux-x86_64-cloudimg-20261201.633489.qcow2` |
| sha256 | `5f4797b16fa8a3eb8a0fcb1bb14ba779e5f229122a23c605715ad43a4d57f361` |
| size | `570939392` |

Arch's official cloud image, built by arch-boxes, with cloud-init installed and
a UEFI boot path as well as BIOS. The release is the newest the mirror's
`images/` listed on 2026-12-03. The hash is the one the mirror publishes
beside the image (`.SHA256`), and the size the one its listing gave for the
file, both read that day; the image itself was not downloaded for this
record, and no `sandbox.sh vm-fetch` has stored and checked it yet.
JayOS's own record of the same pin, made that day in its
`tools/sandbox/vm/PROVENANCE.md` before the VM tier moved here, says the
image was streamed through `sha256sum` there and matched this hash at this
size. The release pinned before, `20261101.620452`, is the one `vm-fetch`
downloaded and checked, and the VM booted, on 2026-11-03 (`docs/PLAN.md`).
The mirror also publishes a GPG signature (`.sig`); it is not checked, since
checking it needs the arch-boxes signing key in a keyring this repository
does not ship, and the pinned hash already fixes the bytes.

To move to a newer image: read the new version's `.SHA256` and size from
`https://geo.mirror.pkgbuild.com/images/`, change the four rows above, and
run `sandbox.sh vm-fetch`.
