# Cyanide Terminus — Beta 5 preview

> ⚠️ **Still an early beta.** On iOS 27, a tweak run can crash or restart your iPhone. Back up anything important first.

Beta 5 is an upstream-core preview: it replaces Cyanide's vendored Terminus exploit core with the newer upstream version. It keeps Cyanide's kernelcache download path.

This preview does not yet include the local iPad Air 5 (M1) or iPhone 11 A13 RemoteCall work. Those paths remain disabled in this build; the local support branches are being ported into the new core.

The app shows this preview as version 2.0.4. Beta 4 was 2.0.3.

**Before you update:** restart your iPhone, then install this preview over Beta 4.

**On iOS 17, 18 or 26?** Stay on [Beta 2](https://github.com/kolbicz/Cyanide-terminus/releases/tag/beta-2). Beta 5 only runs on iOS 27.

## Changed

- **New Terminus core:** kernel addresses and ANE models are now derived from the exact kernelcache and the running ANE hardware instead of Cyanide's large static target table. This is the main change from upstream Terminus.
- **Socket carrier:** the newer core uses its persistent socket path for kernel reads and writes on supported targets. Cyanide's KASLR memory tuning and its kernelcache download retry/error reporting are kept.
- **Kernelcache download:** Cyanide still downloads the exact-build kernelcache from Apple. The new core uses a new cache format, so the first run after updating downloads it again. The log still shows each failed attempt and the reason.
- **Kernel read/write tested:** the new core passed the KASLR, carrier and kernel-header read test on an iPhone 11 Pro with iOS 27.2.1 and an iPhone 17 Pro Max with iOS 27.0.1.
- **RemoteCall layout and teardown:** upstream's live layout resolver is included. On a 42-bit kernel it proves the process, task, thread, TRO and IPC relationships from the exact kernelcache and requires the socket carrier. The layout-only self-test passed on the iPhone 17 Pro Max with iOS 27.0.1. The 42-bit Duo one-shot and general-session self-tests also passed there, including two consecutive sessions; on normal session end the handler is cleared through XNU and the machine flags are restored, so the cleanup did not ask for a restart.

## Testing focus

- **42-bit RemoteCall and MTE panics:** this preview includes upstream's live RemoteCall layout, 42-bit MTE tag preservation, socket carrier and XNU exception-handler teardown. Reports of a kernel tag-check panic while applying a SpringBoard tweak are especially relevant.
- **S9 and zero-store failures:** the new core derives the ANE carrier from the exact kernelcache and the live hardware. Cyanide's S9 store proof is retained. Reports where the zero carrier loaded but did not store (`zero64`/`S9 carriers`) are especially relevant.
- Please attach the newest `chain-*.log` and the panic log if the device restarts.

## Not included in this preview

- **Upstream RemoteCall orchestration:** SpringBoard RemoteCall and tweaks still use Cyanide's existing orchestration layer. Upstream's newer RemoteCall engine and its 39-bit Legacy RemoteCall path are not part of this preview yet. The live layout resolver, 42-bit Duo handler teardown, stale-action handling and machine-flag restore are included.
- **iPhone 11 family and SE (2nd generation):** kernel read/write works, but the SpringBoard session is not enabled in this preview. The local A13 RemoteCall path is still being ported into the new core. Tools and tweaks that need that session are unavailable in this preview.
- **iPad Air 5 (`iPad13,17`, M1):** not enabled in this preview. A diagnostic self-test using the new core without Cyanide's local M1 carrier path panicked in a kernel data abort with a tagged 42-bit pointer. The local M1 carrier, h13 clone fallback and RemoteCall offsets are being ported into the new core. This build blocks the iPad Air 5 even with the hidden `-TerminusSelfTest YES` argument; do not arm Terminus on it with this preview.
- **Other iPhones:** the new core, layout resolver and 42-bit Duo session path have only been tested by Cyanide on the iPhone 11 Pro and iPhone 17 Pro Max. No tweak run was performed on the iPhone 17 Pro Max; treat tweak results on other models as unconfirmed.

## Also in this preview

Beta 5 includes the Beta 4 changes: the iOS 27.0 enablement, OTA update blocking, the restart-recovery fixes, three-attempt kernelcache download, Process Viewer, System Info, file tools and the localization fixes. See [Beta 4](RELEASE_NOTES_BETA_4.md) for those notes.
