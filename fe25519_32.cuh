#pragma once
#include <stdint.h>
#include "fe25519.cuh"

// -------------------------------------------------------------------------
// GF(2^255-19) in radix 2^32: eight 32-bit limbs, little-endian, with the
// carries on the hardware carry flag (PTX add.cc / madc chains).  Used by the
// search loop and its per-group inversion.  Scalar multiplication and the
// candidate path keep the 10-limb arithmetic of fe25519.cuh, so the self-test
// and the candidate re-derivation check one implementation against the other.
//
// Values are weakly reduced: any value below 2^256.  fe32_mul and fe32_sq
// return values below 2^255 + 1501, which fe32_low8 relies on.  The carry flag
// does not survive between asm statements, so every carry chain is a single
// statement.
// -------------------------------------------------------------------------
typedef uint32_t fe32[8];

__device__ __forceinline__ void fe32_copy(fe32 h, const fe32 f) {
    for (int i = 0; i < 8; i++) h[i] = f[i];
}

// acc[base .. base+7] += f[j], f[j+2], f[j+4], f[j+6] times w, each product's
// lo/hi words in an aligned (even, odd) pair so that ptxas can do it as one
// IMAD.WIDE.U32.X; the carry out lands in acc[base+8].
#define FE32_ROW_CHAIN(acc, base, j, w)                                        \
    asm("mad.lo.cc.u32  %0, %9,  %13, %0;\n\t"                                 \
        "madc.hi.cc.u32 %1, %9,  %13, %1;\n\t"                                 \
        "madc.lo.cc.u32 %2, %10, %13, %2;\n\t"                                 \
        "madc.hi.cc.u32 %3, %10, %13, %3;\n\t"                                 \
        "madc.lo.cc.u32 %4, %11, %13, %4;\n\t"                                 \
        "madc.hi.cc.u32 %5, %11, %13, %5;\n\t"                                 \
        "madc.lo.cc.u32 %6, %12, %13, %6;\n\t"                                 \
        "madc.hi.cc.u32 %7, %12, %13, %7;\n\t"                                 \
        "addc.u32       %8, %8, 0;"                                            \
        : "+r"(acc[(base)+0]), "+r"(acc[(base)+1]), "+r"(acc[(base)+2]),       \
          "+r"(acc[(base)+3]), "+r"(acc[(base)+4]), "+r"(acc[(base)+5]),       \
          "+r"(acc[(base)+6]), "+r"(acc[(base)+7]), "+r"(acc[(base)+8])        \
        : "r"(f[(j)+0]), "r"(f[(j)+2]), "r"(f[(j)+4]), "r"(f[(j)+6]), "r"(w))

// t = E + O * 2^32: the two half-accumulators of a product, merged.  The
// product is below 2^512, so nothing is carried past word 15.
__device__ __forceinline__ void fe32_combine(uint32_t t[16], const uint32_t E[17],
                                             const uint32_t O[17]) {
    t[0] = E[0];
    asm("add.cc.u32  %0,  %15, %30;\n\t"
        "addc.cc.u32 %1,  %16, %31;\n\t"
        "addc.cc.u32 %2,  %17, %32;\n\t"
        "addc.cc.u32 %3,  %18, %33;\n\t"
        "addc.cc.u32 %4,  %19, %34;\n\t"
        "addc.cc.u32 %5,  %20, %35;\n\t"
        "addc.cc.u32 %6,  %21, %36;\n\t"
        "addc.cc.u32 %7,  %22, %37;\n\t"
        "addc.cc.u32 %8,  %23, %38;\n\t"
        "addc.cc.u32 %9,  %24, %39;\n\t"
        "addc.cc.u32 %10, %25, %40;\n\t"
        "addc.cc.u32 %11, %26, %41;\n\t"
        "addc.cc.u32 %12, %27, %42;\n\t"
        "addc.cc.u32 %13, %28, %43;\n\t"
        "addc.u32    %14, %29, %44;"
        : "=r"(t[1]), "=r"(t[2]), "=r"(t[3]), "=r"(t[4]), "=r"(t[5]),
          "=r"(t[6]), "=r"(t[7]), "=r"(t[8]), "=r"(t[9]), "=r"(t[10]),
          "=r"(t[11]), "=r"(t[12]), "=r"(t[13]), "=r"(t[14]), "=r"(t[15])
        : "r"(E[1]), "r"(E[2]), "r"(E[3]), "r"(E[4]), "r"(E[5]),
          "r"(E[6]), "r"(E[7]), "r"(E[8]), "r"(E[9]), "r"(E[10]),
          "r"(E[11]), "r"(E[12]), "r"(E[13]), "r"(E[14]), "r"(E[15]),
          "r"(O[0]), "r"(O[1]), "r"(O[2]), "r"(O[3]), "r"(O[4]),
          "r"(O[5]), "r"(O[6]), "r"(O[7]), "r"(O[8]), "r"(O[9]),
          "r"(O[10]), "r"(O[11]), "r"(O[12]), "r"(O[13]), "r"(O[14]));

}

