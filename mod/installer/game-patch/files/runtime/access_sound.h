/* Sound for the access mod: short sounds placed all round you on headphones, for the walking
 * beacon and the auto walk beep. Included by access.c (a .h so the build does not compile it on its own).
 *
 * OpenAL Soft is loaded from the mod's own folder (openal_soft.dll, LGPL: see
 * openal-licence/COPYING.txt) when the script first asks for a sound, and plays everything.
 * Without it there is no sound and sound.ready() says so.
 *
 * Steam Audio (phonon.dll, Apache 2.0: see steam-audio-licence) places each sound: it renders
 * the sound for both ears (its HRTF) and muffles it when a wall is in the way, and OpenAL Soft
 * only plays the result as it is (OpenAL's own HRTF is not used). Without phonon.dll the sounds
 * are only panned left and right.
 *
 * Lua:  sound.ready()                       -> true/false, true when Steam Audio places the sounds
 *       sound.play(name, x, y, z, gain, pitch, blocked)  name: "knock", "lock", "chime", "beep", "bump"
 *                                           x right, y up, -z ahead of you, in metres;
 *                                           blocked: 0 to 1, how much a wall is in the way
 *       sound.engine()                      -> "steam" when Steam Audio places the sounds,
 *                                           "plain" when it could not start, "none" with no sound
 */
#include <math.h>

#define AL_FORMAT_MONO16 0x1101
#define AL_BUFFER 0x1009
#define AL_POSITION 0x1004
#define AL_GAIN 0x100A
#define AL_PITCH 0x1003
#define AL_SOURCE_RELATIVE 0x202
#define AL_REFERENCE_DISTANCE 0x1020
#define AL_ROLLOFF_FACTOR 0x1021
#define ALC_HRTF_SOFT 0x1992
#define ALC_HRTF_STATUS_SOFT 0x1993
#define SND_RATE 44100
#define SND_SOURCES 8

#define ALC_CONNECTED 0x313
#define AL_FORMAT_STEREO16 0x1103
#define AL_DIRECT_CHANNELS_SOFT 0x1033
typedef void* (*p_alcOpenDevice)(const char*);
typedef char (*p_alcCloseDevice)(void*);
typedef void (*p_alcDestroyContext)(void*);
typedef void* (*p_alcCreateContext)(void*, const int*);
typedef char (*p_alcMakeContextCurrent)(void*);
typedef void (*p_alcGetIntegerv)(void*, int, int, int*);
typedef void (*p_alGenBuffers)(int, unsigned*);
typedef void (*p_alBufferData)(unsigned, int, const void*, int, int);
typedef void (*p_alGenSources)(int, unsigned*);
typedef void (*p_alSourcei)(unsigned, int, int);
typedef void (*p_alSourcef)(unsigned, int, float);
typedef void (*p_alSource3f)(unsigned, int, float, float, float);
typedef void (*p_alSourcePlay)(unsigned);
typedef void (*p_alSourceStop)(unsigned);

static struct {
    int tried, ok, hrtf;
    void* dev; void* ctx;
    p_alcCloseDevice CloseDevice; p_alcDestroyContext DestroyContext;
    p_alcMakeContextCurrent MakeCurrent; p_alcGetIntegerv GetIntegerv;
    wchar_t defid[300];                 /* Windows' default output when the sound was opened */
    unsigned long long checked, failed; /* when the output was last checked; when opening it failed */
    p_alGenBuffers GenBuffers; p_alBufferData BufferData; p_alGenSources GenSources;
    p_alSourcei Sourcei; p_alSourcef Sourcef; p_alSource3f Source3f;
    p_alSourcePlay SourcePlay; p_alSourceStop SourceStop;
    unsigned buf[5];
    unsigned src[SND_SOURCES];
    unsigned sbuf[SND_SOURCES];         /* each source's own buffer, for Steam Audio's renderings */
    int next;
    short* pcm[5]; int len[5];          /* the sounds themselves, kept for Steam Audio */
} S;
static const char* SND_NAMES[5] = { "knock", "lock", "chime", "beep", "bump" };

