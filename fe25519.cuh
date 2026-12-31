#pragma once
#include <stdint.h>

// Field element GF(2^255-19), 10 limbs of 25/26 bits (ref10 style)
// Limbs 0,2,4,6,8 are 26-bit; limbs 1,3,5,7,9 are 25-bit
typedef int32_t fe[10];

__device__ void fe_0(fe h) {
    for (int i = 0; i < 10; i++) h[i] = 0;
}

__device__ void fe_1(fe h) {
    h[0] = 1;
    for (int i = 1; i < 10; i++) h[i] = 0;
}

__device__ void fe_copy(fe h, const fe f) {
    for (int i = 0; i < 10; i++) h[i] = f[i];
}

__device__ void fe_add(fe h, const fe f, const fe g) {
    for (int i = 0; i < 10; i++) h[i] = f[i] + g[i];
}

__device__ void fe_sub(fe h, const fe f, const fe g) {
    for (int i = 0; i < 10; i++) h[i] = f[i] - g[i];
}

__device__ void fe_neg(fe h, const fe f) {
    for (int i = 0; i < 10; i++) h[i] = -f[i];
}

__device__ void fe_frombytes(fe h, const uint8_t s[32]) {
    int64_t h0 = (int64_t)(s[0])        | ((int64_t)(s[1])<<8)  | ((int64_t)(s[2])<<16) | (((int64_t)(s[3])&0x3)<<24);
    int64_t h1 = ((int64_t)(s[3])>>2)   | ((int64_t)(s[4])<<6)  | ((int64_t)(s[5])<<14) | (((int64_t)(s[6])&0x7)<<22);
    int64_t h2 = ((int64_t)(s[6])>>3)   | ((int64_t)(s[7])<<5)  | ((int64_t)(s[8])<<13) | (((int64_t)(s[9])&0x1f)<<21);
    int64_t h3 = ((int64_t)(s[9])>>5)   | ((int64_t)(s[10])<<3) | ((int64_t)(s[11])<<11)| (((int64_t)(s[12])&0x3f)<<19);
    int64_t h4 = ((int64_t)(s[12])>>6)  | ((int64_t)(s[13])<<2) | ((int64_t)(s[14])<<10)| ((int64_t)(s[15])<<18);
    int64_t h5 = (int64_t)(s[16])       | ((int64_t)(s[17])<<8) | ((int64_t)(s[18])<<16)| (((int64_t)(s[19])&0x1)<<24);
    int64_t h6 = ((int64_t)(s[19])>>1)  | ((int64_t)(s[20])<<7) | ((int64_t)(s[21])<<15)| (((int64_t)(s[22])&0x7)<<23);
    int64_t h7 = ((int64_t)(s[22])>>3)  | ((int64_t)(s[23])<<5) | ((int64_t)(s[24])<<13)| (((int64_t)(s[25])&0x0f)<<21);
    int64_t h8 = ((int64_t)(s[25])>>4)  | ((int64_t)(s[26])<<4) | ((int64_t)(s[27])<<12)| (((int64_t)(s[28])&0x3f)<<20);
    int64_t h9 = ((int64_t)(s[28])>>6)  | ((int64_t)(s[29])<<2) | ((int64_t)(s[30])<<10)| (((int64_t)(s[31])&0x7f)<<18);
    h9 -= (int64_t)((s[31]>>7)*19)*((int64_t)1<<24); // reduce mod p (high bit = sign)
    h[0]=(int32_t)h0; h[1]=(int32_t)h1; h[2]=(int32_t)h2; h[3]=(int32_t)h3; h[4]=(int32_t)h4;
    h[5]=(int32_t)h5; h[6]=(int32_t)h6; h[7]=(int32_t)h7; h[8]=(int32_t)h8; h[9]=(int32_t)h9;
}