// h = t mod p for a 512-bit t, h < 2^255 + 1501, using 2^256 = 38 and
// 2^255 = 19 (mod p):
//     r = t_lo + 38 * t_hi              < 39 * 2^256, as r[0..7] + r8 * 2^256
//     q = r >> 255 = 2*r8 + top bit     <= 79
//     h = (r mod 2^255) + 19*q          < 2^255 + 1501, no carry out
__device__ __forceinline__ void fe32_reduce512(fe32 h, uint32_t t[16]) {
    uint32_t r8;
    asm("mad.lo.cc.u32  %0, %9,  38, %0;\n\t"
        "madc.lo.cc.u32 %1, %10, 38, %1;\n\t"
        "madc.lo.cc.u32 %2, %11, 38, %2;\n\t"
        "madc.lo.cc.u32 %3, %12, 38, %3;\n\t"
        "madc.lo.cc.u32 %4, %13, 38, %4;\n\t"
        "madc.lo.cc.u32 %5, %14, 38, %5;\n\t"
        "madc.lo.cc.u32 %6, %15, 38, %6;\n\t"
        "madc.lo.cc.u32 %7, %16, 38, %7;\n\t"
        "addc.u32       %8, 0, 0;"
        : "+r"(t[0]), "+r"(t[1]), "+r"(t[2]), "+r"(t[3]),
          "+r"(t[4]), "+r"(t[5]), "+r"(t[6]), "+r"(t[7]), "=r"(r8)
        : "r"(t[8]), "r"(t[9]), "r"(t[10]), "r"(t[11]),
          "r"(t[12]), "r"(t[13]), "r"(t[14]), "r"(t[15]));
    asm("mad.hi.cc.u32  %0, %8,  38, %0;\n\t"
        "madc.hi.cc.u32 %1, %9,  38, %1;\n\t"
        "madc.hi.cc.u32 %2, %10, 38, %2;\n\t"
        "madc.hi.cc.u32 %3, %11, 38, %3;\n\t"
        "madc.hi.cc.u32 %4, %12, 38, %4;\n\t"
        "madc.hi.cc.u32 %5, %13, 38, %5;\n\t"
        "madc.hi.cc.u32 %6, %14, 38, %6;\n\t"
        "madc.hi.u32    %7, %15, 38, %7;"
        : "+r"(t[1]), "+r"(t[2]), "+r"(t[3]), "+r"(t[4]),
          "+r"(t[5]), "+r"(t[6]), "+r"(t[7]), "+r"(r8)
        : "r"(t[8]), "r"(t[9]), "r"(t[10]), "r"(t[11]),
          "r"(t[12]), "r"(t[13]), "r"(t[14]), "r"(t[15]));

    const uint32_t q = (r8 << 1) | (t[7] >> 31);
    t[7] &= 0x7fffffffu;
    asm("mad.lo.cc.u32  %0, %8, 19, %0;\n\t"
        "addc.cc.u32    %1, %1, 0;\n\t"
        "addc.cc.u32    %2, %2, 0;\n\t"
        "addc.cc.u32    %3, %3, 0;\n\t"
        "addc.cc.u32    %4, %4, 0;\n\t"
        "addc.cc.u32    %5, %5, 0;\n\t"
        "addc.cc.u32    %6, %6, 0;\n\t"
        "addc.u32       %7, %7, 0;"
        : "+r"(t[0]), "+r"(t[1]), "+r"(t[2]), "+r"(t[3]),
          "+r"(t[4]), "+r"(t[5]), "+r"(t[6]), "+r"(t[7])
        : "r"(q));
    #pragma unroll
    for (int i = 0; i < 8; i++) h[i] = t[i];
}

