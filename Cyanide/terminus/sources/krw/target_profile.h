#import <Foundation/Foundation.h>
#include <stdbool.h>

NS_ASSUME_NONNULL_BEGIN

// Per-build kernel virtual-address/tag layout, mirrored from the signed
// offsets profile. Wide-VA (MTE) builds preserve the pointer tag nibble;
// classic 39-bit builds strip PAC/tag bits before arithmetic.
typedef struct {
    uint32_t bits;
    uint64_t vaMask;
    uint64_t signBit;
    uint64_t signExtendMask;
    uint64_t tagMask;
    uint32_t tagBits;
    uint32_t tagShift;
    bool preserveTag;
    bool topByteTag;
} KRWVALayout;

typedef struct {
    const char *identifier;
    const char *machine;
    const char *build;
    // Runtime-sealed public API surface for this exact profile.
    uint64_t capabilities;

    // The disclosure validates its exact kernelcache against the running
    // build, then this profile independently seals the expected static base.
    uint64_t staticKernelBase;
    uint64_t imageSize;
    uint64_t traceRingBase;
    uint64_t traceRingCounter;
    uint64_t scratchBase;
    uint64_t scratchSize;
    uint64_t textExecBase;
    uint64_t textExecProbeSize;
    uint64_t hostVMInfo64ControlBase;
    uint64_t hostVMInfo64DataBase;
    size_t hostVMInfo64Size;
    // Exact-build host_statistics64 cache record used for bounded bulk
    // copyout. Zero disables the cache-pointer backend for that profile.
    uint64_t bulkReadControlBase;
    uint64_t bulkReadDataBase;
    uint32_t bulkReadFlavor;
    uint32_t bulkReadCount;
    // A second frozen cache observes bulkReadControlBase+0x18 as data. This
    // acknowledges each primary-pointer store before it can be dereferenced.
    uint64_t bulkReadAckControlBase;
    uint64_t bulkReadAckDataBase;
    uint32_t bulkReadAckFlavor;
    uint32_t bulkReadAckCount;
    // Optional base of the post-parser {auxiliary, read-envelope} pointer
    // pair.  Zero means the target's caller uses the legacy pair below.
    uint32_t readPostObjectLinkOffset;
    uint32_t readSinkLowPlane;
    uint32_t readSinkHighPlane;
    uint32_t hwxCPUSubtype;

    const char *readTemplate;
    size_t readTemplateSize;
    const char *readTemplateSHA256;
    const char *writeTemplate;
    size_t writeTemplateSize;
    const char *writeTemplateSHA256;
    uint32_t writeLowPlane;
    uint32_t writeHighPlane;
    uint32_t exactBindVectorOffset;
    const char *exactWriteTemplate;
    size_t exactWriteTemplateSize;
    const char *exactWriteTemplateSHA256;
    const char *zeroTemplate;
    size_t zeroTemplateSize;
    const char *zeroTemplateSHA256;
    uint32_t zeroMapCount;
    // Low output plane write64_exact uses to reload the caller's procedure
    // pointer. Zero keeps the default: 163 for the two-map H18 carrier, 165
    // otherwise. iPhone14,5/24B156 pairs the H18 zero carrier with 165
    // (main-sp+0xe0). From Terminus PR #27 by @ogt1rth.
    uint32_t exactCallerProcedureLowPlane;
    // VA/tag layout for this build. This is the per-device source of truth
    // for pointer canonicalization (see lara-f2's va_layout handling).
    KRWVALayout vaLayout;
} KRWTargetProfile;

FOUNDATION_EXPORT const KRWTargetProfile *_Nullable
KRWTargetProfileFind(NSString *machine, NSString *build);

FOUNDATION_EXPORT NSString *KRWTargetProfileName(const KRWTargetProfile *profile);

// Runtime profile override for builds admitted by the signed lara offsets
// profile. The static table remains the offline fallback for known devices.
FOUNDATION_EXPORT bool KRWTargetProfileSetDynamic(const KRWTargetProfile *profile);
FOUNDATION_EXPORT void KRWTargetProfileClearDynamic(void);

NS_ASSUME_NONNULL_END
