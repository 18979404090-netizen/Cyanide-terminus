#!/usr/bin/env python3
"""A run asks for a restart only while an earlier session of this boot is left open."""
import pathlib, re, subprocess, tempfile
SRC = (pathlib.Path(__file__).resolve().parents[2] / "Cyanide/kexploit/terminus_backend.m").read_text()
def cut(head): return re.search(re.escape(head) + r".*?\n}\n", SRC, re.S)[0]
MAIN = r"""
#import <Foundation/Foundation.h>
#import <stdbool.h>
static bool gTerminusBulkSession, supported = true, duo;
static int gTerminusHelperClient;
static NSString *marker, *boot = @"bt-100-000001";
static NSString *TerminusBootID(void) { return boot; }
static NSString *TerminusBulkMarkerPath(void) { return marker; }
static bool terminus_backend_target_supported(void) { return supported; }
static BOOL TerminusDuoCleanupRequiresReboot(void) { return duo; }
""" + cut("static bool TerminusBulkSessionLeftOpen(void)") + cut("bool terminus_backend_needs_restart(void)") + r"""
#define CHECK(want, what) do { bool got = terminus_backend_needs_restart(); \
    printf("%s %s\n", got == (want) ? "ok  " : "FAIL", what); bad += got != (want); } while (0)
int main(int argc, char **argv) { @autoreleasepool {
    int bad = 0; marker = @(argv[1]);
    CHECK(false, "no marker");
    [@"bt-100-000001\n" writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:nil];
    CHECK(true, "left open in this boot");
    gTerminusBulkSession = true; CHECK(false, "this run's own session"); gTerminusBulkSession = false;
    gTerminusHelperClient = 1; CHECK(false, "helper owns it"); gTerminusHelperClient = 0;
    supported = false; CHECK(false, "unsupported device"); supported = true;
    boot = @"bt-200-000001"; CHECK(false, "after a restart");
    duo = true; CHECK(true, "SpringBoard still holds a handler");
    return bad != 0;
} }
"""
with tempfile.TemporaryDirectory() as tmp:
    pathlib.Path(tmp, "t.m").write_text(MAIN)
    subprocess.run(["clang", "-w", "-fobjc-arc", "-framework", "Foundation", f"{tmp}/t.m", "-o", f"{tmp}/t"], check=True)
    raise SystemExit(subprocess.run([f"{tmp}/t", f"{tmp}/marker"]).returncode)