/* the sounds, made here: mono 16-bit */
static int snd_making = -1;             /* which sound is being made (kept for Steam Audio) */
static unsigned snd_buffer(const short* d, int n) {
    unsigned b = 0;
    S.GenBuffers(1, &b);
    S.BufferData(b, AL_FORMAT_MONO16, d, n * 2, SND_RATE);
    if (snd_making >= 0 && snd_making < 5 && !S.pcm[snd_making]) {
        S.pcm[snd_making] = (short*)malloc(sizeof(short) * n);
        if (S.pcm[snd_making]) { memcpy(S.pcm[snd_making], d, sizeof(short) * n); S.len[snd_making] = n; }
    }
    return b;
}
static short snd_clip(double v) { if (v > 1) v = 1; if (v < -1) v = -1; return (short)(v * 32767); }
/* a short bright knock: a few tones and a touch of noise, struck and dying away (a pure tone is
 * hard to place) */
static unsigned snd_knock(double length, double base, double bright, double volume) {
    int n = (int)(SND_RATE * length);
    short* d = (short*)malloc(sizeof(short) * n);
    unsigned seed = 7; double noise = 0;
    for (int i = 0; i < n; i++) {
        double t = (double)i / SND_RATE;
        double env = (i < 60 ? i / 60.0 : 1.0) * exp(-t * 38);
        double v = sin(2 * M_PI * base * t) + 0.6 * sin(2 * M_PI * base * 2.01 * t)
                 + 0.35 * bright * sin(2 * M_PI * base * 3.03 * t) + 0.2 * bright * sin(2 * M_PI * base * 5.1 * t);
        seed = seed * 1103515245u + 12345u;
        noise = 0.6 * noise + 0.4 * (((seed >> 16) & 0x7FFF) / 16383.5 - 1.0);
        v = (v / 2.15 + 0.35 * bright * noise * exp(-t * 90)) * env;
        d[i] = snd_clip(v * volume);
    }
    unsigned b = snd_buffer(d, n);
    free(d);
    return b;
}
/* two quick rising notes: arrived (or a turn of the way reached) */
static unsigned snd_chime(double volume) {
    double f[2] = { 1175.0, 1568.0 }, ln[2] = { 0.07, 0.11 };
    int n = (int)(SND_RATE * (ln[0] + ln[1]));
    short* d = (short*)malloc(sizeof(short) * n);
    int k = 0;
    for (int j = 0; j < 2; j++) {
        int m = (int)(SND_RATE * ln[j]);
        for (int i = 0; i < m && k < n; i++, k++) {
            double t = (double)i / SND_RATE;
            double env = (i < 80 ? i / 80.0 : 1.0) * ((m - i) < 300 ? (m - i) / 300.0 : 1.0);
            d[k] = snd_clip((sin(2 * M_PI * f[j] * t) + 0.3 * sin(4 * M_PI * f[j] * t)) / 1.3 * env * volume);
        }
    }
    unsigned b = snd_buffer(d, k);
    free(d);
    return b;
}
/* a plain short beep */
static unsigned snd_beep(double freq, double length, double volume) {
    int n = (int)(SND_RATE * length);
    short* d = (short*)malloc(sizeof(short) * n);
    for (int i = 0; i < n; i++) {
        double env = i < 200 ? i / 200.0 : 1.0;
        if (n - i < 200) env = (n - i) / 200.0;
        d[i] = snd_clip(sin(2 * M_PI * freq * i / SND_RATE) * env * volume);
    }
    unsigned b = snd_buffer(d, n);
    free(d);
    return b;
}

static void* snd_sym(void* lib, const char* name) {
#ifdef _WIN32
    return (void*)GetProcAddress((HMODULE)lib, name);
#else
    (void)lib; (void)name; return NULL;
#endif
}
#ifdef _WIN32
/* Windows' default sound output, by its id (Core Audio, through ole32 loaded here). Sound goes to
 * the output that was the default when it was opened; when you switch to other headphones or
 * speakers, or unplug them, it is opened again on the new default. */