__device__ void fe_tobytes(uint8_t s[32], const fe h) {
    int32_t q = (19*h[9] + (1<<24)) >> 25;
    q = (h[0] + q) >> 26; q = (h[1] + q) >> 25; q = (h[2] + q) >> 26; q = (h[3] + q) >> 25;
    q = (h[4] + q) >> 26; q = (h[5] + q) >> 25; q = (h[6] + q) >> 26; q = (h[7] + q) >> 25;
    q = (h[8] + q) >> 26; q = (h[9] + q) >> 25;
    int32_t t[10];
    t[0] = h[0] + 19*q;
    int32_t carry = t[0] >> 26; t[1] = h[1] + carry; t[0] &= 0x3ffffff;
    carry = t[1] >> 25; t[2] = h[2] + carry; t[1] &= 0x1ffffff;
    carry = t[2] >> 26; t[3] = h[3] + carry; t[2] &= 0x3ffffff;
    carry = t[3] >> 25; t[4] = h[4] + carry; t[3] &= 0x1ffffff;
    carry = t[4] >> 26; t[5] = h[5] + carry; t[4] &= 0x3ffffff;
    carry = t[5] >> 25; t[6] = h[6] + carry; t[5] &= 0x1ffffff;
    carry = t[6] >> 26; t[7] = h[7] + carry; t[6] &= 0x3ffffff;
    carry = t[7] >> 25; t[8] = h[8] + carry; t[7] &= 0x1ffffff;
    carry = t[8] >> 26; t[9] = h[9] + carry; t[8] &= 0x3ffffff;
                                               t[9] &= 0x1ffffff;
    s[0]  = (uint8_t)(t[0]);
    s[1]  = (uint8_t)(t[0] >> 8);
    s[2]  = (uint8_t)(t[0] >> 16);
    s[3]  = (uint8_t)((t[0] >> 24) | (t[1] << 2));
    s[4]  = (uint8_t)(t[1] >> 6);
    s[5]  = (uint8_t)(t[1] >> 14);
    s[6]  = (uint8_t)((t[1] >> 22) | (t[2] << 3));
    s[7]  = (uint8_t)(t[2] >> 5);
    s[8]  = (uint8_t)(t[2] >> 13);
    s[9]  = (uint8_t)((t[2] >> 21) | (t[3] << 5));
    s[10] = (uint8_t)(t[3] >> 3);
    s[11] = (uint8_t)(t[3] >> 11);
    s[12] = (uint8_t)((t[3] >> 19) | (t[4] << 6));
    s[13] = (uint8_t)(t[4] >> 2);
    s[14] = (uint8_t)(t[4] >> 10);
    s[15] = (uint8_t)(t[4] >> 18);
    s[16] = (uint8_t)(t[5]);
    s[17] = (uint8_t)(t[5] >> 8);
    s[18] = (uint8_t)(t[5] >> 16);
    s[19] = (uint8_t)((t[5] >> 24) | (t[6] << 1));
    s[20] = (uint8_t)(t[6] >> 7);
    s[21] = (uint8_t)(t[6] >> 15);
    s[22] = (uint8_t)((t[6] >> 23) | (t[7] << 3));
    s[23] = (uint8_t)(t[7] >> 5);
    s[24] = (uint8_t)(t[7] >> 13);
    s[25] = (uint8_t)((t[7] >> 21) | (t[8] << 4));
    s[26] = (uint8_t)(t[8] >> 4);
    s[27] = (uint8_t)(t[8] >> 12);
    s[28] = (uint8_t)((t[8] >> 20) | (t[9] << 6));
    s[29] = (uint8_t)(t[9] >> 2);
    s[30] = (uint8_t)(t[9] >> 10);
    s[31] = (uint8_t)(t[9] >> 18);
}