// h = f * g mod p, h < 2^255 + 1501.  Inputs: any values below 2^256.
//
// Product.  f[j] * g[i] lands at word i+j.  Products with i+j even go to E,
// at their own position; those with i+j odd go to O, one word lower, so that
// in both arrays every lo/hi pair starts at an even index (a 64-bit product
// lives in an aligned register pair; misaligned pairs cost ptxas a MOV per
// word).  Each row is then two carry chains of four products:
//     i even:  E[i   .. i+7] <- f[0,2,4,6]     O[i   .. i+7] <- f[1,3,5,7]
//     i odd:   E[i+1 .. i+8] <- f[1,3,5,7]     O[i-1 .. i+6] <- f[0,2,4,6]
// A chain's final carry goes into a word that at that point holds at most one
// earlier carry, so it cannot overflow.  Then T = E + O * 2^32 and
// fe32_reduce512.
__device__ __forceinline__ void fe32_mul(fe32 h, const fe32 f, const fe32 g) {
    uint32_t E[17], O[17];
    #pragma unroll
    for (int i = 0; i < 17; i++) { E[i] = 0; O[i] = 0; }

    #pragma unroll
    for (int i = 0; i < 8; i += 2) {
        const uint32_t w0 = g[i], w1 = g[i + 1];
        FE32_ROW_CHAIN(E, i,     0, w0);
        FE32_ROW_CHAIN(O, i,     1, w0);
        FE32_ROW_CHAIN(E, i + 2, 1, w1);
        FE32_ROW_CHAIN(O, i,     0, w1);
    }

    uint32_t t[16];
    fe32_combine(t, E, O);
    fe32_reduce512(h, t);
}

