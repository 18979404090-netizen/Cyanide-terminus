# rcfinder: draft RemoteCall offsets from a kernelcache

`rcfinder.py` drafts the `KRWDuoRemoteCallOffsets` block (in
`Cyanide/terminus/sources/krw/offsets_24a94425.h`) for a device and build that
Cyanide doesn't support yet. It needs only the kernelcache, not the device.

It's plain Python 3 with no extra modules. You don't need a disassembler or
symbols.

## How it works

The offsets aren't searched for from scratch. They are **ported from a
kernelcache whose offsets Cyanide already ships**:

1. Both kernels are indexed: functions, the C strings each function uses,
   calls, and every load, store or add with an immediate offset.
2. Functions are paired across the two kernels. First by strings that only
   one function uses in each kernel, then through the calls of functions
   that are already paired.
3. Inside a pair, instructions are aligned by kind. An instruction that
   uses a field in the reference maps to one instruction in the new kernel,
   and its offset is read.
4. Every reference site of a value votes. A site counts three times if the
   same register also reaches another field of the same struct in that
   function, so it very likely belongs to the struct. Globals (`allproc`,
   the PID hash, the task policy) vote through every reference to them.

Reference values come straight from `offsets_24a94425.h`, so the finder
always uses what Cyanide ships.

## Usage

Get the decompressed kernelcache of the new device and of a reference
device (pick the closest chip and build that Cyanide supports):

```bash
ipsw download ipsw --device iPhone17,2 --build 24B156 --kernel
```

Then:

```bash
python3 tools/terminus/rcfinder/rcfinder.py \
    --ref    kernelcache.release.iPhone12,3_5 --ref-target 24B156A13 \
    kernelcache.release.iPhone17,2 > draft.txt
```

`--ref-target` is the `KRWDuoRemoteCallTarget…` suffix of the reference
(`24B156A13`, `24A446H18`, `24A94425`, …). The first run on a kernel takes
about a minute. The index is cached under `~/.cache/cyanide-rcfinder`.

`--expect TARGET` compares each result with an existing block. Use it to
test the finder on two kernels that both have offsets.

## Reading the output

Each line is a field and a comment:

- `score A/B (N typed)` is how the sites voted. A high share and many typed
  sites mean the value is solid.
- `WEAK, check by hand` means the sites disagree. Confirm the value in a
  disassembler before you submit.
- `inherit from reference, not derived yet` means the field isn't covered
  yet (`pmap_*`, `thread_*`, `cpu_*`, `uthread_*`, `ipc_*`). It is copied
  from the reference block and must be checked by hand.

## What has been tested

Run on iPhone18,2 / 24A446 (H18) and iPhone12,3 / 24B156 (A13) in both
directions:

- `allproc`, `proc_ro`, `proc_ro_ucred`, `proc_pid`, `proc_task`,
  `task_threads`, `task_map` and `task_itk_space` came out correct both
  ways.
- `task_exc_guard` and `task_shared_region_slide` were wrong once each, and
  were flagged WEAK both times.
- `proc_name`: the finder maps `p_name` to `p_name` and `p_comm` to
  `p_comm`. It reports whichever the reference block uses. Cyanide needs
  `p_comm`, the 17-byte name; `p_name` is 0x11 after it. Note: the 24A94425
  and 24A446 blocks use 0x56d, which is `p_name`. On those kernels `p_comm`
  is 0x55c.

Nothing it prints is verified. The probe on a real device is the test.