// -------------------------------------------------------------------------
// Limb bounds.  fe_mul and fe_sq end with ref10's *rounding* carry chain, so
// their outputs are centred: |even limb| <= 2^25, |odd limb| <= 2^24 (plus a
// sliver on limbs 1 and 5).  Call that magnitude one "unit".
//
// The 19x and 2x pre-multiplied operands are int32, so every product is one
// 32x32->64 multiply-add (IMAD.WIDE) instead of a 64x64 multiply.  That needs
// 19 * |g_i| < 2^31, i.e. the operand that gets the 19 -- g in fe_mul, f in
// fe_sq -- must be at most 3.3 units.  The f operand of fe_mul may be wider:
// only 2 * |f_odd| < 2^31 is required of it.
//
// The int64 accumulators hold 190 * 2^50 * w_f * w_g (w = width in units),
// which stays below 2^63 for w_f * w_g up to 43.  The widest product in this
// program is 4 * 3 = 12 (in ge_p2_dbl's completed point).
// -------------------------------------------------------------------------
#define FE_CARRY_CHAIN                                                         \
    int64_t c;                                                                 \
    c = (h0 + (1LL << 25)) >> 26; h1 += c; h0 -= c << 26;                      \
    c = (h4 + (1LL << 25)) >> 26; h5 += c; h4 -= c << 26;                      \
    c = (h1 + (1LL << 24)) >> 25; h2 += c; h1 -= c << 25;                      \
    c = (h5 + (1LL << 24)) >> 25; h6 += c; h5 -= c << 25;                      \
    c = (h2 + (1LL << 25)) >> 26; h3 += c; h2 -= c << 26;                      \
    c = (h6 + (1LL << 25)) >> 26; h7 += c; h6 -= c << 26;                      \
    c = (h3 + (1LL << 24)) >> 25; h4 += c; h3 -= c << 25;                      \
    c = (h7 + (1LL << 24)) >> 25; h8 += c; h7 -= c << 25;                      \
    c = (h4 + (1LL << 25)) >> 26; h5 += c; h4 -= c << 26;                      \
    c = (h8 + (1LL << 25)) >> 26; h9 += c; h8 -= c << 26;                      \
    c = (h9 + (1LL << 24)) >> 25; h0 += c * 19; h9 -= c << 25;                 \
    c = (h0 + (1LL << 25)) >> 26; h1 += c; h0 -= c << 26;                      \
    h[0]=(int32_t)h0; h[1]=(int32_t)h1; h[2]=(int32_t)h2; h[3]=(int32_t)h3;    \
    h[4]=(int32_t)h4; h[5]=(int32_t)h5; h[6]=(int32_t)h6; h[7]=(int32_t)h7;    \
    h[8]=(int32_t)h8; h[9]=(int32_t)h9;

// 32x32->64 signed multiply(-add), pinned in PTX.  As plain C ((int64_t)a * b),
// LLVM rewrites sext(19*g) as 19*sext(g), and sext(trunc(x)) of an fe_mul
// output as a 64-bit sign-extend-in-register, whenever an operand comes from an
// earlier product; the backend then emits a three-instruction 64x64 multiply
// instead of one IMAD.WIDE.
__device__ __forceinline__ int64_t mulw(int32_t a, int32_t b) {
    int64_t r;
    asm("mul.wide.s32 %0, %1, %2;" : "=l"(r) : "r"(a), "r"(b));
    return r;
}
__device__ __forceinline__ int64_t madw(int32_t a, int32_t b, int64_t c) {
    int64_t r;
    asm("mad.wide.s32 %0, %1, %2, %3;" : "=l"(r) : "r"(a), "r"(b), "l"(c));
    return r;
}

