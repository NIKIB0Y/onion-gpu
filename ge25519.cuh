#pragma once
#include "fe25519.cuh"

typedef struct { fe X, Y, Z, T; } ge_p3;
typedef struct { fe X, Y, Z; } ge_p2;
// Completed: X3=X*T, Y3=Y*Z, Z3=Z*T, T3=X*Y
typedef struct { fe X, Y, Z, T; } ge_p1p1;

// Ed25519 base point compressed (little-endian y with x-sign in high bit)
// y = 4/5 mod p = 0x6666...6658, x positive → high bit = 0
__device__ __constant__ uint8_t BASE_POINT_Y_BYTES[32] = {
    0x58,0x66,0x66,0x66,0x66,0x66,0x66,0x66,
    0x66,0x66,0x66,0x66,0x66,0x66,0x66,0x66,
    0x66,0x66,0x66,0x66,0x66,0x66,0x66,0x66,
    0x66,0x66,0x66,0x66,0x66,0x66,0x66,0x66
};
__device__ __constant__ uint8_t BASE_POINT_X_BYTES[32] = {
    0x1a,0xd5,0x25,0x8f,0x60,0x2d,0x56,0xc9,
    0xb2,0xa7,0x25,0x95,0x60,0xc7,0x2c,0x69,
    0x5c,0xdc,0xd6,0xfd,0x31,0xe2,0xa4,0xc0,
    0xfe,0x53,0x6e,0xcd,0xd3,0x36,0x69,0x21
};

// 2*d = 2*(-121665/121666 mod p) in limb form
__device__ __forceinline__ void load_2d(fe h) {
    h[0]=-21827239; h[1]=-5839606;  h[2]=-30745221; h[3]=13898782; h[4]=229458;
    h[5]=15978800;  h[6]=-12551817; h[7]=-6495438;  h[8]=29715968; h[9]=9444199;
}

__device__ void ge_p3_0(ge_p3 *h) {
    fe_0(h->X); fe_1(h->Y); fe_1(h->Z); fe_0(h->T);
}

// Operand order matters: fe_mul's second operand takes the 19x
// pre-multiplication and must be at most 3.3 units (see fe25519.cuh).  T is
// the widest coordinate a completed point can have -- 4 units after
// ge_p2_dbl -- so it always goes first.  Widths (dbl / madd and add):
//     X: 3 / 2     Y: 2 / 2     Z: 2 / 3     T: 4 / 3
__device__ void ge_p1p1_to_p3(ge_p3 *r, const ge_p1p1 *p) {
    fe_mul(r->X, p->T, p->X);
    fe_mul(r->Y, p->Y, p->Z);
    fe_mul(r->Z, p->T, p->Z);
    fe_mul(r->T, p->X, p->Y);
}

__device__ void ge_p3_to_p2(ge_p2 *r, const ge_p3 *p) {
    fe_copy(r->X, p->X); fe_copy(r->Y, p->Y); fe_copy(r->Z, p->Z);
}

__device__ void ge_p2_dbl(ge_p1p1 *r, const ge_p2 *p) {
    fe t0;
    fe_sq(r->X, p->X);
    fe_sq(r->Z, p->Y);
    fe_sq2(r->T, p->Z);
    fe_add(r->Y, p->X, p->Y);
    fe_sq(t0, r->Y);
    fe_add(r->Y, r->Z, r->X);
    fe_sub(r->Z, r->Z, r->X);
    fe_sub(r->X, t0, r->Y);
    fe_sub(r->T, r->T, r->Z);
}

__device__ void ge_p3_dbl(ge_p1p1 *r, const ge_p3 *p) {
    ge_p2 q; ge_p3_to_p2(&q, p); ge_p2_dbl(r, &q);
}