// h = f^2 mod p, h < 2^255 + 1501.  Input: any value below 2^256.
//
// A square needs each cross product f[i]*f[j] (i < j) once, doubled, plus the
// eight f[i]^2: 36 products instead of 64.  The cross products use the same
// even/odd split as fe32_mul (thirteen chains of one to four products; each
// final carry lands in a word holding at most one earlier carry), the doubling
// is a funnel shift with no carries at all (the cross sum is below 2^511), and
// the squares add in one chain, f[i]^2 at the aligned pair (2i, 2i+1).
__device__ __forceinline__ void fe32_sq(fe32 h, const fe32 f) {
    uint32_t E[17], O[17];
    #pragma unroll
    for (int i = 0; i < 17; i++) { E[i] = 0; O[i] = 0; }
    const uint32_t *a = f;

    // row 0: a[0] * a[2, 4, 6] -> E[2..7], carry into E[8]
    asm("mad.lo.cc.u32  %0, %7, %10, %0;\n\t"
        "madc.hi.cc.u32 %1, %7, %10, %1;\n\t"
        "madc.lo.cc.u32 %2, %8, %10, %2;\n\t"
        "madc.hi.cc.u32 %3, %8, %10, %3;\n\t"
        "madc.lo.cc.u32 %4, %9, %10, %4;\n\t"
        "madc.hi.cc.u32 %5, %9, %10, %5;\n\t"
        "addc.u32       %6, %6, 0;"
        : "+r"(E[2]), "+r"(E[3]), "+r"(E[4]), "+r"(E[5]), "+r"(E[6]), "+r"(E[7]), "+r"(E[8])
        : "r"(a[2]), "r"(a[4]), "r"(a[6]), "r"(a[0]));
    // row 0: a[0] * a[1, 3, 5, 7] -> O[0..7], carry into O[8]
    asm("mad.lo.cc.u32  %0, %9, %13, %0;\n\t"
        "madc.hi.cc.u32 %1, %9, %13, %1;\n\t"
        "madc.lo.cc.u32 %2, %10, %13, %2;\n\t"
        "madc.hi.cc.u32 %3, %10, %13, %3;\n\t"
        "madc.lo.cc.u32 %4, %11, %13, %4;\n\t"
        "madc.hi.cc.u32 %5, %11, %13, %5;\n\t"
        "madc.lo.cc.u32 %6, %12, %13, %6;\n\t"
        "madc.hi.cc.u32 %7, %12, %13, %7;\n\t"
        "addc.u32       %8, %8, 0;"
        : "+r"(O[0]), "+r"(O[1]), "+r"(O[2]), "+r"(O[3]), "+r"(O[4]), "+r"(O[5]), "+r"(O[6]), "+r"(O[7]), "+r"(O[8])
        : "r"(a[1]), "r"(a[3]), "r"(a[5]), "r"(a[7]), "r"(a[0]));
    // row 1: a[1] * a[3, 5, 7] -> E[4..9], carry into E[10]
    asm("mad.lo.cc.u32  %0, %7, %10, %0;\n\t"
        "madc.hi.cc.u32 %1, %7, %10, %1;\n\t"
        "madc.lo.cc.u32 %2, %8, %10, %2;\n\t"
        "madc.hi.cc.u32 %3, %8, %10, %3;\n\t"
        "madc.lo.cc.u32 %4, %9, %10, %4;\n\t"
        "madc.hi.cc.u32 %5, %9, %10, %5;\n\t"
        "addc.u32       %6, %6, 0;"
        : "+r"(E[4]), "+r"(E[5]), "+r"(E[6]), "+r"(E[7]), "+r"(E[8]), "+r"(E[9]), "+r"(E[10])
        : "r"(a[3]), "r"(a[5]), "r"(a[7]), "r"(a[1]));
    // row 1: a[1] * a[2, 4, 6] -> O[2..7], carry into O[8]
    asm("mad.lo.cc.u32  %0, %7, %10, %0;\n\t"
        "madc.hi.cc.u32 %1, %7, %10, %1;\n\t"
        "madc.lo.cc.u32 %2, %8, %10, %2;\n\t"
        "madc.hi.cc.u32 %3, %8, %10, %3;\n\t"
        "madc.lo.cc.u32 %4, %9, %10, %4;\n\t"
        "madc.hi.cc.u32 %5, %9, %10, %5;\n\t"
        "addc.u32       %6, %6, 0;"
        : "+r"(O[2]), "+r"(O[3]), "+r"(O[4]), "+r"(O[5]), "+r"(O[6]), "+r"(O[7]), "+r"(O[8])
        : "r"(a[2]), "r"(a[4]), "r"(a[6]), "r"(a[1]));
    // row 2: a[2] * a[4, 6] -> E[6..9], carry into E[10]
    asm("mad.lo.cc.u32  %0, %5, %7, %0;\n\t"
        "madc.hi.cc.u32 %1, %5, %7, %1;\n\t"
        "madc.lo.cc.u32 %2, %6, %7, %2;\n\t"
        "madc.hi.cc.u32 %3, %6, %7, %3;\n\t"
        "addc.u32       %4, %4, 0;"
        : "+r"(E[6]), "+r"(E[7]), "+r"(E[8]), "+r"(E[9]), "+r"(E[10])
        : "r"(a[4]), "r"(a[6]), "r"(a[2]));
    // row 2: a[2] * a[3, 5, 7] -> O[4..9], carry into O[10]
    asm("mad.lo.cc.u32  %0, %7, %10, %0;\n\t"
        "madc.hi.cc.u32 %1, %7, %10, %1;\n\t"
        "madc.lo.cc.u32 %2, %8, %10, %2;\n\t"
        "madc.hi.cc.u32 %3, %8, %10, %3;\n\t"
        "madc.lo.cc.u32 %4, %9, %10, %4;\n\t"
        "madc.hi.cc.u32 %5, %9, %10, %5;\n\t"
        "addc.u32       %6, %6, 0;"
        : "+r"(O[4]), "+r"(O[5]), "+r"(O[6]), "+r"(O[7]), "+r"(O[8]), "+r"(O[9]), "+r"(O[10])
        : "r"(a[3]), "r"(a[5]), "r"(a[7]), "r"(a[2]));
    // row 3: a[3] * a[5, 7] -> E[8..11], carry into E[12]
    asm("mad.lo.cc.u32  %0, %5, %7, %0;\n\t"
        "madc.hi.cc.u32 %1, %5, %7, %1;\n\t"
        "madc.lo.cc.u32 %2, %6, %7, %2;\n\t"
        "madc.hi.cc.u32 %3, %6, %7, %3;\n\t"
        "addc.u32       %4, %4, 0;"
        : "+r"(E[8]), "+r"(E[9]), "+r"(E[10]), "+r"(E[11]), "+r"(E[12])
        : "r"(a[5]), "r"(a[7]), "r"(a[3]));
    // row 3: a[3] * a[4, 6] -> O[6..9], carry into O[10]
    asm("mad.lo.cc.u32  %0, %5, %7, %0;\n\t"
        "madc.hi.cc.u32 %1, %5, %7, %1;\n\t"
        "madc.lo.cc.u32 %2, %6, %7, %2;\n\t"
        "madc.hi.cc.u32 %3, %6, %7, %3;\n\t"
        "addc.u32       %4, %4, 0;"
        : "+r"(O[6]), "+r"(O[7]), "+r"(O[8]), "+r"(O[9]), "+r"(O[10])
        : "r"(a[4]), "r"(a[6]), "r"(a[3]));
    // row 4: a[4] * a[6] -> E[10..11], carry into E[12]
    asm("mad.lo.cc.u32  %0, %3, %4, %0;\n\t"
        "madc.hi.cc.u32 %1, %3, %4, %1;\n\t"
        "addc.u32       %2, %2, 0;"
        : "+r"(E[10]), "+r"(E[11]), "+r"(E[12])
        : "r"(a[6]), "r"(a[4]));
    // row 4: a[4] * a[5, 7] -> O[8..11], carry into O[12]
    asm("mad.lo.cc.u32  %0, %5, %7, %0;\n\t"
        "madc.hi.cc.u32 %1, %5, %7, %1;\n\t"
        "madc.lo.cc.u32 %2, %6, %7, %2;\n\t"
        "madc.hi.cc.u32 %3, %6, %7, %3;\n\t"
        "addc.u32       %4, %4, 0;"
        : "+r"(O[8]), "+r"(O[9]), "+r"(O[10]), "+r"(O[11]), "+r"(O[12])
        : "r"(a[5]), "r"(a[7]), "r"(a[4]));
    // row 5: a[5] * a[7] -> E[12..13], carry into E[14]
    asm("mad.lo.cc.u32  %0, %3, %4, %0;\n\t"
        "madc.hi.cc.u32 %1, %3, %4, %1;\n\t"
        "addc.u32       %2, %2, 0;"
        : "+r"(E[12]), "+r"(E[13]), "+r"(E[14])
        : "r"(a[7]), "r"(a[5]));
    // row 5: a[5] * a[6] -> O[10..11], carry into O[12]
    asm("mad.lo.cc.u32  %0, %3, %4, %0;\n\t"
        "madc.hi.cc.u32 %1, %3, %4, %1;\n\t"
        "addc.u32       %2, %2, 0;"
        : "+r"(O[10]), "+r"(O[11]), "+r"(O[12])
        : "r"(a[6]), "r"(a[5]));
    // row 6: a[6] * a[7] -> O[12..13], carry into O[14]
    asm("mad.lo.cc.u32  %0, %3, %4, %0;\n\t"
        "madc.hi.cc.u32 %1, %3, %4, %1;\n\t"
        "addc.u32       %2, %2, 0;"
        : "+r"(O[12]), "+r"(O[13]), "+r"(O[14])
        : "r"(a[7]), "r"(a[6]));

    uint32_t x[16], t[16];
    fe32_combine(x, E, O);
    t[0] = x[0] << 1;
    #pragma unroll
    for (int k = 1; k < 16; k++) t[k] = __funnelshift_l(x[k-1], x[k], 1);

    asm("mad.lo.cc.u32  %0,  %16, %16, %0;\n\t"
        "madc.hi.cc.u32 %1,  %16, %16, %1;\n\t"
        "madc.lo.cc.u32 %2,  %17, %17, %2;\n\t"
        "madc.hi.cc.u32 %3,  %17, %17, %3;\n\t"
        "madc.lo.cc.u32 %4,  %18, %18, %4;\n\t"
        "madc.hi.cc.u32 %5,  %18, %18, %5;\n\t"
        "madc.lo.cc.u32 %6,  %19, %19, %6;\n\t"
        "madc.hi.cc.u32 %7,  %19, %19, %7;\n\t"
        "madc.lo.cc.u32 %8,  %20, %20, %8;\n\t"
        "madc.hi.cc.u32 %9,  %20, %20, %9;\n\t"
        "madc.lo.cc.u32 %10, %21, %21, %10;\n\t"
        "madc.hi.cc.u32 %11, %21, %21, %11;\n\t"
        "madc.lo.cc.u32 %12, %22, %22, %12;\n\t"
        "madc.hi.cc.u32 %13, %22, %22, %13;\n\t"
        "madc.lo.cc.u32 %14, %23, %23, %14;\n\t"
        "madc.hi.u32    %15, %23, %23, %15;"
        : "+r"(t[0]), "+r"(t[1]), "+r"(t[2]), "+r"(t[3]),
          "+r"(t[4]), "+r"(t[5]), "+r"(t[6]), "+r"(t[7]),
          "+r"(t[8]), "+r"(t[9]), "+r"(t[10]), "+r"(t[11]),
          "+r"(t[12]), "+r"(t[13]), "+r"(t[14]), "+r"(t[15])
        : "r"(a[0]), "r"(a[1]), "r"(a[2]), "r"(a[3]),
          "r"(a[4]), "r"(a[5]), "r"(a[6]), "r"(a[7]));
    fe32_reduce512(h, t);
}