__device__ void fe_mul(fe h, const fe f, const fe g) {
    int32_t f0=f[0],f1=f[1],f2=f[2],f3=f[3],f4=f[4],f5=f[5],f6=f[6],f7=f[7],f8=f[8],f9=f[9];
    int32_t g0=g[0],g1=g[1],g2=g[2],g3=g[3],g4=g[4],g5=g[5],g6=g[6],g7=g[7],g8=g[8],g9=g[9];
    int32_t g1_19=19*g1,g2_19=19*g2,g3_19=19*g3,g4_19=19*g4,g5_19=19*g5;
    int32_t g6_19=19*g6,g7_19=19*g7,g8_19=19*g8,g9_19=19*g9;
    int32_t f1_2=2*f1,f3_2=2*f3,f5_2=2*f5,f7_2=2*f7,f9_2=2*f9;
    int64_t h0 = mulw(f0, g0); h0 = madw(f1_2, g9_19, h0); h0 = madw(f2, g8_19, h0); h0 = madw(f3_2, g7_19, h0); h0 = madw(f4, g6_19, h0); h0 = madw(f5_2, g5_19, h0); h0 = madw(f6, g4_19, h0); h0 = madw(f7_2, g3_19, h0); h0 = madw(f8, g2_19, h0); h0 = madw(f9_2, g1_19, h0);
    int64_t h1 = mulw(f0, g1); h1 = madw(f1, g0, h1); h1 = madw(f2, g9_19, h1); h1 = madw(f3, g8_19, h1); h1 = madw(f4, g7_19, h1); h1 = madw(f5, g6_19, h1); h1 = madw(f6, g5_19, h1); h1 = madw(f7, g4_19, h1); h1 = madw(f8, g3_19, h1); h1 = madw(f9, g2_19, h1);
    int64_t h2 = mulw(f0, g2); h2 = madw(f1_2, g1, h2); h2 = madw(f2, g0, h2); h2 = madw(f3_2, g9_19, h2); h2 = madw(f4, g8_19, h2); h2 = madw(f5_2, g7_19, h2); h2 = madw(f6, g6_19, h2); h2 = madw(f7_2, g5_19, h2); h2 = madw(f8, g4_19, h2); h2 = madw(f9_2, g3_19, h2);
    int64_t h3 = mulw(f0, g3); h3 = madw(f1, g2, h3); h3 = madw(f2, g1, h3); h3 = madw(f3, g0, h3); h3 = madw(f4, g9_19, h3); h3 = madw(f5, g8_19, h3); h3 = madw(f6, g7_19, h3); h3 = madw(f7, g6_19, h3); h3 = madw(f8, g5_19, h3); h3 = madw(f9, g4_19, h3);
    int64_t h4 = mulw(f0, g4); h4 = madw(f1_2, g3, h4); h4 = madw(f2, g2, h4); h4 = madw(f3_2, g1, h4); h4 = madw(f4, g0, h4); h4 = madw(f5_2, g9_19, h4); h4 = madw(f6, g8_19, h4); h4 = madw(f7_2, g7_19, h4); h4 = madw(f8, g6_19, h4); h4 = madw(f9_2, g5_19, h4);
    int64_t h5 = mulw(f0, g5); h5 = madw(f1, g4, h5); h5 = madw(f2, g3, h5); h5 = madw(f3, g2, h5); h5 = madw(f4, g1, h5); h5 = madw(f5, g0, h5); h5 = madw(f6, g9_19, h5); h5 = madw(f7, g8_19, h5); h5 = madw(f8, g7_19, h5); h5 = madw(f9, g6_19, h5);
    int64_t h6 = mulw(f0, g6); h6 = madw(f1_2, g5, h6); h6 = madw(f2, g4, h6); h6 = madw(f3_2, g3, h6); h6 = madw(f4, g2, h6); h6 = madw(f5_2, g1, h6); h6 = madw(f6, g0, h6); h6 = madw(f7_2, g9_19, h6); h6 = madw(f8, g8_19, h6); h6 = madw(f9_2, g7_19, h6);
    int64_t h7 = mulw(f0, g7); h7 = madw(f1, g6, h7); h7 = madw(f2, g5, h7); h7 = madw(f3, g4, h7); h7 = madw(f4, g3, h7); h7 = madw(f5, g2, h7); h7 = madw(f6, g1, h7); h7 = madw(f7, g0, h7); h7 = madw(f8, g9_19, h7); h7 = madw(f9, g8_19, h7);
    int64_t h8 = mulw(f0, g8); h8 = madw(f1_2, g7, h8); h8 = madw(f2, g6, h8); h8 = madw(f3_2, g5, h8); h8 = madw(f4, g4, h8); h8 = madw(f5_2, g3, h8); h8 = madw(f6, g2, h8); h8 = madw(f7_2, g1, h8); h8 = madw(f8, g0, h8); h8 = madw(f9_2, g9_19, h8);
    int64_t h9 = mulw(f0, g9); h9 = madw(f1, g8, h9); h9 = madw(f2, g7, h9); h9 = madw(f3, g6, h9); h9 = madw(f4, g5, h9); h9 = madw(f5, g4, h9); h9 = madw(f6, g3, h9); h9 = madw(f7, g2, h9); h9 = madw(f8, g1, h9); h9 = madw(f9, g0, h9);
    FE_CARRY_CHAIN
}

