**3.7× faster than v1.0.0 on an RTX 5060 and 4.5× on an RTX 3060**, thanks to
[@martinboca](https://github.com/martinboca), who rewrote the search in
[#1](https://github.com/NIKIB0Y/onion-gpu/pull/1).

| GPU | v1.0.0 | v1.1.0 |
|-----|--------|--------|
| RTX 5060 | 909 M keys/s | **3.40 G keys/s** |
| RTX 3060 12 GB (measured by @martinboca, `GROUP_NP=512`) | 590 M keys/s | **2.63 G keys/s** |

An 8-character prefix now takes about 5.4 minutes on average on an RTX 5060, down from
about 20.

### What changed

- **Faster search:** keys are computed in pairs around a shared point, with new 32-bit
  field arithmetic that uses the GPU's hardware carries.
- **Adapts to your GPU:** the amount of work per launch is sized automatically, with
  shorter launches (~0.9 s) on a GPU that drives a display.
- **Less memory:** about 1.3 GB of VRAM on an RTX 5060, down from 1.6 GB.
- **Clearer errors:** if the GPU has too little memory, the program says how much it
  needed and how to rebuild it.
- **Stronger self-test:** the startup check now covers 1,539 consecutive keys instead
  of 768.
- **Building from source:** the `BINV_N` and `INNER_BATCH` options are replaced by
  `GROUP_NP` and `GROUPS`, and `make` accepts extra options through `NVCCFLAGS`. See
  Tuning in the README.

Key generation still draws from the operating system's random number generator, and the
key file format is unchanged. Keys made with v1.0.0 remain valid.

## Downloads

Pre-built binaries. Both statically link the CUDA runtime, so **you do not need the
CUDA toolkit** — only an NVIDIA driver.

| Download | For |
|----------|-----|
| `onion-gpu-linux-x86_64.tar.gz` | any x86-64 Linux with glibc 2.29+ (Ubuntu 20.04+, Debian 11+, RHEL 9+) |
| `onion-gpu-windows-x86_64.zip` | Windows 10/11 x64 |

Both contain GPU code for `sm_50, 60, 70, 80, 90, 100, 120` — every major
architecture from Maxwell (GTX 900) through Blackwell (RTX 50xx) — plus PTX so future
GPUs work by JIT. The Linux binary links nothing outside glibc (`libc`, `libm`,
`libpthread`, `librt`, `libdl`) and needs glibc 2.29+; the Windows build links the
CRT statically.

### Linux

```bash
tar xzf onion-gpu-linux-x86_64.tar.gz
cd onion-gpu-linux-x86_64
./onion-gpu -n 1 -o keys vanity
python3 verify.py keys
```

### Windows

Unzip and run from PowerShell or cmd:

```
onion-gpu.exe -n 1 -o keys vanity
```

### Verify your download

```bash
sha256sum -c SHA256SUMS.txt
```

### What has actually been tested

The **Linux** binary is run and verified on an RTX 5060 before release: the built-in
self-tests pass and generated keys are checked with `verify.py`.

The **Windows** build is never executed before release — GitHub's runners have no
NVIDIA GPU and the author has no Windows machine. What is verified: it compiles, it
is a valid PE32+ console executable, its embedded device-code section is complete,
and it does import `BCryptGenRandom` and `VirtualLock`. Its runtime behaviour is
untested, so please open an issue if anything misbehaves.

See SECURITY.md for one real Windows limitation: the build cannot apply POSIX `0600`
permissions to the secret key file, so keep generated keys in a directory only your
account can read.