// out = 1/z = z^(p-2): ref10's addition chain (254 squarings, 11 multiplies),
// in radix 2^32.  Once per group, so not inlined.
__device__ __noinline__ void fe32_invert(fe32 out, const fe32 z) {
    fe32 t0, t1, t2, t3;
    fe32_sq(t0, z);
    fe32_sq(t1, t0); fe32_sq(t1, t1);
    fe32_mul(t1, z, t1);
    fe32_mul(t0, t0, t1);
    fe32_sq(t2, t0); fe32_mul(t1, t1, t2);
    fe32_sq(t2, t1);
    #pragma unroll 1
    for (int i = 1; i < 5; i++) fe32_sq(t2, t2);
    fe32_mul(t1, t2, t1);
    fe32_sq(t2, t1);
    #pragma unroll 1
    for (int i = 1; i < 10; i++) fe32_sq(t2, t2);
    fe32_mul(t2, t2, t1);
    fe32_sq(t3, t2);
    #pragma unroll 1
    for (int i = 1; i < 20; i++) fe32_sq(t3, t3);
    fe32_mul(t2, t3, t2);
    fe32_sq(t2, t2);
    #pragma unroll 1
    for (int i = 1; i < 10; i++) fe32_sq(t2, t2);
    fe32_mul(t1, t2, t1);
    fe32_sq(t2, t1);
    #pragma unroll 1
    for (int i = 1; i < 50; i++) fe32_sq(t2, t2);
    fe32_mul(t2, t2, t1);
    fe32_sq(t3, t2);
    #pragma unroll 1
    for (int i = 1; i < 100; i++) fe32_sq(t3, t3);
    fe32_mul(t2, t3, t2);
    fe32_sq(t2, t2);
    #pragma unroll 1
    for (int i = 1; i < 50; i++) fe32_sq(t2, t2);
    fe32_mul(t1, t2, t1);
    fe32_sq(t1, t1);
    #pragma unroll 1
    for (int i = 1; i < 5; i++) fe32_sq(t1, t1);
    fe32_mul(out, t1, t0);
}