typedef struct snd_IMMDevice snd_IMMDevice;
typedef struct {
    void* QueryInterface; ULONG (STDMETHODCALLTYPE* AddRef)(void*); ULONG (STDMETHODCALLTYPE* Release)(void*);
    void* Activate; void* OpenPropertyStore; HRESULT (STDMETHODCALLTYPE* GetId)(void*, wchar_t**); void* GetState;
} snd_IMMDeviceVtbl;
struct snd_IMMDevice { snd_IMMDeviceVtbl* v; };
typedef struct {
    void* QueryInterface; ULONG (STDMETHODCALLTYPE* AddRef)(void*); ULONG (STDMETHODCALLTYPE* Release)(void*);
    void* EnumAudioEndpoints; HRESULT (STDMETHODCALLTYPE* GetDefaultAudioEndpoint)(void*, int, int, snd_IMMDevice**);
} snd_IEnumVtbl;
typedef struct { snd_IEnumVtbl* v; } snd_IEnum;
static int snd_default_id(wchar_t* out, int n) {
    static int loaded = 0;
    static HRESULT (WINAPI* CoInit)(void*, DWORD);
    static HRESULT (WINAPI* CoCreate)(const GUID*, void*, DWORD, const GUID*, void**);
    static void (WINAPI* CoFree)(void*);
    static snd_IEnum* en = NULL;
    static const GUID clsid = { 0xBCDE0395, 0xE52F, 0x467C, { 0x8E, 0x3D, 0xC4, 0x57, 0x92, 0x91, 0x69, 0x2E } };
    static const GUID iid = { 0xA95664D2, 0x9614, 0x4F35, { 0xA7, 0x46, 0xDE, 0x8D, 0xB6, 0x36, 0x17, 0xE6 } };
    out[0] = 0;
    if (!loaded) {
        loaded = 1;
        HMODULE ole = LoadLibraryA("ole32.dll");
        if (!ole) return 0;
        CoInit = (HRESULT (WINAPI*)(void*, DWORD))(void*)GetProcAddress(ole, "CoInitializeEx");
        CoCreate = (HRESULT (WINAPI*)(const GUID*, void*, DWORD, const GUID*, void**))(void*)GetProcAddress(ole, "CoCreateInstance");
        CoFree = (void (WINAPI*)(void*))(void*)GetProcAddress(ole, "CoTaskMemFree");
        if (!CoInit || !CoCreate || !CoFree) return 0;
        CoInit(NULL, 0 /* COINIT_MULTITHREADED */);
        if (FAILED(CoCreate(&clsid, NULL, 1 /* CLSCTX_INPROC_SERVER */, &iid, (void**)&en))) en = NULL;
    }
    if (!en) return 0;
    snd_IMMDevice* d = NULL;
    if (FAILED(en->v->GetDefaultAudioEndpoint(en, 0 /* eRender */, 0 /* eConsole */, &d)) || !d) return 0;
    wchar_t* id = NULL;
    int ok = 0;
    if (SUCCEEDED(d->v->GetId(d, &id)) && id) {
        wcsncpy(out, id, n - 1);
        out[n - 1] = 0;
        CoFree(id);
        ok = 1;
    }
    d->v->Release(d);
    return ok;
}
#endif
/* ---- Steam Audio (phonon.dll, loaded from the mod's folder) ----
 * Its types, as phonon.h (4.8) has them, so the build does not need its headers. */
