# Preparing a VICE upgrade

Start in an asid-vice worktree with the intended revice revision checked out.
Use a new upstream tree for each rehearsal. The vendored 3.10 tree includes
generated files and older drivers absent from the mirror. Applying a new
release over that tree leaves stale sources behind.

```sh
git submodule update --init
git fetch --no-tags --depth=1 https://github.com/VICE-Team/svn-mirror.git HEAD
tools/prepare-vice.sh FETCH_HEAD
```

Replace HEAD with a release ref such as refs/tags/3.10.0 to test a tag.
The script prints the exact revisions and a Docker build command. It exports
committed files into a fresh directory under .cache and leaves the checkout
untouched. To compare the patched files with upstream, run the following
from the repository root with the printed directory and revision.

```sh
git --work-tree="$PWD/$directory" diff "$revision:vice" -- src configure.ac
```

Check for generated files before importing. Keep the fork's Dockerfiles,
workflows, documentation and src/revice gitlink. Regenerate configure and the
monitor lexer/parser during the build. Run both headless and GTK builds and
test the actual release before changing the shipped version.

## Porting boundaries

[VICE 3.10.0](https://github.com/VICE-Team/svn-mirror/tree/3.10.0/vice)
and [r45923](https://github.com/VICE-Team/svn-mirror/tree/d42af9f885458934499c3c81957e5265e7d4d7bb/vice)
differ in 879 files under vice, including 800 under src. The latter is a
development snapshot that still reports 3.10. Use the revision to identify it.

| Area | What to verify on the next tag |
| --- | --- |
| Sound | The fresh import appends dump2 to sound_device_t. Upstream positional initializers zero-fill it and can warn about a missing initializer. The vendored 3.10 layout stays intact. ASID uses named fields and supports two SIDs even when VICE supports ten. |
| Monitor | The presence of mon_input.h selects the development patches. Verify native numeric keymatrix, symbolic keymatrix press/release, screenscrape and both binary 0x74 layouts. Native requests are exactly five bytes. Send unpadded batches of 1 + 3 × count bytes for revice. |
| Checkpoints and VSID | Keep upstream memory-space switching around checkpoint commands. Check opcode, ordinary and dummy reads separately in bus traces. |
| Logging | Only the 3.10 patches need the flush-before-close and redirected-output fixes. |
| Headless | Keep libreSIDfp's build-aux/ltmain.sh in the Docker context. Test monitor startup with additional arguments. The runtime ships x64sc only. |

The [wiring helper](../src/revice/integration/vice/README.md) checks all
patches before applying them. Resolve failures in revice, update its CI pins
and merge there before updating the submodule here.

## ASID loopback check

Use an isolated ALSA Midi Through port with no hardware subscribers.
Check routing with `aconnect -l` and capture the virtual port with
`aseqdump -p 14:0` in a separate terminal. Confirm the port numbers locally.
The example assumes Midi Through is the first ASID destination. Adding
1024 selects short messages. Override the image entrypoint for real-time
playback because the headless automation defaults enable warp.

```sh
docker run --rm --device=/dev/snd/seq --entrypoint x64sc asid-vice:candidate \
  -default -sounddev asid -soundarg 1024 \
  -keybuf 'fori=1to15:poke54296,i:forj=1to40:next:next\n' \
  -limitcycles 4100000
```

The cycle limit ends the test. Between ASID start and stop, expect register
0x18 to step through 0x01 to 0x0f, including the final update after BASIC
stops writing. Repeat with sound argument 0 for standard masked messages.

Save the aseqdump output and run
`awk -f src/revice/integration/vice/check-asid.awk capture.txt`
to verify the framing, register masks and sequence.