// h = f + g mod p, h < 2^256.  Requires f + g < 2^257 - 38, which holds for
// any two values below 2^256 - 19: a carry out of bit 256 means the sum is
// at least 2^256, so after dropping it and adding 38 the low part is small and
// cannot carry again.
__device__ __forceinline__ void fe32_add(fe32 h, const fe32 f, const fe32 g) {
    uint32_t c;
    asm("add.cc.u32  %0, %9,  %17;\n\t"
        "addc.cc.u32 %1, %10, %18;\n\t"
        "addc.cc.u32 %2, %11, %19;\n\t"
        "addc.cc.u32 %3, %12, %20;\n\t"
        "addc.cc.u32 %4, %13, %21;\n\t"
        "addc.cc.u32 %5, %14, %22;\n\t"
        "addc.cc.u32 %6, %15, %23;\n\t"
        "addc.cc.u32 %7, %16, %24;\n\t"
        "addc.u32    %8, 0, 0;"
        : "=r"(h[0]), "=r"(h[1]), "=r"(h[2]), "=r"(h[3]),
          "=r"(h[4]), "=r"(h[5]), "=r"(h[6]), "=r"(h[7]), "=r"(c)
        : "r"(f[0]), "r"(f[1]), "r"(f[2]), "r"(f[3]),
          "r"(f[4]), "r"(f[5]), "r"(f[6]), "r"(f[7]),
          "r"(g[0]), "r"(g[1]), "r"(g[2]), "r"(g[3]),
          "r"(g[4]), "r"(g[5]), "r"(g[6]), "r"(g[7]));
    asm("mad.lo.cc.u32 %0, %8, 38, %0;\n\t"
        "addc.cc.u32   %1, %1, 0;\n\t"
        "addc.cc.u32   %2, %2, 0;\n\t"
        "addc.cc.u32   %3, %3, 0;\n\t"
        "addc.cc.u32   %4, %4, 0;\n\t"
        "addc.cc.u32   %5, %5, 0;\n\t"
        "addc.cc.u32   %6, %6, 0;\n\t"
        "addc.u32      %7, %7, 0;"
        : "+r"(h[0]), "+r"(h[1]), "+r"(h[2]), "+r"(h[3]),
          "+r"(h[4]), "+r"(h[5]), "+r"(h[6]), "+r"(h[7])
        : "r"(c));
}