#define SA_VERSION ((4u << 16) | (8u << 8) | 1u)
#define SA_FRAME 256
typedef struct { unsigned version; void* log; void* alloc; void* free_; int simd; int flags; } sa_ContextSettings;
typedef struct { int type; const char* sofaFileName; const unsigned char* sofaData; int sofaDataSize; float volume; int normType; } sa_HRTFSettings;
typedef struct { int samplingRate; int frameSize; } sa_AudioSettings;
typedef struct { void* hrtf; } sa_BinauralSettings;
typedef struct { float x, y, z; } sa_Vector3;
typedef struct { sa_Vector3 direction; int interpolation; float spatialBlend; void* hrtf; float* peakDelays; } sa_BinauralParams;
typedef struct { int numChannels; } sa_DirectSettings;
typedef struct { int flags; int transmissionType; float distanceAttenuation; float airAbsorption[3]; float directivity; float occlusion; float transmission[3]; } sa_DirectParams;
typedef struct { int numChannels; int numSamples; float** data; } sa_AudioBuffer;
typedef int (*p_iplContextCreate)(sa_ContextSettings*, void**);
typedef int (*p_iplHRTFCreate)(void*, sa_AudioSettings*, sa_HRTFSettings*, void**);
typedef int (*p_iplBinauralEffectCreate)(void*, sa_AudioSettings*, sa_BinauralSettings*, void**);
typedef void (*p_iplBinauralEffectReset)(void*);
typedef int (*p_iplBinauralEffectApply)(void*, sa_BinauralParams*, sa_AudioBuffer*, sa_AudioBuffer*);
typedef int (*p_iplBinauralEffectGetTailSize)(void*);
typedef int (*p_iplDirectEffectCreate)(void*, sa_AudioSettings*, sa_DirectSettings*, void**);
typedef void (*p_iplDirectEffectReset)(void*);
typedef int (*p_iplDirectEffectApply)(void*, sa_DirectParams*, sa_AudioBuffer*, sa_AudioBuffer*);
#define SA_DIRECT_OCCLUSION (1 << 3)
#define SA_DIRECT_TRANSMISSION (1 << 4)
#define SA_TRANSMISSION_FREQDEPENDENT 1
#define SA_HRTF_BILINEAR 1

static struct {
    int tried, ok;
    void* ctx; void* hrtf; void* bin; void* dir;
    int tail;
    p_iplBinauralEffectReset BinReset; p_iplBinauralEffectApply BinApply;
    p_iplDirectEffectReset DirReset; p_iplDirectEffectApply DirApply;
    float in[SA_FRAME], mid[SA_FRAME], outL[SA_FRAME], outR[SA_FRAME];
} SA;

static int sa_init(void) {
    if (SA.tried) return SA.ok;
    SA.tried = 1;
#ifdef _WIN32
    char p[700];
    snprintf(p, sizeof p, "%sphonon.dll", g_dir);
    HMODULE lib = LoadLibraryA(p);
    if (!lib) { fprintf(stderr, "access: no Steam Audio (%s not loaded), OpenAL places the sounds\n", p); return 0; }
#define SA_SYM(name) snd_sym(lib, name)
#else
    void* lib = NULL;
#define SA_SYM(name) sa_sym_linux(name)
#endif
    p_iplContextCreate ContextCreate = (p_iplContextCreate)SA_SYM("iplContextCreate");
    p_iplHRTFCreate HRTFCreate = (p_iplHRTFCreate)SA_SYM("iplHRTFCreate");
    p_iplBinauralEffectCreate BinCreate = (p_iplBinauralEffectCreate)SA_SYM("iplBinauralEffectCreate");
    p_iplBinauralEffectGetTailSize BinTail = (p_iplBinauralEffectGetTailSize)SA_SYM("iplBinauralEffectGetTailSize");
    p_iplDirectEffectCreate DirCreate = (p_iplDirectEffectCreate)SA_SYM("iplDirectEffectCreate");
    SA.BinReset = (p_iplBinauralEffectReset)SA_SYM("iplBinauralEffectReset");
    SA.BinApply = (p_iplBinauralEffectApply)SA_SYM("iplBinauralEffectApply");
    SA.DirReset = (p_iplDirectEffectReset)SA_SYM("iplDirectEffectReset");
    SA.DirApply = (p_iplDirectEffectApply)SA_SYM("iplDirectEffectApply");
    (void)lib;
    if (!ContextCreate || !HRTFCreate || !BinCreate || !DirCreate || !SA.BinReset || !SA.BinApply || !SA.DirReset || !SA.DirApply) {
        fprintf(stderr, "access: no Steam Audio (phonon.dll is not the expected version)\n");
        return 0;
    }
    sa_ContextSettings cs; memset(&cs, 0, sizeof cs);
    cs.version = SA_VERSION;
    if (ContextCreate(&cs, &SA.ctx) != 0 || !SA.ctx) { fprintf(stderr, "access: no Steam Audio (it would not start)\n"); return 0; }
    sa_AudioSettings as = { SND_RATE, SA_FRAME };
    sa_HRTFSettings hs; memset(&hs, 0, sizeof hs);
    hs.volume = 1.0f;                   /* type 0: its own HRTF; normType 0: as it is */
    if (HRTFCreate(SA.ctx, &as, &hs, &SA.hrtf) != 0 || !SA.hrtf) { fprintf(stderr, "access: no Steam Audio (no HRTF)\n"); return 0; }
    sa_BinauralSettings bs = { SA.hrtf };
    if (BinCreate(SA.ctx, &as, &bs, &SA.bin) != 0 || !SA.bin) return 0;
    sa_DirectSettings ds = { 1 };
    if (DirCreate(SA.ctx, &as, &ds, &SA.dir) != 0 || !SA.dir) return 0;
    SA.tail = BinTail ? BinTail(SA.bin) : SA_FRAME * 2;
    if (SA.tail < 0 || SA.tail > SND_RATE) SA.tail = SA_FRAME * 2;
    SA.ok = 1;
    fprintf(stderr, "access: Steam Audio ready\n");
    return 1;
}
/* One sound for both ears: the mono sound from where it is (x right, y up, -z ahead), muffled
 * by how much a wall is in the way. Returns 16-bit stereo, *frames of it; free() it after. */
