# Preparing a VICE upgrade

The upstream submodule tracks [VICE 3.11, r46552](https://github.com/VICE-Team/svn-mirror/tree/6dab92f1876372341766a205a01423cefd4ae2b5/vice).
Use a fresh worktree and substitute the desired release revision below.

```sh
git submodule update --init --recursive
git -C upstream fetch --depth=1 origin refs/tags/r46552
git -C upstream checkout --detach FETCH_HEAD
tools/prepare-vice.sh
diff -ru --exclude=revice upstream/vice .cache/vice
docker build -t asid-vice:candidate .
docker build -t asid-vice:x11 -f Dockerfile.x11 .
```

Review the wiring diff before building. The helper prepares a copy in
`.cache/vice` and leaves both submodules untouched. Move or remove that
copy before repeating the preparation. Docker builds prepare a clean tree
from the submodules independently. Update the release version check in
`.github/workflows/test.yml` and commit the tested submodule revisions.

## Porting boundaries

| Area | What to verify on the next tag |
| --- | --- |
| Sound | The fresh import appends dump2 to sound_device_t. Upstream positional initializers zero-fill it and can warn about a missing initializer. ASID uses named fields and supports two SIDs even when VICE supports ten. |
| Monitor | The presence of mon_input.h selects the mon-input patches. Verify native numeric keymatrix, symbolic keymatrix press/release, screenscrape and both binary 0x74 layouts. Native requests are exactly five bytes. Send unpadded batches of 1 + 3 × count bytes for revice. |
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