// h = f - g mod p, h < 2^256.  Requires g < 2^256 - 38 (fe32_mul outputs
// qualify): a borrow means the true difference is negative, the wrapped
// result is then at least 2^256 - g > 38, and subtracting 38 (= 2^256 mod p)
// cannot borrow again.
__device__ __forceinline__ void fe32_sub(fe32 h, const fe32 f, const fe32 g) {
    uint32_t b;
    asm("sub.cc.u32  %0, %9,  %17;\n\t"
        "subc.cc.u32 %1, %10, %18;\n\t"
        "subc.cc.u32 %2, %11, %19;\n\t"
        "subc.cc.u32 %3, %12, %20;\n\t"
        "subc.cc.u32 %4, %13, %21;\n\t"
        "subc.cc.u32 %5, %14, %22;\n\t"
        "subc.cc.u32 %6, %15, %23;\n\t"
        "subc.cc.u32 %7, %16, %24;\n\t"
        "subc.u32    %8, 0, 0;"
        : "=r"(h[0]), "=r"(h[1]), "=r"(h[2]), "=r"(h[3]),
          "=r"(h[4]), "=r"(h[5]), "=r"(h[6]), "=r"(h[7]), "=r"(b)
        : "r"(f[0]), "r"(f[1]), "r"(f[2]), "r"(f[3]),
          "r"(f[4]), "r"(f[5]), "r"(f[6]), "r"(f[7]),
          "r"(g[0]), "r"(g[1]), "r"(g[2]), "r"(g[3]),
          "r"(g[4]), "r"(g[5]), "r"(g[6]), "r"(g[7]));
    const uint32_t k = b & 38u;            // b is 0 or 0xffffffff
    asm("sub.cc.u32  %0, %0, %8;\n\t"
        "subc.cc.u32 %1, %1, 0;\n\t"
        "subc.cc.u32 %2, %2, 0;\n\t"
        "subc.cc.u32 %3, %3, 0;\n\t"
        "subc.cc.u32 %4, %4, 0;\n\t"
        "subc.cc.u32 %5, %5, 0;\n\t"
        "subc.cc.u32 %6, %6, 0;\n\t"
        "subc.u32    %7, %7, 0;"
        : "+r"(h[0]), "+r"(h[1]), "+r"(h[2]), "+r"(h[3]),
          "+r"(h[4]), "+r"(h[5]), "+r"(h[6]), "+r"(h[7])
        : "r"(k));
}

