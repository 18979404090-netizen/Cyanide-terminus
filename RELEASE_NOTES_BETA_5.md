# Cyanide Terminus — Beta 5

> ⚠️ **Still an early beta.** On iOS 27, a tweak run can crash or restart your iPhone. Back up anything important first.

Beta 5 replaces Cyanide's vendored Terminus exploit core with the newer upstream version. It keeps Cyanide's kernelcache download path.

The app shows this beta as version 2.0.4. Beta 4 was 2.0.3.

**Before you update:** restart your iPhone, then install Beta 5 over Beta 4.

**On iOS 17, 18 or 26?** Stay on [Beta 2](https://github.com/kolbicz/Cyanide-terminus/releases/tag/beta-2). Beta 5 only runs on iOS 27.

## Changed

- **New Terminus core:** kernel addresses and ANE models are now derived from the exact kernelcache and the running ANE hardware instead of Cyanide's large static target table. This is the main change from upstream Terminus.
- **Socket carrier:** the newer core uses its persistent socket path for kernel reads and writes on supported targets. Cyanide's KASLR memory tuning and its kernelcache download retry/error reporting are kept.
- **Kernelcache download:** Cyanide still downloads the exact-build kernelcache from Apple. The new core uses a new cache format, so the first run after updating downloads it again. The log still shows each failed attempt and the reason.
- **Kernel read/write tested:** the new core passed the KASLR, carrier and kernel-header read test on an iPhone 11 Pro with iOS 27.2.1 and an iPhone 17 Pro Max with iOS 27.0.1.
- **RemoteCall layout and teardown:** upstream's live layout resolver is included. On a 42-bit kernel it proves the process, task, thread, TRO and IPC relationships from the exact kernelcache and requires the socket carrier. The layout-only self-test passed on the iPhone 17 Pro Max with iOS 27.0.1. The 42-bit Duo one-shot and general-session self-tests also passed there, including two consecutive sessions; on normal session end the handler is cleared through XNU and the machine flags are restored, so the cleanup did not ask for a restart.

## Not finished in this beta

- **Upstream RemoteCall orchestration not yet ported:** SpringBoard RemoteCall and tweaks still use Cyanide's existing orchestration layer. Upstream's newer RemoteCall engine and its 39-bit Legacy RemoteCall path are not part of this beta yet. The live layout resolver, 42-bit Duo handler teardown, stale-action handling and machine-flag restore are included.
- **iPhone 11 family and SE (2nd generation):** the SpringBoard session is not supported on A13 in this build. Tools and tweaks that need that session are unavailable there; kernel read/write works. This corrects the device list in earlier beta notes.
- **iPad Air 5 is not supported:** a 27.0.1 diagnostic self-test run on the iPad Air 5 (`iPad13,17`) panicked in a kernel data abort with a tagged 42-bit M1 pointer. The previous self-test-only allowance has been removed. This build blocks the iPad Air 5 even with the hidden `-TerminusSelfTest YES` argument; do not arm Terminus on it.
- **Other iPhones:** the new core, layout resolver and 42-bit Duo session path have only been tested by Cyanide on the iPhone 11 Pro and iPhone 17 Pro Max. No tweak run was performed on the iPhone 17 Pro Max; treat tweak results on other models as unconfirmed.

## Also in this beta

Beta 5 includes the Beta 4 changes: the iOS 27.0 enablement, OTA update blocking, the restart-recovery fixes, three-attempt kernelcache download, Process Viewer, System Info, file tools and the localization fixes. See [Beta 4](RELEASE_NOTES_BETA_4.md) for those notes.