// Dedicated squaring (ref10): 55 products instead of 100.  f gets the 19x and
// 38x pre-multiplication here, so f must be at most 3.3 units.
__device__ void fe_sq(fe h, const fe f) {
    int32_t f0=f[0],f1=f[1],f2=f[2],f3=f[3],f4=f[4],f5=f[5],f6=f[6],f7=f[7],f8=f[8],f9=f[9];
    int32_t f0_2=2*f0,f1_2=2*f1,f2_2=2*f2,f3_2=2*f3,f4_2=2*f4,f5_2=2*f5,f6_2=2*f6,f7_2=2*f7;
    int32_t f5_38=38*f5,f6_19=19*f6,f7_38=38*f7,f8_19=19*f8,f9_38=38*f9;
    int64_t h0 = mulw(f0, f0); h0 = madw(f1_2, f9_38, h0); h0 = madw(f2_2, f8_19, h0); h0 = madw(f3_2, f7_38, h0); h0 = madw(f4_2, f6_19, h0); h0 = madw(f5, f5_38, h0);
    int64_t h1 = mulw(f0_2, f1); h1 = madw(f2, f9_38, h1); h1 = madw(f3_2, f8_19, h1); h1 = madw(f4, f7_38, h1); h1 = madw(f5_2, f6_19, h1);
    int64_t h2 = mulw(f0_2, f2); h2 = madw(f1_2, f1, h2); h2 = madw(f3_2, f9_38, h2); h2 = madw(f4_2, f8_19, h2); h2 = madw(f5_2, f7_38, h2); h2 = madw(f6, f6_19, h2);
    int64_t h3 = mulw(f0_2, f3); h3 = madw(f1_2, f2, h3); h3 = madw(f4, f9_38, h3); h3 = madw(f5_2, f8_19, h3); h3 = madw(f6, f7_38, h3);
    int64_t h4 = mulw(f0_2, f4); h4 = madw(f1_2, f3_2, h4); h4 = madw(f2, f2, h4); h4 = madw(f5_2, f9_38, h4); h4 = madw(f6_2, f8_19, h4); h4 = madw(f7, f7_38, h4);
    int64_t h5 = mulw(f0_2, f5); h5 = madw(f1_2, f4, h5); h5 = madw(f2_2, f3, h5); h5 = madw(f6, f9_38, h5); h5 = madw(f7_2, f8_19, h5);
    int64_t h6 = mulw(f0_2, f6); h6 = madw(f1_2, f5_2, h6); h6 = madw(f2_2, f4, h6); h6 = madw(f3_2, f3, h6); h6 = madw(f7_2, f9_38, h6); h6 = madw(f8, f8_19, h6);
    int64_t h7 = mulw(f0_2, f7); h7 = madw(f1_2, f6, h7); h7 = madw(f2_2, f5, h7); h7 = madw(f3_2, f4, h7); h7 = madw(f8, f9_38, h7);
    int64_t h8 = mulw(f0_2, f8); h8 = madw(f1_2, f7_2, h8); h8 = madw(f2_2, f6, h8); h8 = madw(f3_2, f5_2, h8); h8 = madw(f4, f4, h8); h8 = madw(f9, f9_38, h8);
    int64_t h9 = mulw(f0_2, f9); h9 = madw(f1_2, f8, h9); h9 = madw(f2_2, f7, h9); h9 = madw(f3_2, f6, h9); h9 = madw(f4_2, f5, h9);
    FE_CARRY_CHAIN
}

// Bring any small-limbed element (e.g. straight from fe_frombytes, which gives
// up to two units) back to one unit.
__device__ void fe_carry(fe h) {
    int64_t h0=h[0],h1=h[1],h2=h[2],h3=h[3],h4=h[4],h5=h[5],h6=h[6],h7=h[7],h8=h[8],h9=h[9];
    FE_CARRY_CHAIN
}

__device__ void fe_sq2(fe h, const fe f) {
    fe_sq(h, f);
    for (int i = 0; i < 10; i++) h[i] *= 2;
}

__device__ __noinline__ void fe_invert(fe out, const fe z) {
    fe t0, t1, t2, t3;
    fe_sq(t0, z);
    fe_sq(t1, t0); fe_sq(t1, t1);
    fe_mul(t1, z, t1);
    fe_mul(t0, t0, t1);
    fe_sq(t2, t0); fe_mul(t1, t1, t2);
    fe_sq(t2, t1);
    for (int i = 1; i < 5; i++) fe_sq(t2, t2);
    fe_mul(t1, t2, t1);
    fe_sq(t2, t1);
    for (int i = 1; i < 10; i++) fe_sq(t2, t2);
    fe_mul(t2, t2, t1);
    fe_sq(t3, t2);
    for (int i = 1; i < 20; i++) fe_sq(t3, t3);
    fe_mul(t2, t3, t2);
    fe_sq(t2, t2);
    for (int i = 1; i < 10; i++) fe_sq(t2, t2);
    fe_mul(t1, t2, t1);
    fe_sq(t2, t1);
    for (int i = 1; i < 50; i++) fe_sq(t2, t2);
    fe_mul(t2, t2, t1);
    fe_sq(t3, t2);
    for (int i = 1; i < 100; i++) fe_sq(t3, t3);
    fe_mul(t2, t3, t2);
    fe_sq(t2, t2);
    for (int i = 1; i < 50; i++) fe_sq(t2, t2);
    fe_mul(t1, t2, t1);
    fe_sq(t1, t1);
    for (int i = 1; i < 5; i++) fe_sq(t1, t1);
    fe_mul(out, t1, t0);
}