static short* sa_render(const short* pcm, int n, float x, float y, float z, float blocked, int* frames) {
    *frames = 0;
    if (!SA.ok || !pcm || n <= 0) return NULL;
    float d = sqrtf(x * x + y * y + z * z);
    sa_Vector3 dir = { 0.0f, 0.0f, -1.0f };
    if (d > 0.001f) { dir.x = x / d; dir.y = y / d; dir.z = z / d; }
    int total = n + SA.tail + SA_FRAME;
    int nf = (total + SA_FRAME - 1) / SA_FRAME;
    short* out = (short*)malloc(sizeof(short) * 2 * nf * SA_FRAME);
    if (!out) return NULL;
    SA.BinReset(SA.bin);
    SA.DirReset(SA.dir);
    if (blocked < 0) blocked = 0;
    if (blocked > 1) blocked = 1;
    float* pin = SA.in; float* pmid = SA.mid; float* pout[2] = { SA.outL, SA.outR };
    sa_AudioBuffer bufin = { 1, SA_FRAME, &pin }, bufmid = { 1, SA_FRAME, &pmid }, bufout = { 2, SA_FRAME, pout };
    sa_BinauralParams bp; memset(&bp, 0, sizeof bp);
    bp.direction = dir;
    bp.interpolation = SA_HRTF_BILINEAR;
    bp.spatialBlend = 1.0f;
    bp.hrtf = SA.hrtf;
    sa_DirectParams dp; memset(&dp, 0, sizeof dp);
    /* behind a wall: what gets through is quieter, and the high notes most of all (a wall
     * passes the low ones) */
    dp.flags = SA_DIRECT_OCCLUSION | SA_DIRECT_TRANSMISSION;
    dp.transmissionType = SA_TRANSMISSION_FREQDEPENDENT;
    dp.distanceAttenuation = 1.0f;
    dp.airAbsorption[0] = dp.airAbsorption[1] = dp.airAbsorption[2] = 1.0f;
    dp.directivity = 1.0f;
    dp.occlusion = 1.0f - blocked;      /* (Steam Audio's occlusion: how much of it is in sight) */
    dp.transmission[0] = 0.45f; dp.transmission[1] = 0.12f; dp.transmission[2] = 0.03f;
    int muffle = blocked > 0.001f;
    for (int f = 0; f < nf; f++) {
        for (int i = 0; i < SA_FRAME; i++) {
            int k = f * SA_FRAME + i;
            SA.in[i] = k < n ? pcm[k] / 32768.0f : 0.0f;
        }
        if (muffle) {
            SA.DirApply(SA.dir, &dp, &bufin, &bufmid);
            SA.BinApply(SA.bin, &bp, &bufmid, &bufout);
        } else {
            SA.BinApply(SA.bin, &bp, &bufin, &bufout);
        }
        for (int i = 0; i < SA_FRAME; i++) {
            out[(f * SA_FRAME + i) * 2] = snd_clip(SA.outL[i]);
            out[(f * SA_FRAME + i) * 2 + 1] = snd_clip(SA.outR[i]);
        }
    }
    *frames = nf * SA_FRAME;
    return out;
}
static int sa_wanted(void) { return 1; }
/* Renderings kept for reuse: the same sound from the same way (to 5 degrees) and as muffled
 * (to a tenth) is the same sound, so it is worked out once. Working each one out afresh, every
 * beep of auto walk (several a second, close in) made the game stutter. */
