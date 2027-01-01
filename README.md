# onion-gpu

[![build](https://github.com/NIKIB0Y/onion-gpu/actions/workflows/build.yml/badge.svg)](https://github.com/NIKIB0Y/onion-gpu/actions/workflows/build.yml)

GPU-accelerated Tor v3 vanity `.onion` address generator using CUDA.

Generates Ed25519 key pairs on the GPU, computes the v3 onion address for each, and
stops when it finds addresses starting with a chosen prefix.

Measured on an RTX 5060 (Blackwell GB206, sm_120): **3.40 G keys/s** sustained —
3.7× v1.0.0 on the same card, and about 60× mkp224o on a Ryzen 7 5700X, [measured on
the same machine](#comparison-with-mkp224o). An RTX 3060 12 GB (Ampere GA106, sm_86)
reaches 2.63 G keys/s, 4.5× v1.0.0.

Needs an NVIDIA GPU, the CUDA toolkit, and Linux.

## Download

Pre-built binaries are on the [releases
page](https://github.com/NIKIB0Y/onion-gpu/releases). They statically link the CUDA
runtime, so **you only need an NVIDIA driver — not the CUDA toolkit**. The Linux
binary links nothing outside glibc itself (`libc`, `libm`, `libpthread`, `librt`,
`libdl`) and needs glibc 2.29 or newer; the Windows build links the CRT statically.
Both carry GPU code for `sm_50, 60, 70, 80, 90, 100, 120` — every major architecture
from Maxwell (GTX 900) through Blackwell (RTX 50xx) — plus PTX so future cards work
by JIT.

| File | For |
|------|-----|
| `onion-gpu-linux-x86_64.tar.gz` | any x86-64 Linux with glibc 2.29+ (Ubuntu 20.04+, Debian 11+, RHEL 9+) |
| `onion-gpu-windows-x86_64.zip` | Windows 10/11 x64 |

```bash
tar xzf onion-gpu-linux-x86_64.tar.gz && cd onion-gpu-linux-x86_64
./onion-gpu -n 1 -o keys vanity
```

On Windows, unzip and run `onion-gpu.exe -n 1 -o keys vanity`.

The Linux binary is executed on an RTX 5060 before release: self-tests pass and a
generated key is checked with `verify.py`.

The Windows binary is **never executed before release** — no CI runner has an NVIDIA
GPU. What is checked is that it compiles, that it is a valid PE32+ console
executable, that its embedded device-code section is present and complete, and that
it really does import `BCryptGenRandom` and `VirtualLock`. Its actual runtime
behaviour on Windows is untested; please report anything that misbehaves.

## Quick start (from source)

```bash
make                                  # targets your GPU automatically
./onion-gpu -n 1 -o keys vanity       # 6 characters: about a second
python3 verify.py keys                # independent check of what was written
```

## Usage

```
./onion-gpu [options] <prefix>

  -n <count>   stop after finding <count> addresses (default: 1)
  -o <dir>     output directory for key files (default: current directory)
  --bench      run one kernel launch and report throughput and hit rate
  prefix       desired prefix, base32 characters only: a-z and 2-7 (case-insensitive)

Examples:
  ./onion-gpu vani
  ./onion-gpu -n 5 -o /var/lib/tor/keys mysite
```

Three files are written per address, named after it:

| File | Mode | Contents |
|------|------|----------|
| `<addr>_hs_ed25519_secret_key` | 0600 | Tor `hs_ed25519_secret_key` (32-byte header + clamped scalar + nonce) |
| `<addr>_hs_ed25519_public_key` | 0644 | Tor `hs_ed25519_public_key` (32-byte header + 32-byte pubkey) |
| `<addr>_hostname` | 0644 | the full `.onion` hostname |

### Deploying one

Tor wants these three files under fixed names in the `HiddenServiceDir`:

```bash
install -d -m 700 /var/lib/tor/myservice
cp <addr>_hs_ed25519_secret_key /var/lib/tor/myservice/hs_ed25519_secret_key
cp <addr>_hs_ed25519_public_key /var/lib/tor/myservice/hs_ed25519_public_key
cp <addr>_hostname              /var/lib/tor/myservice/hostname
chown -R tor:tor /var/lib/tor/myservice
chmod 600 /var/lib/tor/myservice/*
```

Tor refuses a `HiddenServiceDir` with group or other permissions, so the directory
must be `700` and owned by the user Tor runs as.

### Verifying a key independently

```bash
python3 verify.py <dir>
```

`verify.py` re-derives everything on the CPU in pure Python — no code shared with
the CUDA implementation — and checks that the secret scalar really does produce the
published address, that the scalar is clamped, and that the secret key file is not
readable by other users.

## Building

Requires an NVIDIA GPU and the CUDA toolkit (12.8 or newer for `sm_120`; older
toolkits are fine for older architectures). No other dependencies — `verify.py`
uses only the Python standard library.

```bash
make
```

That targets the GPU in your machine automatically (`-arch=native`). To choose
explicitly, or to build on a machine with no GPU:

```bash
make ARCH=sm_89       # one architecture: sm_75 Turing, sm_86 RTX 30xx,
                      # sm_89 RTX 40xx, sm_90 H100, sm_120 RTX 50xx
make ARCH=all-major   # every architecture the toolkit knows (larger binary)
```

On distributions where `nvcc` is not on `PATH`, add `NVCC=/opt/cuda/bin/nvcc`.

### Windows

There is no makefile for Windows; build directly with `nvcc` from a Developer
Command Prompt (Visual Studio C++ tools are required by `nvcc` itself):

```
nvcc -arch=native -cudart static -Xcompiler "/O2 /MT" -I. -o onion-gpu.exe main.cu
```

Host optimisation comes from `/O2` (the MSVC spelling of `-O3`) and device code is
optimised by default, so no `-O` flag is needed.

Note that CUDA is picky about the Visual Studio version: CUDA 12.9 rejects Visual
Studio 18 with *"unsupported Microsoft Visual Studio version"*. Either use a CUDA
release that lists your VS version as supported, or pass
`-allow-unsupported-compiler` at your own risk.

Use `-arch=all-major` in place of `-arch=native` to build a binary that runs on any
GPU rather than only the one in the build machine.

## Compatibility

Developed on an RTX 5060 (Blackwell, sm_120) and an RTX 3060 (Ampere, sm_86), with
CUDA 13.4 and 13.5 on Linux. Compilation is verified for sm_75 through sm_120;
**execution has only been tested on those two cards**, so treat other GPUs as
untested rather than unsupported.

- **Linux and Windows.** Entropy comes from `getrandom(2)` on Linux and
  `BCryptGenRandom` on Windows; memory locking uses `mlock` / `VirtualLock`. macOS
  has no CUDA support at all any more. Note that Windows builds cannot apply POSIX
  `0600` permissions to the secret key file — see [SECURITY.md](SECURITY.md).
- **Any CUDA-capable NVIDIA GPU** in principle — nothing architecture-specific is
  used, and `make` targets whatever card you have. Note that CUDA 13 dropped
  Maxwell, Pascal and Volta (sm_50–sm_70); those need CUDA 12.x. Blackwell
  (sm_120) needs CUDA 12.8 or newer.
- **About 1.3 GB of VRAM** on the 30-SM RTX 5060. Each thread holds three
  `GROUP_NP`-entry arrays in local memory (~26 KB at the default `GROUP_NP=256`),
  and the driver reserves that for every thread slot the device can hold (1536 per
  SM on both cards) — so the requirement scales with SM count, not with the launch
  size. On a card with little memory, build with `-DGROUP_NP=128` to halve it, for
  about 3% less speed on the RTX 5060. If the card cannot hold it, the program stops
  with how much it needed and the `-DGROUP_NP` to rebuild with, not silent
  corruption.
- **What adapts to the GPU and what does not.** At run time, the grid is six full
  waves of the GPU it runs on, and the groups per thread are calibrated over the
  first few launches so that a launch takes ~1.75 s — or ~0.9 s on a GPU with a
  kernel time limit, i.e. one driving a display (Windows kills kernels after 2 s by
  default). `GROUP_NP=256` and 3 blocks/SM are fixed at compile time — the first
  sizes per-thread arrays, the second sets the register budget. The best values
  differ between cards: see [Tuning](#tuning).

## Correctness checks

Three self-tests run at every startup, all of them fatal on failure:

1. Scalar 1 maps to the Ed25519 base point.
2. RFC 8032 test vector 1 reproduces the published public key.
3. **Differential test of the search itself.** For a random scalar `s`, three
   whole groups of the search — the paired additions, the two steps between group
   centres and the batch inversions — produce 1 539 affine y-coordinates (at
   `GROUP_NP=256`), and a second kernel independently recomputes `s + 8i` for every
   `i` with full double-and-add scalar multiplication. Every value must agree, and
   so must the prefix-test word computed from each. This is what catches a bug in
   the fast path, which would otherwise show up only as a search that silently
   finds fewer addresses than it should.

Beyond startup, every candidate is re-derived from its final scalar by full
double-and-add and cross-checked against the incremental chain before it is
reported, so a chain bug or a transient GPU fault cannot emit a key that does not
match its address. The host then re-derives the address from the public key with
its own SHA3-256 and base32 and refuses to write anything on a mismatch.

`--bench` also reports the number of matches found in one launch against the
expected count, which is the check that the prefix test is neither too strict nor
too loose.

## Security notes

- **Key material comes from the kernel CSPRNG.** Every launch draws a fresh 32-byte
  root via `getrandom(2)`, and each thread derives its seed as
  `SHA-512(root ⊕ thread id ⊕ launch index)`, with the thread id and launch index at
  disjoint byte offsets so no two threads can collide. The root never leaves memory
  and is zeroed after use.
- **Do not generate long-term keys with a version of this program that seeds from
  the clock.** Until this was fixed, the only entropy was `time(NULL)`: two runs
  started in the same second produced byte-identical keys, and anyone who knew the
  address and roughly when it was made could re-derive the secret key in a feasible
  search. Addresses generated that way should not be used as a service identity.
- Secret key files are `0600` regardless of umask, are created with `O_EXCL` so an
  existing key is never overwritten, and are `fsync`ed before being reported. A
  failed write removes the partial key set instead of leaving one behind.
- Secret scalars in host memory are `mlock`ed where permitted and zeroed as soon as
  they have been written.
- Each emitted key gets its own signing nonce, so keys walked by the same thread
  share nothing but a discarded root.
- Scalars are rejected unless they are already in clamped form. Tor re-clamps on
  load, so a non-clamped scalar would be silently altered and would no longer match
  the published address.
- **Not constant-time.** Scalar multiplication branches on secret bits. That is
  acceptable here — the scalar is random, local, and discarded unless it matches —
  but **do not reuse this code for Ed25519 signing.**

## How it works

Each GPU thread draws one seed and does **one** full scalar multiplication to get a
starting point `C`, in affine coordinates. It then covers the scalars around it in
*groups*: `C` itself and `C ± Qᵢ` for `Qᵢ = 8i·B`, `i = 1…GROUP_NP`, taken from a
table built once at startup. Each group of `2·GROUP_NP + 1` keys needs exactly one
field inversion, and its last step moves `C` forward by `8·(2·GROUP_NP + 1)·B` to
the next group. Every step is a multiple of 8, so every scalar stays clamped.

Four things make the inner loop cheap:

**Paired affine additions.** On `a = −1` twisted Edwards, with
`k = d·x_C·y_C·xᵢ·yᵢ`,

```
y(C + Qᵢ) = (y_C·yᵢ + x_C·xᵢ) / (1 − k)
y(C − Qᵢ) = (y_C·yᵢ − x_C·xᵢ) / (1 + k)
```

so the two keys of a pair share their three products (`d·xᵢ·yᵢ` is in the table,
`x_C·y_C` is computed once per group), and `x` is never needed. The Ed25519
addition law is complete — `d` is not a square — so neither denominator can
vanish. This is the trick secp256k1 vanity searchers use to compute `P + iG` and
`P − iG` together, applied to Edwards y-coordinates. The step to the next centre
needs `x` as well, and rides along in the same batch as two more quotients.

**Montgomery's trick fused into the forward pass.** Rather than storing the
denominators and their running products separately, the forward pass stores
`W_j = num_j · prefix_{j−1}`, where `prefix_j` is the product of the first `j`
denominators. The backward pass is then

```
y_j = W_j · inv        (inv = 1/prefix_j on entry)
inv = inv · den_j      (leaves 1/prefix_{j-1} for the next step)
```

because `W_j / prefix_j = num_j / den_j`. Each pair stores `W₊`, `W₋` and `k` —
both denominators are rebuilt from `k` for free — so 48 bytes of local memory per
key.

**Radix 2³² with hardware carries in the search loop.** The loop works on eight
full 32-bit limbs (`fe25519_32.cuh`): a product is 64 `mad.lo.cc` / `madc.hi.cc`
pairs, which `ptxas` fuses into one `IMAD.WIDE.U32.X` each, and the carries ride
the hardware carry flag instead of being shifted and masked out of 64-bit
accumulators. Products whose word position is odd go to a second accumulator one
word lower, so that every 64-bit product lands in an aligned register pair;
misaligned pairs had cost a `MOV` per word. Reduction uses 2²⁵⁶ ≡ 38 and
2²⁵⁵ ≡ 19 and leaves every product below 2²⁵⁵ + 1 501. A multiply is ~145
instructions, against ~255 for the 10-limb one in the same micro-benchmark. The
algorithm and every carry bound were checked word for word against a bit-exact
model on 220 000 inputs, and on the GPU against the 10-limb arithmetic on 13 M. A
second, independent check translated the PTX to C++ with an explicit carry flag and
compared 300 000 input pairs with Python integers: no mismatch and no lost carry.

The one inversion per group runs in radix 2³² too, with a dedicated square: each
cross product once, doubled by a carry-free funnel shift, plus the eight limb
squares — 36 products instead of 64, ~132 instructions. Its chains are generated
from the same description as a bit-exact model that checked them on 400 000
inputs; on the GPU it matched the 10-limb square on 13 M inputs and the 10-limb
inversion on 65 536.

**The 10-limb arithmetic everywhere else.** Scalar multiplication and the
candidate path keep ref10's 10 limbs of 25.5 bits, converted at the boundaries
(once per table entry and per thread start). Keeping them independent of the
search arithmetic is deliberate: the startup differential test and the candidate
re-derivation check one implementation against the other. A
10-limb product is 100 signed 32×32→64 multiply-adds, one `IMAD.WIDE` each, with
the 19× and 2× pre-multiplied operands as `int32`. That needs ref10's rounding
carries (centred limbs), because the projective formulas widen coordinates. LLVM
rewrites `sext(19·g)` as `19·sext(g)` and loses the 32-bit pattern whenever an
operand is an earlier product still in registers, so the products are pinned with
PTX `mul.wide.s32` / `mad.wide.s32`. Squarings use a dedicated 55-product routine.

**No base32 in the hot loop.** The address is base32 taken MSB-first over the byte
stream, so address character *i* occupies bit positions `[5i, 5i+5)` of the public
key, and characters 0–11 lie in its first 8 bytes. In radix 2³² those are simply
the two low limbs of `y`, exact unless `y ≥ p` — the multiply leaves `y` below
2²⁵⁵ + 1 501, so that has probability about 2⁻²⁴⁴ and would only skip a key. The
prefix mask and target are byte-swapped
once on the host, so a prefix test of up to 12 characters is a single masked 64-bit
compare on that word — no reduction, no encoding, no per-character loop. Only the
x-sign bit and the checksum need more, and neither affects the first 49
characters, so `x` is never computed at all until a candidate hits: the sign bit
lands at stream position `31·8 = 248`, inside character 49, and the checksum starts
at character 51.

Longer prefixes still work — anything past the 12-character window is checked on the
(rare) candidate path, which recomputes the full public key, checksum and address.

Cost per key, in field multiplies:

| Step | Multiplies |
|------|-----------|
| three products shared by each pair | 1.5 |
| `W` and running product (two per pair) | 2 |
| `y` and inverse update (two per pair) | 2 |
| `fe32_invert` and the centre step, amortised over 513 keys | ~0.5 |
| **total** | **~6.0** |

against ~11.7 for the previous projective chain (7 for the mixed addition alone),
and each multiply is now also ~40% cheaper.

## Performance

| | RTX 5060 | RTX 3060 12 GB |
|--|----------|----------------|
| Architecture | Blackwell GB206, sm_120, 30 SMs | Ampere GA106, sm_86, 28 SMs |
| v1.0.0, sustained | 909 M keys/s | 590 M keys/s |
| **v1.1.0, sustained (60 s search)** | **3.40 G keys/s** | **2.63 G keys/s** |
| v1.1.0, single launch (`--bench`) | 3.32 G keys/s | ~2.63 G keys/s |
| Speed-up | 3.7× | 4.5× |
| Grid | 540 blocks × 128 threads | 504 blocks × 128 threads |
| `GROUP_NP` | 256 (default) | 512 |
| Groups per thread, sized automatically | 84 | 68 |
| Launch duration | ~0.9 s (drives a display) | ~1.75 s |
| VRAM | ~1.3 GB | ~2.1 GB |
| Power during a search | 145 W (the card's limit) | 170 W (the card's limit) |
| Toolkit | CUDA 13.5 | CUDA 13.4 |

The RTX 3060 was measured by [@martinboca](https://github.com/martinboca), who wrote
this version's search; it used `GROUP_NP=512`, which was ~3% faster there than the
default of 256. On the RTX 5060 the two are equally fast, and 256 needs half the
memory.

Expected attempts for an *n*-character prefix is 32ⁿ; at 3.40 G keys/s:

| Prefix | Expected time |
|--------|---------------|
| 4 chars | 0.3 ms |
| 5 chars | 10 ms |
| 6 chars | 0.3 s |
| 7 chars | 10 s |
| 8 chars | 5.4 min |
| 9 chars | 2.9 h |
| 10 chars | 3.8 days |

### How it got here

Up to v1.0.0, on the RTX 5060:

| Step | Technique | Keys/s |
|------|-----------|--------|
| Baseline | full scalar mult per key | 2.6 M |
| + incremental adds | one `ge_add` per key instead | ~60 M |
| + batch inversion, N=4 | Montgomery's trick | ~157 M |
| + register tuning | `__noinline__` on heavy callees, `unroll 1` on the save loops | ~172 M |
| + N=256 | amortise `fe_invert` further | 617 M |
| + cached affine step, fused prefix product, masked prefix test | measured together at the old N=256 tuning | ~840 M |
| + retuned: N=384, 3 blocks/SM, 16 896 keys/thread | | **917 M** |

From v1.0.0 to v1.1.0, on the RTX 5060. Each row is a commit on top of the one
before, as the mean of two 4 s searches; differences under ~2% are close to the
noise:

| Step | Keys/s |
|------|--------|
| v1.0.0 | 910 M |
| + grid sized to whole waves | 943 M |
| + `int32` pre-multiplied operands, rounding carries | 1 257 M |
| + dedicated squaring | 1 266 M |
| + paired affine additions, `GROUP_NP = 512` | 1 610 M |
| + products pinned to `IMAD.WIDE` in PTX | 2 344 M |
| + search loop in radix 2³² with hardware carries | 3 204 M |
| + groups per launch sized at run time | 3 273 M |
| + per-group inversion in radix 2³², with a dedicated square | **3 345 M** |

`GROUP_NP = 256` then halves the memory at the same speed (3 335 against 3 329 M,
four runs each).

The same work on the RTX 3060, each row measured with `--bench` on top of the one
before, including two steps that were later replaced:

| Step | Keys/s |
|------|--------|
| v1.0.0 | 588 M |
| + grid sized to whole waves (504 blocks, not 512) | 600 M |
| + `int32` pre-multiplied operands, rounding carries, dedicated squaring | 809 M |
| + paired affine additions, `GROUP_NP = 256` | 1 038 M |
| + `GROUP_NP = 512` | ~1 085 M |
| + products pinned to `IMAD.WIDE` in PTX | ~1 660 M |
| + floor carries in the hot loop | ~1 760 M |
| + prefix word straight from the limbs | ~1 780 M |
| + 68 groups per launch instead of 17 (amortises the per-thread setup) | ~1 875 M |
| + search loop in radix 2³² with hardware carries | ~2 590 M |
| + groups per launch sized at run time (no change on this card) | ~2 590 M |
| + per-group inversion in radix 2³², with a dedicated square | **~2 630 M** |

The gains depend on the order: pinning the products pays off here because the
paired-addition loop feeds products straight into the next multiply, which is
where the compiler had been losing the 32-bit pattern.

Where the time went on the RTX 3060, from Nsight Compute before the last four rows:
the kernel is latency-bound, not bandwidth-bound — DRAM throughput is 46%, while 168
registers per thread allow only 12 warps per SM (25% occupancy) and the schedulers
find a ready warp 45% of the time. `ptxas` also splits each multiply's `mad.wide`
chains into pairs of `IMAD.WIDE` joined by three-input adds, to shorten their
latency; with the carry chain, 64-bit adds are about 110 of `fe_mul`'s ~290
instructions.

Tried on the RTX 3060 and dropped:

- **Carrying all ten limbs in parallel** (two passes instead of the 12-step
  serial chain) to shorten that latency: 9% more instructions in the hot loop and
  5% slower — `ptxas` already overlaps the serial chain with independent work.
- **More warps per SM.** Registers are split across the SM's four schedulers, so
  the only steps are 12 warps at 168 registers and 16 at 128. At 128 the hot loops
  themselves spill (the backward loop's local-memory operations go from 41 to 100
  per iteration), at ~1 550 M keys/s with any block shape. Moving the per-thread
  setup into its own kernel would not change that, so it was not built.
- **Fewer, longer-running threads.** One full wave fills the GPU, so one wave with
  six times the groups (same keys per launch) should pay the per-thread setup six
  times less. It was 3.6% slower: with a single wave every block runs the same
  phase at the same time (all inverting, then all storing, then all loading). Three
  waves were 1% slower, twelve 1.2% and twenty-four 3%, so six it is.

### Tuning

The best settings depend on the card, so re-sweep them with `--bench` on yours. Two
examples of how much they differ:

- **`MIN_BLOCKS_PER_SM=4`** (16 warps per SM at 128 registers) is the setting that was
  ~14% slower on the RTX 3060. On the RTX 5060 it is ~4% *faster* (3 427 against
  3 302 M keys/s). The default stays at 3, which loses less on the wrong card.
- **`WAVES`** from 1 to 24 made no difference beyond the noise on the RTX 5060.

The knobs can be overridden at compile time without editing the source:
`GROUP_NP`, `GROUPS` (0, the default, sizes it at run time), `TARGET_LAUNCH_MS`
(1750) and `WATCHDOG_LAUNCH_MS` (900) for that sizing, `BLOCKS` (0, the default,
sizes the grid at run time), `WAVES`, `THREADS_PER_BLOCK`, `MIN_BLOCKS_PER_SM`,
`FAST_CHARS`. For example `make -B NVCCFLAGS=-DMIN_BLOCKS_PER_SM=4` (`-B` forces
the rebuild, since make does not notice changed flags), or
`nvcc -DMIN_BLOCKS_PER_SM=4 ...` on Windows.

## Comparison with mkp224o

The onion-gpu figures are v1.1.0 on the RTX 5060. The mkp224o figures are from the
same machine, measured for v1.0.0 and not re-run since.

[mkp224o](https://github.com/cathugger/mkp224o) is the standard CPU vanity
generator. Measured on this machine (commit `5172c0f`, 2024-02-15) against an
AMD Ryzen 7 5700X (8 cores / 16 threads), built `-O3 -march=native` with
`--enable-intfilter --enable-binsearch`:

| ed25519 backend | Keys/s |
|-----------------|--------|
| `amd64-64-24k`  | **56.1 M** |
| `donna` (default) | 50.2 M |
| `amd64-51-30k`  | 45.8 M |
| `donna-sse2`    | 29.1 M |

16 threads beat 8 (55.8 vs 49.8 M/s), 24 gained nothing, and the default
`batchnum` of 2048 was optimal (512 → 54.5, 8192 → 54.6). So mkp224o's best on
this CPU is ~56 M keys/s.

| Implementation | Hardware | Keys/s |
|----------------|----------|--------|
| mkp224o, `amd64-64-24k`, 16 threads | Ryzen 7 5700X | 56 M |
| **onion-gpu** | RTX 5060 | **3 398 M** |

**~60× faster** on one mid-range consumer GPU.

The two tools report the same unit. mkp224o's `calc/sec` was cross-checked against
its own wall-clock time to find 60 five-character addresses: 55.4 M/s self-reported
vs 55.9 M/s implied by `60 × 32⁵ / t`, agreeing within 1%. (A first attempt with 20
keys came out 60% slow — at n=20 the relative spread of a geometric distribution is
~22%, so that was noise, not a discrepancy.)

Head-to-head on the identical task — 60 addresses with a five-character prefix,
wall clock, including process startup and writing every key file:

| | Time | Implied keys/s |
|--|------|----------------|
| mkp224o | 36.0 s | 56 M |
| onion-gpu (mean of 8 runs) | 0.84 s | 2 400 M |

**~43× on wall clock.** That is less than the sustained ratio because the search itself
needs only ~0.6 s here; the rest is startup, the self-tests, the short calibrating
launches and writing 180 files. The keys/s counter is checked separately by `--bench`,
which compares matches found with matches expected: 276 784 against 277 020 over two
runs with two-character prefixes.

The GPU drew 145 W during a search. CPU package power could not be read
(`intel-rapl` energy counters need root on this kernel), so no keys-per-joule
comparison is claimed.

## Cryptographic details

- Curve: **Ed25519** (twisted Edwards, `a = -1`, `d = -121665/121666 mod p`,
  `p = 2²⁵⁵ − 19`)
- Field arithmetic: radix 2³² with hardware carry chains in the search loop and
  its per-group inversion (`fe25519_32.cuh`; carry bounds in the comments above
  `fe32_mul` and `fe32_sq`), and the 10-limb 25.5-bit ref10 representation for
  scalar multiplication and the candidate path. There, products are signed 32×32→64
  with the 19× and 2× factors pre-multiplied into `int32` operands, accumulated in
  64-bit; the limb widths that keep those operands inside `int32` are worked out
  at the top of `fe25519.cuh` and above `ge_p1p1_to_p3`.
- Key derivation: `SHA-512(seed)[0:32]`, clamped per RFC 8032 §5.1.5.
- Onion address: `base32(pubkey ‖ sha3_256(".onion checksum" ‖ pubkey ‖ 0x03)[0:2] ‖ 0x03)`

## License

MIT — see [LICENSE](LICENSE).

## Acknowledgements

- The setup and candidate-path field arithmetic follows the 10-limb `ref10` representation from Daniel J.
  Bernstein's Ed25519 reference implementation (SUPERCOP, public domain).
- [mkp224o](https://github.com/cathugger/mkp224o) by cathugger is the established
  CPU implementation, and the reference this project is measured against. No code
  is shared with it.
- [@martinboca](https://github.com/martinboca) wrote the search that makes v1.1.0
  3.7–4.5× faster: the paired affine additions, the radix-2³² field arithmetic and the
  automatic launch sizing
  ([#1](https://github.com/NIKIB0Y/onion-gpu/pull/1)).
- Security reporting and known limitations: [SECURITY.md](SECURITY.md).
