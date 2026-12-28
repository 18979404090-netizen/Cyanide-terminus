# Cyanide Terminus — Beta 5

> ⚠️ **Still an early beta.** On iOS 27, a tweak run can crash or restart your iPhone. Most tweaks last until the next respring or reboot, but tools that change files or settings, such as Block Updates and Lock Screen Duration, stay on until you undo them. Back up anything important first.

Beta 5 moves Cyanide to the newer Terminus core, brings tweaks to the iPhone 11 family and adds new Home Screen tweaks. It includes everything from the three Beta 5 previews.

The app shows this beta as version 2.0.7. The previews were 2.0.4 to 2.0.6, and Beta 4 was 2.0.3.

**Before you update:** restart your iPhone, then install Beta 5 over Beta 4 or a preview. The first run downloads the kernelcache again, so it takes longer.

**On iOS 17, 18 or 26?** Stay on [Beta 2](https://github.com/kolbicz/Cyanide-terminus/releases/tag/beta-2). Beta 5 only runs on iOS 27.

## New since preview 3

### Tweaks

- **Hide Dock Background** removes the glass behind the Dock icons and keeps the icons. It worked on an iPhone 17 Pro Max with 27.0.1, also with five Dock icons.
- **Hide Page Dots** removes the dots on the Home Screen. Swiping quickly across them to change pages still works. It worked on the same iPhone.

### One-time settings

These are under Settings → Tweaks. They haven't been confirmed on a phone yet.

- **Parallax** stops the wallpaper and icons from moving when you tilt the iPhone.
- **AirDrop for Everyone** removes the 10-minute limit.

### Tweak queue

- **Tap a queued tweak** to change its settings.
- **Apply a single tweak** without clearing the rest of the queue.
- **Cancel** no longer looks disabled.

### Fixed

- **Applying more tweaks after a run:** Cyanide can open one connection to the Home Screen each time it's launched. A second run could hang for five minutes or ask for a restart. It now tells you to close Cyanide and open it again, and offers a **Close…** button. If something really needs a restart, it still says so.
- **Lock Screen Duration** no longer needs a connection to the Home Screen, which crashed an iPhone 11 Pro in Beta 4. It now works there with 27.2.1.
- **iPhone restarting after you close Cyanide:** the previews could crash the iPhone if iOS ended Cyanide while it still had kernel access, for example when you swiped it away. Cyanide now gives up kernel access about 10 seconds after you leave it, and before a respring. After that, tools that need it ask for a new run.
- **Auto-add selected app to Dock** keeps WhatsApp when you choose it. Before, every launch changed it back to Watusi. If you had picked WhatsApp, choose it again once.
- **Choose Dock App** and **Choose Apps** could show an empty list on iOS 27. If that happens, they now list your Home Screen apps instead.
- **Block Updates** no longer gets stuck after you apply tweaks.
- **Root Access in File Browser** now offers to start a run when it needs kernel access, instead of only telling you to do it.

## New Terminus core

- **Fewer built-in tables:** Cyanide now works out most kernel details from your iPhone's exact kernelcache and hardware.
- **Faster runs:** normal kernel reads and writes use a faster path. On an iPhone 17 Pro Max with 27.0.1, a run with 3,355 calls took 23 seconds.
- **Cleaner end of a run:** Cyanide now removes its handler from the Home Screen process and checks that it's gone.
- **Clearer failure message:** if Cyanide can't find the kernel's position, it asks you to restart instead of trying again without a chance.
- **More reliable kernelcache downloads:** it prefers Apple's full restore files and handles servers that don't announce partial downloads.

## iPhone 11 family and SE (2nd generation)

Tweaks can now run on the iPhone 11, 11 Pro, 11 Pro Max and SE (2nd generation), through a separate connection method made for these models.

- **Tested:** on an iPhone 11 Pro with 27.2.1, Disable App Library and Zero Wake Animation applied without a Home Screen restart. The Disable App Library run took 65 seconds.
- **Not tested yet:** the other three models, and iOS 27.0, 27.0.1 and 27.2 on all four.

Start with one simple tweak on these models.

## Supported iPhones on iOS 27

Both the model and the exact iOS build must match. Compared with [Beta 4](https://github.com/kolbicz/Cyanide-terminus/releases/tag/beta-4), these are new:

| iPhone | iOS | Status |
| --- | --- | --- |
| iPhone 11 Pro | 27.2.1 (`24B156`) | Tweaks confirmed |
| iPhone 11 Pro | 27.0 (`24A437`), 27.0.1 (`24A446`), 27.2 (`24B119`) | Not confirmed yet |
| iPhone 11, 11 Pro Max, SE (2nd generation) | 27.0 (`24A437`), 27.0.1 (`24A446`), 27.2 (`24B119`), 27.2.1 (`24B156`) | Not confirmed yet |
| iPhone 12, 12 Pro | 27.0.1 (`24A446`) only | Not confirmed yet |

All models enabled in Beta 4 are still enabled. Those confirmations were made with the old core, so please report your result again. With the new core, Cyanide itself has only been tested on an iPhone 17 Pro Max (27.0.1) and an iPhone 11 Pro (27.2.1).

**Not supported:** the iPhone 12 mini and 12 Pro Max, the iPhone 12 and 12 Pro on other builds, betas of iOS 27, and iPads. A test on an iPad Air 5 (M1) ended in a crash, so Cyanide blocks it.

## Language

- **Czech (Čeština)** is new and complete.

## Known problems

- **One run per launch:** to apply more tweaks after a run, close Cyanide and open it again. Tools that connect to the Home Screen, such as Automation Banners, count as a run too, and may only say that SpringBoard could not be reached.
- **Don't close Cyanide during a run or respring.** It can still crash your iPhone.
- **iPhone 16, 16 Plus, 16 Pro and 16 Pro Max on 27.2 and 27.2.1:** kernel access failed in Beta 4 ([#32](https://github.com/kolbicz/Cyanide-terminus/issues/32), [#81](https://github.com/kolbicz/Cyanide-terminus/issues/81), [#92](https://github.com/kolbicz/Cyanide-terminus/issues/92)). The new core sets this up differently, but nobody has confirmed a fix yet.
- **Crashes reported with Beta 3:** iPhone 15 on 27.0.1 ([#47](https://github.com/kolbicz/Cyanide-terminus/issues/47)), iPhone 18 Pro Max on 27.2.1 ([#59](https://github.com/kolbicz/Cyanide-terminus/issues/59)), iPhone 14 Pro on 27.0.1 ([#63](https://github.com/kolbicz/Cyanide-terminus/issues/63)) and iPhone Air on 27.0.1 ([#21](https://github.com/kolbicz/Cyanide-terminus/issues/21)). We don't know yet whether the new core helps.
- **Icons can move after a restart** if you use a larger Home Screen grid or Dock.

The live tweaks and tools that were turned off on iOS 27 in Beta 4 are still turned off.

## Help us confirm your iPhone

Start with one simple tweak, such as Disable App Library, and tell us whether it applied. Reports from the iPhone 11 family, iPhone 12, 12 Pro and iPhone 16 models help most. Open an [issue](https://github.com/kolbicz/Cyanide-terminus/issues/new/choose) with your model, build and newest Cyanide log, plus the panic log if it restarted.

## Credits

The new core and the connection method for the iPhone 11 family come from [Terminus](https://github.com/Revealer-team/Terminus) by the Revealer team. See the [Terminus credits](https://github.com/Revealer-team/Terminus#credits) for the full list. The setting names for Parallax and AirDrop for Everyone come from [Facet](https://github.com/huami1314/Facet) by huamidev, which credits [Nugget](https://github.com/leminlimez/Nugget) by leminlimez. File access is based on [FilzaJailed27](https://github.com/34306/FilzaJailed27) by [Huy Nguyen](https://github.com/34306) (`@Little_34306`); see its [credits](https://github.com/34306/FilzaJailed27#credit). Block Updates uses the settings from [Stasis](https://github.com/forcequitOS/Stasis) by forcequitOS.

Everyone else is credited in the [Beta 4 notes](https://github.com/kolbicz/Cyanide-terminus/releases/tag/beta-4). Cyanide's Terminus code is under GPL-3.0 and the rest is under AGPL-3.0. You can read both licenses in the app under Settings → About → Licenses.