#define SA_CACHE 64
static struct { int used, k, az, el, bl; unsigned buf, stamp; } SAC[SA_CACHE];
static unsigned SAC_stamp;
static unsigned SRC_BUF[SND_SOURCES];   /* the cached buffer each source is playing, 0 if none */
static unsigned sa_cached(int k, float x, float y, float z, float blocked) {
    float d = sqrtf(x * x + y * y + z * z);
    int az = 0, el = 0;
    if (d > 0.001f) {
        az = (int)lroundf(atan2f(x, -z) * 57.2958f / 5.0f);
        el = (int)lroundf(asinf(y / d) * 57.2958f / 5.0f);
    }
    if (blocked < 0) blocked = 0;
    if (blocked > 1) blocked = 1;
    int bl = (int)lroundf(blocked * 10.0f);
    SAC_stamp++;
    int free_i = -1, old_i = 0;
    for (int i = 0; i < SA_CACHE; i++) {
        if (SAC[i].used && SAC[i].k == k && SAC[i].az == az && SAC[i].el == el && SAC[i].bl == bl) {
            SAC[i].stamp = SAC_stamp;
            return SAC[i].buf;
        }
        if (!SAC[i].used && free_i < 0) free_i = i;
        if (SAC[i].stamp < SAC[old_i].stamp) old_i = i;
    }
    int i = free_i >= 0 ? free_i : old_i;
    /* (rendered from the bucket's own way, so a reused one is the same as a fresh one) */
    float rd = d > 0.001f ? d : 1.0f;
    float a = az * 5.0f / 57.2958f, e = el * 5.0f / 57.2958f;
    float rx = sinf(a) * cosf(e) * rd, rz = -cosf(a) * cosf(e) * rd, ry = sinf(e) * rd;
    int frames = 0;
    short* st = sa_render(S.pcm[k], S.len[k], rx, ry, rz, bl / 10.0f, &frames);
    if (!st) return 0;
    if (!SAC[i].used) { S.GenBuffers(1, &SAC[i].buf); }
    else {
        /* the old one may still be playing: stop whatever plays it before it is refilled */
        for (int j = 0; j < SND_SOURCES; j++) if (SRC_BUF[j] == SAC[i].buf) { S.SourceStop(S.src[j]); S.Sourcei(S.src[j], AL_BUFFER, 0); SRC_BUF[j] = 0; }
    }
    S.BufferData(SAC[i].buf, AL_FORMAT_STEREO16, st, frames * 4, SND_RATE);
    free(st);
    SAC[i].used = 1; SAC[i].k = k; SAC[i].az = az; SAC[i].el = el; SAC[i].bl = bl; SAC[i].stamp = SAC_stamp;
    return SAC[i].buf;
}

static void snd_close(void) {
    if (S.ok || S.ctx || S.dev) {
        if (S.MakeCurrent) S.MakeCurrent(NULL);
        if (S.ctx && S.DestroyContext) S.DestroyContext(S.ctx);
        if (S.dev && S.CloseDevice) S.CloseDevice(S.dev);
    }
    S.ctx = S.dev = NULL;
    S.ok = 0;
    S.tried = 0;
    S.next = 0;
    /* (the kept renderings were the old output's: start again) */
    memset(SAC, 0, sizeof SAC);
    memset(SRC_BUF, 0, sizeof SRC_BUF);
}
static void snd_init(void);
/* now and then (every second and a half, when a sound is wanted): still on the output Windows
 * uses? If it was unplugged or another one became the default, open the sound again there. */