// 1 - k and 1 + k, the two denominators of a paired addition (k a fe32_mul
// output, so both preconditions above hold).
__device__ __forceinline__ void fe32_1_minus(fe32 h, const fe32 k) {
    const fe32 one = {1, 0, 0, 0, 0, 0, 0, 0};
    fe32_sub(h, one, k);
}
__device__ __forceinline__ void fe32_1_plus(fe32 h, const fe32 k) {
    const fe32 one = {1, 0, 0, 0, 0, 0, 0, 0};
    fe32_add(h, one, k);
}

// Low 8 bytes of the canonical encoding, as a little-endian word.  For a
// fe32_mul output (below 2^255 + 1501) the limbs are the canonical value
// unless it is >= p, which needs bits 11..254 all set -- probability about
// 2^-244 per key; such a key is merely not reported, and every reported key
// is re-derived from scratch in handle_candidate.
__device__ __forceinline__ uint64_t fe32_low8(const fe32 h) {
    return (uint64_t)h[0] | ((uint64_t)h[1] << 32);
}

// Fully reduce (to [0, p)) and encode little-endian.  Any input below 2^256.
__device__ void fe32_tobytes(uint8_t s[32], const fe32 f) {
    uint32_t x[8];
    // Fold bit 255: x = (f mod 2^255) + 19 * (f >> 255) < 2^255 + 19.
    const uint32_t top = f[7] >> 31;
    uint64_t c = (uint64_t)f[0] + 19u * top;
    x[0] = (uint32_t)c; c >>= 32;
    for (int i = 1; i < 7; i++) { c += f[i]; x[i] = (uint32_t)c; c >>= 32; }
    c += (f[7] & 0x7fffffffu); x[7] = (uint32_t)c;
    // x >= p  <=>  x + 19 >= 2^255; then x - p = (x + 19) mod 2^255.
    uint32_t y[8];
    c = (uint64_t)x[0] + 19u;
    y[0] = (uint32_t)c; c >>= 32;
    for (int i = 1; i < 8; i++) { c += x[i]; y[i] = (uint32_t)c; c >>= 32; }
    const uint32_t ge = y[7] >> 31;
    y[7] &= 0x7fffffffu;
    for (int i = 0; i < 8; i++) {
        const uint32_t w = ge ? y[i] : x[i];
        s[4*i+0] = (uint8_t)(w);
        s[4*i+1] = (uint8_t)(w >> 8);
        s[4*i+2] = (uint8_t)(w >> 16);
        s[4*i+3] = (uint8_t)(w >> 24);
    }
}

// From the 10-limb form, through the canonical encoding.  Once per table
// entry and per thread start.
__device__ void fe32_from_fe(fe32 h, const fe f) {
    uint8_t s[32];
    fe_tobytes(s, f);
    for (int i = 0; i < 8; i++)
        h[i] = (uint32_t)s[4*i] | ((uint32_t)s[4*i+1] << 8) |
               ((uint32_t)s[4*i+2] << 16) | ((uint32_t)s[4*i+3] << 24);
}