// Extended point addition: r = p + q (both in extended coords)
// Uses the formula from https://hyperelliptic.org/EFD/g1p/auto-twisted-extended.html
__device__ void ge_add(ge_p1p1 *r, const ge_p3 *p, const ge_p3 *q) {
    fe A, B, C, D, E, F, G, H, k;
    fe_sub(A, p->Y, p->X); fe_sub(E, q->Y, q->X); fe_mul(A, A, E);
    fe_add(B, p->Y, p->X); fe_add(E, q->Y, q->X); fe_mul(B, B, E);
    load_2d(k);
    fe_mul(C, p->T, q->T); fe_mul(C, C, k);
    fe_mul(D, p->Z, q->Z); fe_add(D, D, D);
    fe_sub(E, B, A);
    fe_sub(F, D, C);
    fe_add(G, D, C);
    fe_add(H, B, A);
    // x = (r->X*r->T)/(r->Z*r->T) = E*F/(G*F) = E/G, y = H*G/(G*F) = H/F
    fe_copy(r->X, E); fe_copy(r->Y, H); fe_copy(r->Z, G); fe_copy(r->T, F);
}

__device__ void ge_init_base(ge_p3 *B) {
    fe_frombytes(B->X, BASE_POINT_X_BYTES);
    fe_frombytes(B->Y, BASE_POINT_Y_BYTES);
    // fe_frombytes leaves limbs of up to two units; ge_add forms qY + qX, which
    // would then be four -- too wide for fe_mul's 19x operand.
    fe_carry(B->X);
    fe_carry(B->Y);
    fe_1(B->Z);
    fe_mul(B->T, B->X, B->Y);
}

// Scalar multiplication: r = s * BasePoint  (MSB-first double-and-add)
// s is 32 bytes little-endian scalar
__device__ __noinline__ void ge_scalarmult_base(ge_p3 *r, const uint8_t s[32]) {
    ge_p3 B;
    ge_init_base(&B);
    ge_p3_0(r);

    for (int i = 255; i >= 0; i--) {
        ge_p1p1 tmp;
        ge_p3_dbl(&tmp, r);
        ge_p1p1_to_p3(r, &tmp);

        int bit = (s[i / 8] >> (i % 8)) & 1;
        if (bit) {
            ge_p1p1 tmp2;
            ge_add(&tmp2, r, &B);
            ge_p1p1_to_p3(r, &tmp2);
        }
    }
}

// Encode a ge_p3 point as a 32-byte public key
__device__ void ge_p3_tobytes(uint8_t pubkey[32], const ge_p3 *p) {
    fe recip, x, y;
    fe_invert(recip, p->Z);
    fe_mul(x, p->X, recip);
    fe_mul(y, p->Y, recip);
    fe_tobytes(pubkey, y);
    uint8_t xbytes[32];
    fe_tobytes(xbytes, x);
    pubkey[31] |= (xbytes[0] & 1) << 7;
}

// -------------------------------------------------------------------------
// Affine points for the search.
//
// d = -121665/121666 mod p in limb form (ref10's d; 2d is load_2d above).
// -------------------------------------------------------------------------
__device__ __forceinline__ void load_d(fe h) {
    h[0]=-10913610; h[1]=13857413;  h[2]=-15372611; h[3]=6949391;  h[4]=114729;
    h[5]=-8787816;  h[6]=-6275908;  h[7]=-3247719;  h[8]=-18696448; h[9]=-12055116;
}

// Affine point with dt = d*x*y precomputed.  All three are fe_mul outputs, so
// one unit wide.
typedef struct { fe x, y, dt; } ge_aff;

__device__ void ge_p3_to_affine(fe x, fe y, const ge_p3 *p) {
    fe recip;
    fe_invert(recip, p->Z);
    fe_mul(x, p->X, recip);
    fe_mul(y, p->Y, recip);
}

__device__ void ge_aff_from_p3(ge_aff *a, const ge_p3 *p) {
    fe t, d;
    ge_p3_to_affine(a->x, a->y, p);
    fe_mul(t, a->x, a->y);
    load_d(d);
    fe_mul(a->dt, t, d);
}

// 1 - k and 1 + k: the two denominators of a paired addition.
__device__ __forceinline__ void fe_1_minus(fe h, const fe k) {
    h[0] = 1 - k[0];
    for (int i = 1; i < 10; i++) h[i] = -k[i];
}
__device__ __forceinline__ void fe_1_plus(fe h, const fe k) {
    h[0] = 1 + k[0];
    for (int i = 1; i < 10; i++) h[i] = k[i];
}
