typedef unsigned int U;
typedef unsigned short W;
typedef unsigned long long U64;
typedef unsigned char B;
typedef void* H;
typedef int S;

__declspec(dllimport) H CreateCompatibleDC(H hdc);
__declspec(dllimport) H CreateFontIndirectW(const void* lf);
__declspec(dllimport) H SelectObject(H hdc, H obj);
__declspec(dllimport) U GetFontData(H hdc, U table, U off, void* buf, U cb);
__declspec(dllimport) S NtWriteFile(H, H, void*, void*, void*, const void*, U, void*);
__declspec(dllimport) S NtTerminateProcess(H, S);

static void nwrite(const void* p, U n) {
    void* iosb[4];
    NtWriteFile((H)8, 0, 0, 0, iosb, p, n, 0);
}

static void puts1(const char* s) {
    U n = 0;
    while (s[n]) n++;
    nwrite(s, n);
}

static void putdec(U v) {
    char b[16];
    int i = 0;
    if (!v) {
        nwrite("0", 1);
        return;
    }
    while (v) {
        b[i++] = (char)('0' + v % 10);
        v /= 10;
    }
    while (i--) nwrite(&b[i], 1);
}

static void puthex(U v) {
    char b[11];
    b[0] = '0';
    b[1] = 'x';
    for (int i = 0; i < 8; ++i) {
        U n = (v >> (28 - i * 4)) & 15;
        b[2 + i] = (char)(n < 10 ? '0' + n : 'a' + n - 10);
    }
    nwrite(b, 10);
}

static B cmap_buf[0x4000];
static B name_buf[0x4000];

static void make_lf(B* lf, const W* face) {
    for (int i = 0; i < 92; ++i) lf[i] = 0;
    S h = -12;
    __builtin_memcpy(lf, &h, 4);
    S w = 400;
    __builtin_memcpy(lf + 16, &w, 4);
    for (int i = 0; i < 31 && face[i]; ++i) {
        lf[28 + i * 2] = (B)(face[i] & 0xFF);
        lf[29 + i * 2] = (B)(face[i] >> 8);
    }
}

void Entry(U64 peb) {
    (void)peb;
    B lf[92];
    static const W marlett[] = {'M', 'a', 'r', 'l', 'e', 't', 't', 0};
    static const W segoe[] = {'S', 'e', 'g', 'o', 'e', ' ', 'U', 'I', 0};
    int ok = 1;

    U bad = GetFontData(0, 0x70616D63u, 0, 0, 0);
    puts1("null_dc=");
    puthex(bad);
    puts1("\n");
    if (bad != 0xFFFFFFFFu) ok = 0;

    H dc = CreateCompatibleDC(0);
    puts1("dc=");
    puthex((U)(U64)dc);
    puts1("\n");
    make_lf(lf, marlett);
    H hf = CreateFontIndirectW(lf);
    puts1("marlett_font=");
    puthex((U)(U64)hf);
    puts1("\n");
    SelectObject(dc, hf);
    U cmap_sz = GetFontData(dc, 0x70616D63u, 0, 0, 0);
    puts1("marlett_cmap_size=");
    putdec(cmap_sz);
    puts1("\n");
    if (cmap_sz == 0xFFFFFFFFu || cmap_sz == 0 || cmap_sz > sizeof(cmap_buf)) ok = 0;
    if (cmap_sz != 0xFFFFFFFFu && cmap_sz > 0 && cmap_sz <= sizeof(cmap_buf)) {
        U got = GetFontData(dc, 0x70616D63u, 0, cmap_buf, cmap_sz);
        puts1("marlett_cmap_read=");
        putdec(got);
        puts1("\n");
        puts1("cmap_version=");
        puthex(cmap_buf[0]);
        puts1(" tables=");
        puthex(((U)cmap_buf[2] << 8) | cmap_buf[3]);
        puts1("\n");
        if (got != cmap_sz) ok = 0;
    }
    U missing = GetFontData(dc, 0x7A7A7A7Au, 0, 0, 0);
    puts1("missing_table=");
    puthex(missing);
    puts1("\n");
    if (missing != 0xFFFFFFFFu) ok = 0;

    make_lf(lf, segoe);
    hf = CreateFontIndirectW(lf);
    SelectObject(dc, hf);
    U name_sz = GetFontData(dc, 0x656D616Eu, 0, 0, 0);
    puts1("segoe_name_size=");
    putdec(name_sz);
    puts1("\n");
    if (name_sz == 0xFFFFFFFFu || name_sz == 0 || name_sz > sizeof(name_buf)) ok = 0;
    if (name_sz != 0xFFFFFFFFu && name_sz > 0 && name_sz <= sizeof(name_buf)) {
        U got = GetFontData(dc, 0x656D616Eu, 0, name_buf, name_sz);
        puts1("segoe_name_read=");
        putdec(got);
        puts1("\n");
        if (got != name_sz) ok = 0;
    }

    puts1(ok ? "FONTDATA PASS\n" : "FONTDATA FAIL\n");
    NtTerminateProcess((H)-1, ok ? 0 : 1);
}