__device__ void fe_pow22523(fe out, const fe z) {
    fe t0, t1, t2;
    fe_sq(t0, z);
    fe_sq(t1, t0); fe_sq(t1, t1);
    fe_mul(t1, z, t1);
    fe_mul(t0, t0, t1);
    fe_sq(t0, t0);
    fe_mul(t0, t1, t0);
    fe_sq(t1, t0);
    for (int i = 1; i < 5; i++) fe_sq(t1, t1);
    fe_mul(t0, t1, t0);
    fe_sq(t1, t0);
    for (int i = 1; i < 10; i++) fe_sq(t1, t1);
    fe_mul(t1, t1, t0);
    fe_sq(t2, t1);
    for (int i = 1; i < 20; i++) fe_sq(t2, t2);
    fe_mul(t1, t2, t1);
    fe_sq(t1, t1);
    for (int i = 1; i < 10; i++) fe_sq(t1, t1);
    fe_mul(t0, t1, t0);
    fe_sq(t1, t0);
    for (int i = 1; i < 50; i++) fe_sq(t1, t1);
    fe_mul(t1, t1, t0);
    fe_sq(t2, t1);
    for (int i = 1; i < 100; i++) fe_sq(t2, t2);
    fe_mul(t1, t2, t1);
    fe_sq(t1, t1);
    for (int i = 1; i < 50; i++) fe_sq(t1, t1);
    fe_mul(t0, t1, t0);
    fe_sq(t0, t0);
    fe_sq(t0, t0);
    fe_mul(out, t0, z);
}

__device__ void fe_cmov(fe f, const fe g, uint32_t b) {
    uint32_t mask = -(int32_t)b;
    for (int i = 0; i < 10; i++) {
        int32_t x = f[i] ^ g[i];
        x &= (int32_t)mask;
        f[i] ^= x;
    }
}

// -------------------------------------------------------------------------
// Low 8 bytes of the canonical encoding, packed big-endian (byte 0 in the
// most significant position).
//
// The v3 onion address is base32 of (pubkey || checksum || version) taken
// MSB-first over the byte stream, so address character i occupies bit
// positions [5i, 5i+5) of this word: character 0 is v >> 59.  That makes a
// prefix test on up to 12 characters a single masked 64-bit compare, with no
// base32 encoding in the hot loop.
//
// Only limbs 0..2 of the reduction are needed, but q depends on all ten.
// -------------------------------------------------------------------------
__device__ __forceinline__ uint64_t fe_low8_be(const fe h) {
    int32_t q = (19*h[9] + (1<<24)) >> 25;
    q = (h[0] + q) >> 26; q = (h[1] + q) >> 25; q = (h[2] + q) >> 26; q = (h[3] + q) >> 25;
    q = (h[4] + q) >> 26; q = (h[5] + q) >> 25; q = (h[6] + q) >> 26; q = (h[7] + q) >> 25;
    q = (h[8] + q) >> 26; q = (h[9] + q) >> 25;

    int32_t t0 = h[0] + 19*q;
    int32_t carry = t0 >> 26; int32_t t1 = h[1] + carry; t0 &= 0x3ffffff;
    carry = t1 >> 25;        int32_t t2 = h[2] + carry; t1 &= 0x1ffffff;

    uint32_t s0 = (uint32_t)(t0)       & 0xff;
    uint32_t s1 = (uint32_t)(t0 >> 8)  & 0xff;
    uint32_t s2 = (uint32_t)(t0 >> 16) & 0xff;
    uint32_t s3 = (uint32_t)((t0 >> 24) | (t1 << 2)) & 0xff;
    uint32_t s4 = (uint32_t)(t1 >> 6)  & 0xff;
    uint32_t s5 = (uint32_t)(t1 >> 14) & 0xff;
    uint32_t s6 = (uint32_t)((t1 >> 22) | (t2 << 3)) & 0xff;
    uint32_t s7 = (uint32_t)(t2 >> 5)  & 0xff;

    return ((uint64_t)s0 << 56) | ((uint64_t)s1 << 48) | ((uint64_t)s2 << 40) |
           ((uint64_t)s3 << 32) | ((uint64_t)s4 << 24) | ((uint64_t)s5 << 16) |
           ((uint64_t)s6 <<  8) | ((uint64_t)s7);
}