static void snd_watch(void) {
#ifdef _WIN32
    unsigned long long now = GetTickCount64();
    if (now - S.checked < 1500) return;
    S.checked = now;
    if (S.ok) {
        int c = 1;
        if (S.GetIntegerv) S.GetIntegerv(S.dev, ALC_CONNECTED, 1, &c);
        wchar_t cur[300];
        int changed = snd_default_id(cur, 300) && S.defid[0] && wcscmp(cur, S.defid) != 0;
        if (!c || changed) {
            fprintf(stderr, "access: sound output %s, opening the sound again\n", c ? "changed" : "lost");
            snd_close();
        }
    } else if (S.tried && S.failed && now - S.failed > 5000) {
        /* (no output when it was opened: try again) */
        snd_close();
    }
#endif
}
static void snd_init(void) {
    if (S.tried) return;
    S.tried = 1;
#ifdef _WIN32
    char p[700];
    snprintf(p, sizeof p, "%sopenal_soft.dll", g_dir);
    HMODULE lib = LoadLibraryA(p);
    if (!lib) { fprintf(stderr, "access: no 3D sound (%s not loaded)\n", p); return; }
    p_alcOpenDevice OpenDevice = (p_alcOpenDevice)snd_sym(lib, "alcOpenDevice");
    p_alcCreateContext CreateContext = (p_alcCreateContext)snd_sym(lib, "alcCreateContext");
    p_alcMakeContextCurrent MakeCurrent = (p_alcMakeContextCurrent)snd_sym(lib, "alcMakeContextCurrent");
    p_alcGetIntegerv GetIntegerv = (p_alcGetIntegerv)snd_sym(lib, "alcGetIntegerv");
    S.GenBuffers = (p_alGenBuffers)snd_sym(lib, "alGenBuffers");
    S.BufferData = (p_alBufferData)snd_sym(lib, "alBufferData");
    S.GenSources = (p_alGenSources)snd_sym(lib, "alGenSources");
    S.Sourcei = (p_alSourcei)snd_sym(lib, "alSourcei");
    S.Sourcef = (p_alSourcef)snd_sym(lib, "alSourcef");
    S.Source3f = (p_alSource3f)snd_sym(lib, "alSource3f");
    S.SourcePlay = (p_alSourcePlay)snd_sym(lib, "alSourcePlay");
    S.SourceStop = (p_alSourceStop)snd_sym(lib, "alSourceStop");
    if (!OpenDevice || !CreateContext || !MakeCurrent || !S.GenBuffers || !S.BufferData || !S.GenSources ||
        !S.Sourcei || !S.Sourcef || !S.Source3f || !S.SourcePlay || !S.SourceStop) return;
    S.CloseDevice = (p_alcCloseDevice)snd_sym(lib, "alcCloseDevice");
    S.DestroyContext = (p_alcDestroyContext)snd_sym(lib, "alcDestroyContext");
    S.MakeCurrent = MakeCurrent;
    S.GetIntegerv = GetIntegerv;
    snd_default_id(S.defid, 300);
    void* dev = OpenDevice(NULL);
    if (!dev) { fprintf(stderr, "access: no 3D sound (no sound device)\n"); S.failed = GetTickCount64(); return; }
    S.dev = dev;
    int attrs[3] = { ALC_HRTF_SOFT, 0, 0 };   /* (Steam Audio does the placing, not OpenAL's HRTF) */
    void* ctx = CreateContext(dev, attrs);
    if (!ctx || !MakeCurrent(ctx)) { S.failed = GetTickCount64(); return; }
    S.ctx = ctx;
    S.failed = 0;
    int st = 0;
    if (GetIntegerv) GetIntegerv(dev, ALC_HRTF_STATUS_SOFT, 1, &st);
    S.hrtf = (st == 1 || st == 3 || st == 4);
    snd_making = 0; S.buf[0] = snd_knock(0.09, 520.0, 1.0, 0.8);
    snd_making = 1; S.buf[1] = snd_knock(0.07, 880.0, 1.4, 0.6);
    snd_making = 2; S.buf[2] = snd_chime(0.6);
    snd_making = 3; S.buf[3] = snd_beep(880.0, 0.05, 0.45);
    snd_making = 4; S.buf[4] = snd_knock(0.12, 160.0, 0.6, 0.9);
    snd_making = -1;
    S.GenSources(SND_SOURCES, S.src);
    S.GenBuffers(SND_SOURCES, S.sbuf);
    for (int i = 0; i < SND_SOURCES; i++) {
        S.Sourcei(S.src[i], AL_SOURCE_RELATIVE, 1);           /* placed round the listener, who never moves */
        S.Sourcef(S.src[i], AL_REFERENCE_DISTANCE, 1.5f);
        S.Sourcef(S.src[i], AL_ROLLOFF_FACTOR, 0.6f);
    }
    S.ok = 1;
    fprintf(stderr, "access: 3D sound ready, HRTF %s\n", S.hrtf ? "on" : "off");
    if (sa_wanted()) sa_init();
#endif
}
static int snd_ready(lua_State* l) {
    snd_watch();
    snd_init();
    lua_pushboolean(l, S.ok);
    lua_pushboolean(l, S.ok && SA.ok);
    return 2;
}
static int snd_play(lua_State* l) {
    snd_watch();
    snd_init();
    if (!S.ok) { lua_pushboolean(l, 0); return 1; }
    const char* name = luaL_checkstring(l, 1);
    int k = -1;
    for (int i = 0; i < 5; i++) if (!strcmp(name, SND_NAMES[i])) k = i;
    if (k < 0) { lua_pushboolean(l, 0); return 1; }
    float x = (float)luaL_optnumber(l, 2, 0), y = (float)luaL_optnumber(l, 3, 0), z = (float)luaL_optnumber(l, 4, -1);
    float gain = (float)luaL_optnumber(l, 5, 1), pitch = (float)luaL_optnumber(l, 6, 1);
    float blocked = (float)luaL_optnumber(l, 7, 0);
    int slot = S.next;
    unsigned s = S.src[slot];
    S.next = (S.next + 1) % SND_SOURCES;
    S.SourceStop(s);
    if (sa_wanted() && SA.ok && S.pcm[k]) {
        /* Steam Audio renders it for both ears; OpenAL plays that as it is, at the listener,
         * so the quieter-further-away is worked out here, as OpenAL would (1.5 metres, 0.6) */
        unsigned cb = sa_cached(k, x, y, z, blocked);
        if (cb) {
            float d = sqrtf(x * x + y * y + z * z);
            if (d < 1.5f) d = 1.5f;
            float att = 1.5f / (1.5f + 0.6f * (d - 1.5f));
            S.Sourcei(s, AL_BUFFER, (int)cb);
            SRC_BUF[slot] = cb;
            S.Sourcei(s, AL_DIRECT_CHANNELS_SOFT, 1);
            S.Sourcef(s, AL_GAIN, gain * att);
            S.Sourcef(s, AL_PITCH, pitch > 0.1f ? pitch : 1.0f);
            S.Source3f(s, AL_POSITION, 0.0f, 0.0f, 0.0f);
            S.SourcePlay(s);
            lua_pushboolean(l, 1);
            return 1;
        }
    }
    S.Sourcei(s, AL_DIRECT_CHANNELS_SOFT, 0);
    S.Sourcei(s, AL_BUFFER, (int)S.buf[k]);
    SRC_BUF[slot] = 0;
    /* (Steam Audio did not start: only panned, and behind a wall just quieter) */
    if (blocked > 0) gain *= 1.0f - 0.6f * (blocked > 1 ? 1.0f : blocked);
    S.Sourcef(s, AL_GAIN, gain);
    S.Sourcef(s, AL_PITCH, pitch > 0.1f ? pitch : 1.0f);
    S.Source3f(s, AL_POSITION, x, y, z);
    S.SourcePlay(s);
    lua_pushboolean(l, 1);
    return 1;
}
/* sound.engine(): "steam" when Steam Audio places the sounds, "plain" when it could not start
 * (only panned), "none" with no sound at all */
static int snd_engine(lua_State* l) {
    snd_watch();
    snd_init();
    lua_pushstring(l, !S.ok ? "none" : SA.ok ? "steam" : "plain");
    return 1;
}
