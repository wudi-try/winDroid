#include <stdint.h>

typedef int32_t NTSTATUS;
typedef uint64_t HANDLE;

#define DEFINE_NT_SYSCALL(name, ssn) \
    __attribute__((naked)) static NTSTATUS name( \
    uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, \
    uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, \
    uint64_t a8, uint64_t a9, uint64_t a10) { \
    __asm__ volatile( \
    "svc #" #ssn "\n" \
    "ret\n" \
    ); \
    }

DEFINE_NT_SYSCALL(NtTerminateProcess_raw, 0x002C)

static void finish(uint64_t code) {
    NtTerminateProcess_raw((uint64_t)-1LL, code, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    for (;;) {}
}

#define CHECK(cond, code) do { if (!(cond)) finish(code); } while (0)

static uint64_t ldadd64(uint64_t* p, uint64_t v) {
    uint64_t old = 0;
    __asm__ volatile("ldaddal %1, %0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldadd32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldadd %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldaddh(uint16_t* p, uint16_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldaddah %w1, %w0, [%2]" : "=&r"(old) : "r"((uint32_t)v), "r"(p) : "memory");
    return old;
}

static uint32_t ldaddb(uint8_t* p, uint8_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldaddab %w1, %w0, [%2]" : "=&r"(old) : "r"((uint32_t)v), "r"(p) : "memory");
    return old;
}

static uint32_t ldclr32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldclr %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldeor32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldeor %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint64_t ldset64(uint64_t* p, uint64_t v) {
    uint64_t old = 0;
    __asm__ volatile("ldset %1, %0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldsmax32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldsmax %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldsmin32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldsmin %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldumax32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldumax %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint32_t ldumin32(uint32_t* p, uint32_t v) {
    uint32_t old = 0;
    __asm__ volatile("ldumin %w1, %w0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

static uint64_t swp64(uint64_t* p, uint64_t v) {
    uint64_t old = 0;
    __asm__ volatile("swpal %1, %0, [%2]" : "=&r"(old) : "r"(v), "r"(p) : "memory");
    return old;
}

// CAS compares Rs with memory and writes the loaded memory value back to Rs
// (on success Rs already holds that value). Rt holds the desired value.
static uint64_t cas64(uint64_t* p, uint64_t expected, uint64_t desired) {
    uint64_t old = expected;
    __asm__ volatile("casal %0, %1, [%2]" : "+r"(old) : "r"(desired), "r"(p) : "memory");
    return old;
}

static uint32_t cas32(uint32_t* p, uint32_t expected, uint32_t desired) {
    uint32_t old = expected;
    __asm__ volatile("casa %w0, %w1, [%2]" : "+r"(old) : "r"(desired), "r"(p) : "memory");
    return old;
}

static uint32_t cas16(uint16_t* p, uint16_t expected, uint16_t desired) {
    uint32_t old = expected;
    __asm__ volatile("casalh %w0, %w1, [%2]" : "+r"(old) : "r"((uint32_t)desired), "r"(p) : "memory");
    return old & 0xFFFFu;
}

static uint32_t cas8(uint8_t* p, uint8_t expected, uint8_t desired) {
    uint32_t old = expected;
    __asm__ volatile("casab %w0, %w1, [%2]" : "+r"(old) : "r"((uint32_t)desired), "r"(p) : "memory");
    return old & 0xFFu;
}

// CASP compares a pair of W registers against an 8-byte memory location.
static uint64_t casp64(uint64_t* p, uint32_t exp_lo, uint32_t exp_hi,
    uint32_t des_lo, uint32_t des_hi, uint32_t* out_lo, uint32_t* out_hi) {
    uint64_t old = 0;
    __asm__ volatile(
        "mov w8, %w1\n"
        "mov w9, %w2\n"
        "mov w10, %w3\n"
        "mov w11, %w4\n"
        "caspal w8, w9, w10, w11, [%5]\n"
        "mov %w0, w8\n"
        "orr %0, %0, x9, lsl #32\n"
        : "=&r"(old)
        : "r"(exp_lo), "r"(exp_hi), "r"(des_lo), "r"(des_hi), "r"(p)
        : "x8", "x9", "x10", "x11", "memory");
    *out_lo = (uint32_t)old;
    *out_hi = (uint32_t)(old >> 32);
    return old;
}

// CASP compares a pair of X registers against a 16-byte memory location.
static void casp128(unsigned __int128* p, uint64_t exp_lo, uint64_t exp_hi,
    uint64_t des_lo, uint64_t des_hi, uint64_t* out_lo, uint64_t* out_hi) {
    uint64_t olo = 0, ohi = 0;
    __asm__ volatile(
        "mov x8, %2\n"
        "mov x9, %3\n"
        "mov x10, %4\n"
        "mov x11, %5\n"
        "caspal x8, x9, x10, x11, [%6]\n"
        "mov %0, x8\n"
        "mov %1, x9\n"
        : "=&r"(olo), "=&r"(ohi)
        : "r"(exp_lo), "r"(exp_hi), "r"(des_lo), "r"(des_hi), "r"(p)
        : "x8", "x9", "x10", "x11", "memory");
    *out_lo = olo;
    *out_hi = ohi;
}

static uint64_t ldapr64(uint64_t* p) {
    uint64_t v = 0;
    __asm__ volatile("ldapr %0, [%1]" : "=&r"(v) : "r"(p) : "memory");
    return v;
}

static uint32_t ldapr32(uint32_t* p) {
    uint32_t v = 0;
    __asm__ volatile("ldapr %w0, [%1]" : "=&r"(v) : "r"(p) : "memory");
    return v;
}

static uint32_t ldaprh(uint16_t* p) {
    uint32_t v = 0;
    __asm__ volatile("ldaprh %w0, [%1]" : "=&r"(v) : "r"(p) : "memory");
    return v;
}

static uint32_t ldaprb(uint8_t* p) {
    uint32_t v = 0;
    __asm__ volatile("ldaprb %w0, [%1]" : "=&r"(v) : "r"(p) : "memory");
    return v;
}

void NtProcessStartup(void* peb_arg) {
    (void)peb_arg;

    // LDADD family
    {
        uint64_t m64 = 0x100;
        CHECK(ldadd64(&m64, 0x23) == 0x100 && m64 == 0x123, 10);
        uint32_t m32 = 0xFFFFFFFFu;
        CHECK(ldadd32(&m32, 2) == 0xFFFFFFFFu && m32 == 1u, 11);
        uint16_t m16 = 0x1234;
        CHECK(ldaddh(&m16, 0xFFFEu) == 0x1234 && m16 == 0x1232, 12);
        uint8_t m8 = 0xFE;
        CHECK(ldaddb(&m8, 3) == 0xFE && m8 == 1, 13);

        uint32_t c32 = 0xF0;
        CHECK(ldclr32(&c32, 0x30) == 0xF0 && c32 == 0xC0, 14);
        uint32_t e32 = 0x0F;
        CHECK(ldeor32(&e32, 0x33) == 0x0F && e32 == 0x3C, 15);
        uint64_t s64 = 0x100000001ULL;
        CHECK(ldset64(&s64, 0x8000000000000000ULL) == 0x100000001ULL &&
            s64 == 0x8000000100000001ULL, 16);

        uint32_t sm = (uint32_t)-5;
        CHECK(ldsmax32(&sm, 3) == (uint32_t)-5 && sm == 3, 17);
        uint32_t sm2 = 7;
        CHECK(ldsmax32(&sm2, (uint32_t)-2) == 7 && sm2 == 7, 18);
        uint32_t sn = 9;
        CHECK(ldsmin32(&sn, (uint32_t)-1) == 9 && sn == (uint32_t)-1, 19);
        uint32_t um = 5;
        CHECK(ldumax32(&um, (uint32_t)-1) == 5 && um == (uint32_t)-1, 20);
        uint32_t un = (uint32_t)-1;
        CHECK(ldumin32(&un, 4) == (uint32_t)-1 && un == 4, 21);
    }

    // SWP
    {
        uint64_t s = 0x1111;
        CHECK(swp64(&s, 0x2222) == 0x1111 && s == 0x2222, 30);
    }

    // CAS family
    {
        uint64_t c = 5;
        CHECK(cas64(&c, 5, 9) == 5 && c == 9, 40);
        CHECK(cas64(&c, 5, 11) == 9 && c == 9, 41);
        uint32_t c32 = 0x10;
        CHECK(cas32(&c32, 0x10, 0x20) == 0x10 && c32 == 0x20, 42);
        CHECK(cas32(&c32, 0x10, 0x30) == 0x20 && c32 == 0x20, 43);
        uint16_t c16 = 0x1234;
        CHECK(cas16(&c16, 0x1234, 0xABCD) == 0x1234 && c16 == 0xABCD, 44);
        uint8_t c8 = 0x7F;
        CHECK(cas8(&c8, 0x7F, 0x80) == 0x7F && c8 == 0x80, 45);
    }

    // CASP
    {
        __attribute__((aligned(16))) uint64_t pair = 0;
        uint32_t lo = 0x11111111u, hi = 0x22222222u;
        uint64_t init = (uint64_t)lo | ((uint64_t)hi << 32);
        pair = init;
        uint32_t olo = 0, ohi = 0;
        uint64_t old = casp64(&pair, lo, hi, 0x33333333u, 0x44444444u, &olo, &ohi);
        CHECK(old == init, 51);
        CHECK(olo == lo && ohi == hi && pair == 0x4444444433333333ULL, 52);
        old = casp64(&pair, lo, hi, 1, 2, &olo, &ohi);
        CHECK(old == 0x4444444433333333ULL, 53);
        CHECK(olo == 0x33333333u && ohi == 0x44444444u && pair == 0x4444444433333333ULL, 54);

        __attribute__((aligned(16))) unsigned __int128 p128 = 0;
        uint64_t a = 0x0102030405060708ULL, b = 0x1112131415161718ULL;
        p128 = ((unsigned __int128)b << 64) | a;
        uint64_t olo64 = 0, ohi64 = 0;
        casp128(&p128, a, b, 0xAA, 0xBB, &olo64, &ohi64);
        CHECK(olo64 == a && ohi64 == b, 56);
        uint64_t lo128 = (uint64_t)p128, hi128 = (uint64_t)(p128 >> 64);
        CHECK(lo128 == 0xAA && hi128 == 0xBB, 57);
        casp128(&p128, a, b, 1, 2, &olo64, &ohi64);
        CHECK(olo64 == 0xAA && ohi64 == 0xBB, 59);
        CHECK(lo128 == 0xAA && hi128 == 0xBB, 60);
    }

    // LDAPR family
    {
        uint64_t v64 = 0xCAFEBABE12345678ULL;
        CHECK(ldapr64(&v64) == 0xCAFEBABE12345678ULL, 70);
        uint32_t v32 = 0xDEADBEEF;
        CHECK(ldapr32(&v32) == 0xDEADBEEF, 71);
        uint16_t v16 = 0xBEEF;
        CHECK(ldaprh(&v16) == 0xBEEF, 72);
        uint8_t v8 = 0xA5;
        CHECK(ldaprb(&v8) == 0xA5, 73);
    }

    finish(0);
}
